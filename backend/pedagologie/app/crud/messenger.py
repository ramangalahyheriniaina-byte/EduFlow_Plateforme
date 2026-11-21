"""
Logique métier du Messenger.

Idée centrale : un groupe n'est pas une liste figée de personnes, c'est une
liste de RÈGLES (les « sources », ex : « étudiants de la classe L2 Info ») plus
quelques personnes ajoutées à la main. Les membres « automatiques » sont
recalculés à partir des règles : un nouvel étudiant dans la classe rejoint le
groupe tout seul, un étudiant qui change de classe en sort.

Seules les personnes qui ont une adresse email peuvent être membres, car c'est
l'email qui relie une fiche (étudiant / professeur) à un compte de connexion.
"""
import time
from datetime import datetime
from typing import Dict, Iterable, List, Optional, Tuple

from fastapi import HTTPException, status
from sqlalchemy import and_, func
from sqlalchemy.orm import Session, joinedload

from app.models.classe import Classe
from app.models.cours import Cours
from app.models.etudiant import STATUT_ACTIF, Etudiant
from app.models.matiere import Matiere
from app.models.messenger import (
    ORIGINE_AUTO, ORIGINE_CREATEUR, ORIGINE_MANUEL,
    SOURCE_CLASSE_ETUDIANTS, SOURCE_CLASSE_PROFS, SOURCE_TOUS_ETUDIANTS, SOURCE_TOUS_PROFS,
    TYPE_DIRECT, TYPE_GROUPE,
    MsgConversation, MsgMembre, MsgMessage, MsgReaction, MsgSource,
)
from app.models.prof import Prof

# Un groupe alimenté par des classes est resynchronisé au plus toutes les N secondes
# (évite de refaire les requêtes à chaque rafraîchissement de la liste).
_INTERVALLE_SYNC = 45.0
_derniere_sync: Dict[int, float] = {}

COULEURS_DEFAUT = ["#629EB9", "#8B5CF6", "#EC4899", "#10B981", "#F59E0B", "#EF4444", "#0EA5E9"]


# ======================================================================
# Outils
# ======================================================================
def maintenant() -> datetime:
    """Date UTC sans fuseau (stockée telle quelle, renvoyée avec « Z »)."""
    return datetime.utcnow()


def iso(dt: Optional[datetime]) -> Optional[str]:
    return None if dt is None else dt.isoformat() + "Z"


def _email(valeur: Optional[str]) -> str:
    return (valeur or "").strip().lower()


def _extrait(texte: str, taille: int = 90) -> str:
    texte = " ".join((texte or "").split())
    return texte if len(texte) <= taille else texte[: taille - 1].rstrip() + "…"


def _nom_prof(p: Prof) -> str:
    return f"{p.prenom_prof or ''} {p.nom_prof or ''}".strip() or "Professeur"


def _personne_etudiant(e: Etudiant) -> dict:
    return {
        "email": _email(e.email), "nom": e.nom_complet, "role": "etudiant",
        "id_classe": e.id_classe, "nom_classe": e.nom_classe,
    }


def _personne_prof(p: Prof) -> dict:
    return {
        "email": _email(p.email), "nom": _nom_prof(p), "role": "prof",
        "id_classe": None, "nom_classe": None,
    }


def libelle_source(type_: str, id_classe: Optional[int], noms_classes: Dict[int, str]) -> str:
    nom = noms_classes.get(id_classe, f"classe {id_classe}") if id_classe is not None else ""
    if type_ == SOURCE_CLASSE_ETUDIANTS:
        return f"Étudiants · {nom}"
    if type_ == SOURCE_CLASSE_PROFS:
        return f"Professeurs · {nom}"
    if type_ == SOURCE_TOUS_PROFS:
        return "Tous les professeurs"
    if type_ == SOURCE_TOUS_ETUDIANTS:
        return "Tous les étudiants"
    return type_


def _noms_classes(db: Session) -> Dict[int, str]:
    return {c.id_classe: c.nom_classe for c in db.query(Classe).all()}


# ======================================================================
# Annuaire et résolution des sources
# ======================================================================
def classes_du_prof(db: Session, email: str) -> set:
    """Identifiants des classes où ce professeur (retrouvé par son email) enseigne."""
    prof = db.query(Prof).filter(func.lower(Prof.email) == _email(email)).first()
    if prof is None:
        return set()
    lignes = (
        db.query(Matiere.id_classe)
        .join(Cours, Cours.id_matiere == Matiere.id_matiere)
        .filter(Cours.id_prof == prof.id_prof, Matiere.id_classe.isnot(None))
        .distinct()
        .all()
    )
    return {ligne[0] for ligne in lignes}


def portee_creation(db: Session, utilisateur: dict) -> Optional[set]:
    """
    Qui peut créer une discussion, et avec qui ?
      - administrateur : tout le monde (retourne None = pas de limite) ;
      - professeur     : seulement les classes où il enseigne (retourne leurs ids) ;
      - étudiant       : ne crée rien (403) : il rejoint les groupes créés par d'autres.
    """
    role = utilisateur.get("role")
    if role == "admin":
        return None
    if role == "prof":
        return classes_du_prof(db, utilisateur["email"])
    raise HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="Seuls les administrateurs et les professeurs peuvent créer une discussion",
    )


def annuaire(db: Session, classes_autorisees: Optional[set] = None) -> dict:
    """
    Classes (avec effectifs) et personnes joignables : de quoi composer un groupe.
    `classes_autorisees` limite le résultat (professeur) ; None = tout (administrateur).
    """
    global_ = classes_autorisees is None
    etudiants = (
        db.query(Etudiant)
        .options(joinedload(Etudiant.classe))
        .filter(Etudiant.statut == STATUT_ACTIF)
        .all()
    )
    tous_profs = db.query(Prof).all()
    prof_par_id = {p.id_prof: p for p in tous_profs}

    profs_par_classe: Dict[int, set] = {}
    lignes = (
        db.query(Matiere.id_classe, Prof.id_prof)
        .join(Cours, Cours.id_matiere == Matiere.id_matiere)
        .join(Prof, Prof.id_prof == Cours.id_prof)
        .filter(Matiere.id_classe.isnot(None))
        .distinct()
        .all()
    )
    for id_classe, id_prof in lignes:
        profs_par_classe.setdefault(id_classe, set()).add(id_prof)

    toutes_classes = db.query(Classe).order_by(Classe.nom_classe).all()
    if not global_:
        toutes_classes = [c for c in toutes_classes if c.id_classe in classes_autorisees]
        etudiants = [e for e in etudiants if e.id_classe in classes_autorisees]
        ids_profs_visibles = set()
        for id_classe in classes_autorisees:
            ids_profs_visibles |= profs_par_classe.get(id_classe, set())
        profs = [p for p in tous_profs if p.id_prof in ids_profs_visibles]
    else:
        profs = tous_profs

    classes = []
    for c in toutes_classes:
        ets = [e for e in etudiants if e.id_classe == c.id_classe]
        ids_profs = profs_par_classe.get(c.id_classe, set())
        classes.append({
            "id_classe": c.id_classe,
            "nom_classe": c.nom_classe,
            "nb_etudiants": sum(1 for e in ets if _email(e.email)),
            "nb_profs": sum(1 for i in ids_profs if _email(prof_par_id[i].email)),
            "nb_sans_email": (
                sum(1 for e in ets if not _email(e.email))
                + sum(1 for i in ids_profs if not _email(prof_par_id[i].email))
            ),
        })

    personnes = [_personne_prof(p) for p in profs if _email(p.email)]
    personnes += [_personne_etudiant(e) for e in etudiants if _email(e.email)]
    personnes.sort(key=lambda x: x["nom"].lower())

    return {
        "classes": classes,
        "personnes": personnes,
        # « Tous les professeurs / étudiants » : réservé à l'administrateur
        "global": global_,
        "nb_profs": sum(1 for p in tous_profs if _email(p.email)) if global_ else 0,
        "nb_etudiants": sum(1 for e in etudiants if _email(e.email)) if global_ else 0,
    }


def verifier_portee(
    db: Session,
    utilisateur: dict,
    sources,
    emails: Iterable[str],
    sources_existantes: Iterable[Tuple[str, Optional[int]]] = (),
    emails_existants: Iterable[str] = (),
) -> None:
    """
    Un professeur ne peut ajouter que des classes où il enseigne et des personnes de
    ces classes. (Ce qui existait déjà dans le groupe reste toléré : on ne bloque pas
    la modification d'un groupe pour un ajout ancien.)
    """
    classes = portee_creation(db, utilisateur)
    if classes is None:
        return
    if not classes:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Vous n'enseignez dans aucune classe (ou votre fiche n'est pas reliée à votre email)",
        )

    anciennes = set(sources_existantes)
    for s in sources:
        if (s.type, s.id_classe) in anciennes:
            continue
        if s.type not in (SOURCE_CLASSE_ETUDIANTS, SOURCE_CLASSE_PROFS) or s.id_classe not in classes:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Vous ne pouvez ajouter que les classes où vous enseignez",
            )

    permis = {p["email"] for p in annuaire(db, classes)["personnes"]}
    permis |= {_email(e) for e in emails_existants}
    for e in emails:
        if _email(e) not in permis:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Vous ne pouvez écrire qu'aux personnes de vos classes",
            )


def _etudiants_cibles(db: Session, source) -> List[Etudiant]:
    q = (
        db.query(Etudiant)
        .options(joinedload(Etudiant.classe))
        .filter(Etudiant.statut == STATUT_ACTIF)
    )
    if source.type == SOURCE_CLASSE_ETUDIANTS:
        q = q.filter(Etudiant.id_classe == source.id_classe)
    return q.all()


def _profs_cibles(db: Session, source) -> List[Prof]:
    if source.type == SOURCE_TOUS_PROFS:
        return db.query(Prof).all()
    return (
        db.query(Prof)
        .join(Cours, Cours.id_prof == Prof.id_prof)
        .join(Matiere, Matiere.id_matiere == Cours.id_matiere)
        .filter(Matiere.id_classe == source.id_classe)
        .distinct()
        .all()
    )


def resoudre_sources(db: Session, sources: Iterable) -> Tuple[Dict[str, dict], int]:
    """
    Transforme des règles en personnes.
    Retourne ({email: personne + "via": [libellés]}, nombre de fiches sans email).
    """
    noms = _noms_classes(db)
    resultat: Dict[str, dict] = {}
    sans_email = set()

    for s in sources:
        libelle = libelle_source(s.type, s.id_classe, noms)
        if s.type in (SOURCE_CLASSE_ETUDIANTS, SOURCE_TOUS_ETUDIANTS):
            fiches = [("e", e.id_etudiant, e, _personne_etudiant) for e in _etudiants_cibles(db, s)]
        else:
            fiches = [("p", p.id_prof, p, _personne_prof) for p in _profs_cibles(db, s)]

        for genre, ident, fiche, convertir in fiches:
            if not _email(fiche.email):
                sans_email.add((genre, ident))
                continue
            personne = convertir(fiche)
            existante = resultat.setdefault(personne["email"], {**personne, "via": []})
            if libelle not in existante["via"]:
                existante["via"].append(libelle)

    return resultat, len(sans_email)


def _personne_par_email(db: Session, email: str) -> Optional[dict]:
    email = _email(email)
    if not email:
        return None
    prof = db.query(Prof).filter(func.lower(Prof.email) == email).first()
    if prof:
        return _personne_prof(prof)
    etu = (
        db.query(Etudiant)
        .filter(func.lower(Etudiant.email) == email, Etudiant.statut == STATUT_ACTIF)
        .first()
    )
    return _personne_etudiant(etu) if etu else None


def resoudre_emails(db: Session, emails: Iterable[str]) -> Dict[str, dict]:
    """Personnes ajoutées une par une. Une adresse inconnue est refusée clairement."""
    resultat: Dict[str, dict] = {}
    for brut in emails:
        email = _email(brut)
        if not email or email in resultat:
            continue
        personne = _personne_par_email(db, email)
        if personne is None:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Aucun professeur ni étudiant actif avec l'email « {email} »",
            )
        resultat[email] = {**personne, "via": ["Ajouté individuellement"]}
    return resultat


def apercu(db: Session, sources, emails: Iterable[str]) -> dict:
    """Qui serait dans le groupe ? (avant de le créer)"""
    auto, sans_email = resoudre_sources(db, sources)
    manuel = resoudre_emails(db, emails)
    fusion = dict(auto)
    for email, p in manuel.items():
        if email in fusion:
            fusion[email]["via"] = fusion[email]["via"] + p["via"]
        else:
            fusion[email] = p
    membres = sorted(fusion.values(), key=lambda m: m["nom"].lower())
    return {"membres": membres, "nb_sans_email": sans_email}


# ======================================================================
# Accès et sérialisation
# ======================================================================
def membre_de(db: Session, id_conversation: int, email: str) -> Optional[MsgMembre]:
    return (
        db.query(MsgMembre)
        .filter(MsgMembre.id_conversation == id_conversation, MsgMembre.email == _email(email))
        .first()
    )


def charger_conversation(db: Session, id_conversation: int, utilisateur: dict) -> MsgConversation:
    """Conversation si elle existe ET si l'utilisateur en fait partie (sinon 404 : on ne révèle rien)."""
    conv = db.query(MsgConversation).filter(
        MsgConversation.id_conversation == id_conversation
    ).first()
    if conv is None or membre_de(db, id_conversation, utilisateur["email"]) is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Conversation introuvable"
        )
    return conv


def _interlocuteur(conv: MsgConversation, moi: str) -> Optional[MsgMembre]:
    if conv.type != TYPE_DIRECT:
        return None
    return next((m for m in conv.membres if m.email != moi), None)


def _resume_dernier(m: Optional[MsgMessage]) -> Optional[dict]:
    if m is None:
        return None
    return {
        "id_message": m.id_message,
        "contenu": "" if m.supprime else _extrait(m.contenu),
        "auteur_email": m.auteur_email,
        "auteur_nom": m.auteur_nom,
        "systeme": m.systeme,
        "supprime": m.supprime,
        "created_at": iso(m.created_at),
    }


def serialiser_liste(db: Session, convs: List[MsgConversation], moi: str) -> List[dict]:
    """Liste de conversations avec dernier message et non-lus (requêtes groupées)."""
    ids = [c.id_conversation for c in convs]
    if not ids:
        return []

    nb_membres = dict(
        db.query(MsgMembre.id_conversation, func.count(MsgMembre.id_membre))
        .filter(MsgMembre.id_conversation.in_(ids))
        .group_by(MsgMembre.id_conversation)
        .all()
    )
    non_lus = dict(
        db.query(MsgMessage.id_conversation, func.count(MsgMessage.id_message))
        .join(
            MsgMembre,
            and_(
                MsgMembre.id_conversation == MsgMessage.id_conversation,
                MsgMembre.email == moi,
            ),
        )
        .filter(
            MsgMessage.id_conversation.in_(ids),
            MsgMessage.id_message > MsgMembre.dernier_lu_id,
            MsgMessage.systeme.is_(False),
            MsgMessage.supprime.is_(False),
            MsgMessage.auteur_email != moi,
        )
        .group_by(MsgMessage.id_conversation)
        .all()
    )
    sous_requete = (
        db.query(func.max(MsgMessage.id_message))
        .filter(MsgMessage.id_conversation.in_(ids))
        .group_by(MsgMessage.id_conversation)
    )
    derniers = {
        m.id_conversation: m
        for m in db.query(MsgMessage).filter(MsgMessage.id_message.in_(sous_requete)).all()
    }

    liste = []
    for c in convs:
        autre = _interlocuteur(c, moi)
        mon_statut = next((m for m in c.membres if m.email == moi), None)
        liste.append({
            "id_conversation": c.id_conversation,
            "type": c.type,
            "nom": (autre.nom if autre else None) if c.type == TYPE_DIRECT else c.nom,
            "description": c.description,
            "emoji": c.emoji,
            "couleur": c.couleur,
            "nb_membres": nb_membres.get(c.id_conversation, 0),
            "non_lus": non_lus.get(c.id_conversation, 0),
            "dernier_message": _resume_dernier(derniers.get(c.id_conversation)),
            "derniere_activite": iso(c.derniere_activite),
            "automatique": bool(c.sources),
            "est_admin_groupe": bool(mon_statut and mon_statut.est_admin_groupe),
            "interlocuteur": (
                {"email": autre.email, "nom": autre.nom, "role": autre.role} if autre else None
            ),
        })
    liste.sort(key=lambda x: x["derniere_activite"] or "", reverse=True)
    return liste


def serialiser_detail(db: Session, conv: MsgConversation, moi: str) -> dict:
    base = serialiser_liste(db, [conv], moi)[0]
    noms = _noms_classes(db)
    base.update({
        "cree_par": conv.cree_par,
        "created_at": iso(conv.created_at),
        "membres": sorted(
            (
                {
                    "email": m.email, "nom": m.nom, "role": m.role,
                    "origine": m.origine, "est_admin_groupe": m.est_admin_groupe,
                }
                for m in conv.membres
            ),
            key=lambda m: (not m["est_admin_groupe"], m["nom"].lower()),
        ),
        "sources": [
            {
                "type": s.type, "id_classe": s.id_classe,
                "libelle": libelle_source(s.type, s.id_classe, noms),
            }
            for s in conv.sources
        ],
        "emails_manuels": [
            m.email for m in conv.membres if m.origine == ORIGINE_MANUEL
        ],
    })
    return base


def serialiser_messages(db: Session, messages: List[MsgMessage], moi: str) -> List[dict]:
    if not messages:
        return []
    ids = [m.id_message for m in messages]
    id_conv = messages[0].id_conversation
    noms_membres = {
        m.email: m.nom
        for m in db.query(MsgMembre).filter(MsgMembre.id_conversation == id_conv).all()
    }

    reactions: Dict[int, List[MsgReaction]] = {}
    for r in db.query(MsgReaction).filter(MsgReaction.id_message.in_(ids)).all():
        reactions.setdefault(r.id_message, []).append(r)

    ids_reponses = {m.reponse_a_id for m in messages if m.reponse_a_id}
    citations = {}
    if ids_reponses:
        for c in db.query(MsgMessage).filter(
            MsgMessage.id_message.in_(ids_reponses), MsgMessage.id_conversation == id_conv
        ).all():
            citations[c.id_message] = c

    resultat = []
    for m in messages:
        groupes: Dict[str, List[str]] = {}
        for r in reactions.get(m.id_message, []):
            groupes.setdefault(r.emoji, []).append(r.email)

        cite = citations.get(m.reponse_a_id) if m.reponse_a_id else None
        resultat.append({
            "id_message": m.id_message,
            "id_conversation": m.id_conversation,
            "auteur_email": m.auteur_email,
            "auteur_nom": m.auteur_nom,
            "auteur_role": m.auteur_role,
            "contenu": "" if m.supprime else m.contenu,
            "systeme": m.systeme,
            "modifie": m.modifie,
            "supprime": m.supprime,
            "created_at": iso(m.created_at),
            "reponse_a": (
                {
                    "id_message": cite.id_message,
                    "auteur_nom": cite.auteur_nom,
                    "extrait": "" if cite.supprime else _extrait(cite.contenu, 120),
                    "supprime": cite.supprime,
                }
                if cite else None
            ),
            "reactions": [
                {
                    "emoji": emoji,
                    "count": len(emails),
                    "moi": moi in emails,
                    "noms": [noms_membres.get(e, e) for e in emails],
                }
                for emoji, emails in sorted(groupes.items(), key=lambda kv: -len(kv[1]))
            ],
        })
    return resultat


# ======================================================================
# Création / composition des conversations
# ======================================================================
def _message_systeme(db: Session, conv: MsgConversation, texte: str) -> MsgMessage:
    msg = MsgMessage(
        id_conversation=conv.id_conversation, contenu=texte, systeme=True,
        created_at=maintenant(),
    )
    db.add(msg)
    conv.derniere_activite = msg.created_at
    return msg


def _enumeration(noms: List[str]) -> str:
    noms = sorted(noms, key=str.lower)
    if len(noms) <= 3:
        return ", ".join(noms[:-1]) + (" et " if len(noms) > 1 else "") + noms[-1]
    return f"{noms[0]}, {noms[1]} et {len(noms) - 2} autres"


def _appliquer_membres(
    db: Session,
    conv: MsgConversation,
    cibles_auto: Dict[str, dict],
    cibles_manuel: Dict[str, dict],
    annoncer: bool,
) -> Tuple[List[str], List[str]]:
    """
    Aligne les membres du groupe sur les cibles. Le créateur reste toujours.
    Retourne (noms ajoutés, noms retirés) et écrit les messages système.
    """
    existants = {m.email: m for m in conv.membres}
    ajoutes: List[str] = []
    retires: List[str] = []

    cibles = {**cibles_auto, **cibles_manuel}
    # Dernier message existant : un nouveau venu ne voit pas de « non-lus » pour
    # l'historique qu'il n'a jamais reçu (calculé une seule fois).
    dernier = db.query(func.max(MsgMessage.id_message)).filter(
        MsgMessage.id_conversation == conv.id_conversation
    ).scalar() or 0
    for email, p in cibles.items():
        origine = ORIGINE_MANUEL if email in cibles_manuel else ORIGINE_AUTO
        membre = existants.get(email)
        if membre is None:
            db.add(MsgMembre(
                id_conversation=conv.id_conversation, email=email, nom=p["nom"],
                role=p["role"], origine=origine, dernier_lu_id=dernier,
            ))
            ajoutes.append(p["nom"])
        else:
            membre.nom = p["nom"]
            if membre.origine != ORIGINE_CREATEUR:
                membre.origine = origine

    for email, membre in existants.items():
        if email in cibles or membre.origine == ORIGINE_CREATEUR:
            continue
        retires.append(membre.nom)
        db.delete(membre)

    if annoncer:
        if ajoutes:
            _message_systeme(
                db, conv,
                f"{_enumeration(ajoutes)} {'a rejoint' if len(ajoutes) == 1 else 'ont rejoint'} le groupe",
            )
        if retires:
            _message_systeme(
                db, conv,
                f"{_enumeration(retires)} {'a quitté' if len(retires) == 1 else 'ont quitté'} le groupe",
            )
    return ajoutes, retires


def _remplacer_sources(db: Session, conv: MsgConversation, sources) -> None:
    conv.sources.clear()
    db.flush()
    vues = set()
    for s in sources:
        cle = (s.type, s.id_classe)
        if cle in vues:
            continue
        vues.add(cle)
        conv.sources.append(MsgSource(type=s.type, id_classe=s.id_classe))


def creer_groupe(db: Session, utilisateur: dict, data) -> MsgConversation:
    auto, _ = resoudre_sources(db, data.sources)
    manuel = resoudre_emails(db, data.emails)
    moi = utilisateur["email"]
    auto.pop(moi, None)
    manuel.pop(moi, None)

    if not auto and not manuel:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Aucune personne à ajouter : les classes choisies n'ont pas de membre avec une adresse email",
        )

    maintenant_ = maintenant()
    conv = MsgConversation(
        type=TYPE_GROUPE, nom=data.nom, description=data.description, emoji=data.emoji,
        couleur=data.couleur or COULEURS_DEFAUT[hash(data.nom or "") % len(COULEURS_DEFAUT)],
        cree_par=moi, created_at=maintenant_, derniere_activite=maintenant_,
    )
    db.add(conv)
    db.flush()

    db.add(MsgMembre(
        id_conversation=conv.id_conversation, email=moi,
        nom=utilisateur["name"] or "Administration", role=utilisateur["role"] or "admin",
        origine=ORIGINE_CREATEUR, est_admin_groupe=True,
    ))
    for s in data.sources:
        conv.sources.append(MsgSource(type=s.type, id_classe=s.id_classe))
    db.flush()
    db.refresh(conv)

    _appliquer_membres(db, conv, auto, manuel, annoncer=False)
    _message_systeme(
        db, conv, f"{utilisateur['name'] or 'L’administration'} a créé le groupe « {conv.nom} »"
    )
    db.commit()
    db.refresh(conv)
    _derniere_sync[conv.id_conversation] = time.monotonic()
    return conv


def ouvrir_direct(db: Session, utilisateur: dict, email_autre: str) -> MsgConversation:
    moi = utilisateur["email"]
    email_autre = _email(email_autre)
    if email_autre == moi:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail="Vous ne pouvez pas vous écrire à vous-même"
        )
    autre = resoudre_emails(db, [email_autre])[email_autre]
    cle = "|".join(sorted([moi, email_autre]))

    conv = db.query(MsgConversation).filter(MsgConversation.cle_direct == cle).first()
    if conv is not None:
        return conv

    maintenant_ = maintenant()
    conv = MsgConversation(
        type=TYPE_DIRECT, cree_par=moi, cle_direct=cle,
        created_at=maintenant_, derniere_activite=maintenant_,
    )
    db.add(conv)
    db.flush()
    db.add(MsgMembre(
        id_conversation=conv.id_conversation, email=moi,
        nom=utilisateur["name"] or "Administration", role=utilisateur["role"] or "admin",
        origine=ORIGINE_CREATEUR, est_admin_groupe=True,
    ))
    db.add(MsgMembre(
        id_conversation=conv.id_conversation, email=email_autre,
        nom=autre["nom"], role=autre["role"], origine=ORIGINE_MANUEL,
    ))
    db.commit()
    db.refresh(conv)
    return conv


def modifier_infos(db: Session, conv: MsgConversation, data) -> MsgConversation:
    champs = data.model_dump(exclude_unset=True)
    if "nom" in champs:
        if not champs["nom"]:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST, detail="Le nom du groupe ne peut pas être vide"
            )
        conv.nom = champs["nom"]
    for cle in ("description", "emoji", "couleur"):
        if cle in champs:
            setattr(conv, cle, champs[cle])
    db.commit()
    db.refresh(conv)
    return conv


def modifier_composition(db: Session, conv: MsgConversation, utilisateur: dict, data) -> MsgConversation:
    auto, _ = resoudre_sources(db, data.sources)
    manuel = resoudre_emails(db, data.emails)
    moi = utilisateur["email"]
    auto.pop(moi, None)
    manuel.pop(moi, None)

    _remplacer_sources(db, conv, data.sources)
    db.flush()
    db.refresh(conv)
    _appliquer_membres(db, conv, auto, manuel, annoncer=True)
    db.commit()
    db.refresh(conv)
    _derniere_sync[conv.id_conversation] = time.monotonic()
    return conv


def synchroniser(db: Session, conv: MsgConversation, force: bool = False) -> None:
    """
    Recalcule les membres « automatiques » d'un groupe alimenté par des classes.
    Les personnes ajoutées à la main et le créateur ne bougent pas.
    """
    if conv.type != TYPE_GROUPE or not conv.sources:
        return
    maintenant_t = time.monotonic()
    if not force and maintenant_t - _derniere_sync.get(conv.id_conversation, 0) < _INTERVALLE_SYNC:
        return
    _derniere_sync[conv.id_conversation] = maintenant_t

    auto, _ = resoudre_sources(db, conv.sources)
    manuel = {
        m.email: {"nom": m.nom, "role": m.role}
        for m in conv.membres if m.origine == ORIGINE_MANUEL
    }
    for email in manuel:
        auto.pop(email, None)

    ajoutes, retires = _appliquer_membres(db, conv, auto, manuel, annoncer=True)
    if ajoutes or retires:
        db.commit()
        db.refresh(conv)
    else:
        db.rollback()


def supprimer_conversation(db: Session, conv: MsgConversation) -> None:
    _derniere_sync.pop(conv.id_conversation, None)
    db.delete(conv)
    db.commit()


# ======================================================================
# Messages
# ======================================================================
_derniere_sync_globale = 0.0


def synchroniser_tous(db: Session) -> None:
    """
    Resynchronise les groupes alimentés par des classes, y compris ceux dont la personne
    qui ouvre sa liste ne fait PAS (encore) partie : c'est ce qui fait entrer
    automatiquement un nouveau professeur ou un nouvel étudiant de la classe.
    """
    global _derniere_sync_globale
    maintenant_t = time.monotonic()
    if maintenant_t - _derniere_sync_globale < 15.0:
        return
    _derniere_sync_globale = maintenant_t

    ids = [i for (i,) in db.query(MsgSource.id_conversation).distinct().all()]
    if not ids:
        return
    for conv in db.query(MsgConversation).filter(MsgConversation.id_conversation.in_(ids)).all():
        synchroniser(db, conv)


def lister_conversations(db: Session, utilisateur: dict) -> List[dict]:
    moi = utilisateur["email"]
    synchroniser_tous(db)
    convs = (
        db.query(MsgConversation)
        .join(MsgMembre, MsgMembre.id_conversation == MsgConversation.id_conversation)
        .filter(MsgMembre.email == moi)
        .all()
    )
    for c in convs:
        synchroniser(db, c)
    return serialiser_liste(db, convs, moi)


def total_non_lus(db: Session, moi: str) -> int:
    return (
        db.query(func.count(MsgMessage.id_message))
        .join(
            MsgMembre,
            and_(
                MsgMembre.id_conversation == MsgMessage.id_conversation,
                MsgMembre.email == moi,
            ),
        )
        .filter(
            MsgMessage.id_message > MsgMembre.dernier_lu_id,
            MsgMessage.systeme.is_(False),
            MsgMessage.supprime.is_(False),
            MsgMessage.auteur_email != moi,
        )
        .scalar()
        or 0
    )


def lister_messages(
    db: Session, id_conversation: int, limite: int = 50, avant: Optional[int] = None
) -> Tuple[List[MsgMessage], bool]:
    """Les `limite` derniers messages (ou ceux d'avant `avant`), du plus ancien au plus récent."""
    q = db.query(MsgMessage).filter(MsgMessage.id_conversation == id_conversation)
    if avant:
        q = q.filter(MsgMessage.id_message < avant)
    lot = q.order_by(MsgMessage.id_message.desc()).limit(limite + 1).all()
    il_en_reste = len(lot) > limite
    lot = lot[:limite]
    lot.reverse()
    return lot, il_en_reste


def envoyer_message(
    db: Session, conv: MsgConversation, utilisateur: dict, contenu: str, reponse_a_id: Optional[int]
) -> MsgMessage:
    if reponse_a_id is not None:
        cible = db.query(MsgMessage).filter(
            MsgMessage.id_message == reponse_a_id,
            MsgMessage.id_conversation == conv.id_conversation,
        ).first()
        if cible is None:
            reponse_a_id = None

    membre = membre_de(db, conv.id_conversation, utilisateur["email"])
    msg = MsgMessage(
        id_conversation=conv.id_conversation,
        auteur_email=utilisateur["email"],
        auteur_nom=membre.nom if membre else utilisateur["name"],
        auteur_role=membre.role if membre else utilisateur["role"],
        contenu=contenu, reponse_a_id=reponse_a_id, created_at=maintenant(),
    )
    db.add(msg)
    conv.derniere_activite = msg.created_at
    db.flush()
    # Mon propre message est forcément « lu » par moi
    if membre:
        membre.dernier_lu_id = max(membre.dernier_lu_id, msg.id_message)
    db.commit()
    db.refresh(msg)
    return msg


def charger_message(db: Session, id_message: int, utilisateur: dict) -> MsgMessage:
    msg = db.query(MsgMessage).filter(MsgMessage.id_message == id_message).first()
    if msg is None or membre_de(db, msg.id_conversation, utilisateur["email"]) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Message introuvable")
    return msg


def marquer_lu(db: Session, conv: MsgConversation, moi: str, jusqua_id: int) -> None:
    membre = membre_de(db, conv.id_conversation, moi)
    if membre and jusqua_id > membre.dernier_lu_id:
        membre.dernier_lu_id = jusqua_id
        db.commit()


def reagir(db: Session, msg: MsgMessage, moi: str, emoji: Optional[str]) -> None:
    existante = db.query(MsgReaction).filter(
        MsgReaction.id_message == msg.id_message, MsgReaction.email == moi
    ).first()
    if not emoji:
        if existante:
            db.delete(existante)
    elif existante:
        # Même emoji une seconde fois = on retire (comme un « like » qu'on annule)
        if existante.emoji == emoji:
            db.delete(existante)
        else:
            existante.emoji = emoji
    else:
        db.add(MsgReaction(id_message=msg.id_message, email=moi, emoji=emoji))
    db.commit()