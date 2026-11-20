"""
Opérations sur les étudiants : ajout, modification (avec historique), import PDF
"""
from datetime import date
from typing import List, Optional

from sqlalchemy import func, or_
from sqlalchemy.orm import Session, joinedload

from app.models.classe import Classe
from app.models.etudiant import (
    STATUT_ACTIF,
    STATUT_QUITTE,
    Etudiant,
    EtudiantHistorique,
)
from app.schemas.etudiant import (
    EtudiantCreate,
    EtudiantUpdate,
    ImportEtudiantItem,
    ImportEtudiantsResultat,
    _nettoyer,
    _verifier_email,
)
from app.utils_classe import cle_nom, trouver_id_classe


class EmailDejaUtilise(ValueError):
    pass


class ClasseIntrouvable(ValueError):
    pass


def _journal(etudiant: Etudiant, type_: str, detail: str) -> None:
    """Ajoute une ligne à l'historique de l'étudiant"""
    etudiant.historique.append(EtudiantHistorique(type=type_, detail=detail))


def _tiret(valeur) -> str:
    return valeur if valeur else "—"


def _echapper_like(texte: str) -> str:
    return texte.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


# ---------------------------------------------------------------- lecture
def get_etudiant(db: Session, id_etudiant: int) -> Optional[Etudiant]:
    return (
        db.query(Etudiant)
        .options(joinedload(Etudiant.classe))
        .filter(Etudiant.id_etudiant == id_etudiant)
        .first()
    )


def get_by_email(db: Session, email: Optional[str]) -> Optional[Etudiant]:
    if not email:
        return None
    return (
        db.query(Etudiant)
        .options(joinedload(Etudiant.classe))
        .filter(func.lower(Etudiant.email) == email.strip().lower())
        .first()
    )


def get_etudiants(
    db: Session,
    q: Optional[str] = None,
    id_classe: Optional[int] = None,
    statut: Optional[str] = None,
) -> List[Etudiant]:
    requete = db.query(Etudiant).options(joinedload(Etudiant.classe))

    if q and q.strip():
        motif = f"%{_echapper_like(q.strip().lower())}%"
        requete = requete.filter(
            or_(
                func.lower(Etudiant.nom_complet).like(motif, escape="\\"),
                func.lower(Etudiant.email).like(motif, escape="\\"),
                func.lower(Etudiant.filiere).like(motif, escape="\\"),
            )
        )
    if id_classe is not None:
        requete = requete.filter(Etudiant.id_classe == id_classe)
    if statut:
        requete = requete.filter(Etudiant.statut == statut)

    return requete.order_by(func.lower(Etudiant.nom_complet)).all()


def get_historique(db: Session, id_etudiant: int) -> List[EtudiantHistorique]:
    return (
        db.query(EtudiantHistorique)
        .filter(EtudiantHistorique.id_etudiant == id_etudiant)
        .order_by(EtudiantHistorique.id_historique.desc())
        .all()
    )


def _classe(db: Session, id_classe: Optional[int]) -> Optional[Classe]:
    if id_classe is None:
        return None
    classe = db.query(Classe).filter(Classe.id_classe == id_classe).first()
    if not classe:
        raise ClasseIntrouvable(f"Classe {id_classe} introuvable")
    return classe


# ---------------------------------------------------------------- ajout
def creer(db: Session, data: EtudiantCreate, detail: Optional[str] = None) -> Etudiant:
    """Ajoute un étudiant (inscription tardive comprise)"""
    if data.email and get_by_email(db, data.email):
        raise EmailDejaUtilise("Un étudiant avec cet email existe déjà")
    classe = _classe(db, data.id_classe)

    etudiant = Etudiant(
        nom_complet=data.nom_complet,
        email=data.email,
        filiere=data.filiere,
        id_classe=data.id_classe,
        statut=data.statut,
        date_inscription=date.today(),
        date_depart=date.today() if data.statut == STATUT_QUITTE else None,
    )
    db.add(etudiant)

    resume = f"Inscrit(e) en {classe.nom_classe if classe else 'classe non définie'}"
    if data.filiere:
        resume += f", filière {data.filiere}"
    _journal(etudiant, "inscription", detail or resume)

    db.commit()
    db.refresh(etudiant)
    return etudiant


# ---------------------------------------------------------------- modification
def modifier(db: Session, etudiant: Etudiant, data: EtudiantUpdate) -> Etudiant:
    """Modifie un étudiant et note chaque changement dans son historique"""
    champs = data.model_dump(exclude_unset=True)

    if "nom_complet" in champs and champs["nom_complet"] and champs["nom_complet"] != etudiant.nom_complet:
        _journal(etudiant, "modification", f"Nom : {etudiant.nom_complet} → {champs['nom_complet']}")
        etudiant.nom_complet = champs["nom_complet"]

    if "email" in champs and champs["email"] != etudiant.email:
        nouveau = champs["email"]
        autre = get_by_email(db, nouveau)
        if autre and autre.id_etudiant != etudiant.id_etudiant:
            raise EmailDejaUtilise("Un autre étudiant utilise déjà cet email")
        _journal(etudiant, "modification", f"Email : {_tiret(etudiant.email)} → {_tiret(nouveau)}")
        etudiant.email = nouveau

    if "filiere" in champs and champs["filiere"] != etudiant.filiere:
        _journal(
            etudiant,
            "changement_filiere",
            f"{_tiret(etudiant.filiere)} → {_tiret(champs['filiere'])}",
        )
        etudiant.filiere = champs["filiere"]

    if "id_classe" in champs and champs["id_classe"] != etudiant.id_classe:
        nouvelle = _classe(db, champs["id_classe"])
        _journal(
            etudiant,
            "changement_classe",
            f"{_tiret(etudiant.nom_classe)} → {_tiret(nouvelle.nom_classe if nouvelle else None)}",
        )
        etudiant.id_classe = champs["id_classe"]
        etudiant.classe = nouvelle

    if "statut" in champs and champs["statut"] and champs["statut"] != etudiant.statut:
        if champs["statut"] == STATUT_QUITTE:
            etudiant.date_depart = date.today()
            _journal(etudiant, "depart", "A quitté l'établissement")
        else:
            etudiant.date_depart = None
            _journal(etudiant, "reintegration", "Réintégré(e)")
        etudiant.statut = champs["statut"]

    db.commit()
    db.refresh(etudiant)
    return etudiant


def supprimer(db: Session, etudiant: Etudiant) -> None:
    db.delete(etudiant)
    db.commit()


# ---------------------------------------------------------------- import PDF
def importer(db: Session, items: List[ImportEtudiantItem]) -> ImportEtudiantsResultat:
    """
    Importe la liste lue dans un PDF.
      - étudiant déjà connu (même email) : mis à jour (filière, classe, nom) ;
      - nouvel étudiant : créé ;
      - aucun étudiant n'est supprimé ni marqué « parti » par un import.
    """
    resultat = ImportEtudiantsResultat()
    classes = db.query(Classe).all()
    existants = db.query(Etudiant).options(joinedload(Etudiant.classe)).all()

    par_email = {e.email.lower(): e for e in existants if e.email}
    par_nom = {cle_nom(e.nom_complet): e for e in existants if not e.email}
    vus = set()
    classes_inconnues = set()

    for item in items:
        nom = _nettoyer(item.nom_complet)
        if not nom or len(nom) < 2:
            resultat.ignores += 1
            continue

        try:
            email = _verifier_email(item.email)
        except ValueError:
            resultat.avertissements.append(f"{nom} : email invalide « {item.email} » ignoré")
            email = None

        cle = email or f"nom:{cle_nom(nom)}"
        if cle in vus:
            resultat.ignores += 1
            resultat.avertissements.append(f"{nom} : doublon dans le fichier ignoré")
            continue
        vus.add(cle)

        filiere = _nettoyer(item.filiere)
        id_classe = trouver_id_classe(classes, item.niveau)
        niveau_txt = _nettoyer(item.niveau)
        if niveau_txt and id_classe is None and niveau_txt not in classes_inconnues:
            classes_inconnues.add(niveau_txt)
            resultat.avertissements.append(
                f"Classe « {niveau_txt} » inconnue : les étudiants concernés sont importés sans classe"
            )

        existant = par_email.get(email) if email else par_nom.get(cle_nom(nom))

        if existant is not None:
            modifie = False

            if nom != existant.nom_complet:
                _journal(existant, "modification", f"Nom : {existant.nom_complet} → {nom} (import PDF)")
                existant.nom_complet = nom
                modifie = True
            if filiere and filiere != existant.filiere:
                _journal(
                    existant,
                    "changement_filiere",
                    f"{_tiret(existant.filiere)} → {filiere} (import PDF)",
                )
                existant.filiere = filiere
                modifie = True
            if id_classe is not None and id_classe != existant.id_classe:
                nouvelle = next((c for c in classes if c.id_classe == id_classe), None)
                _journal(
                    existant,
                    "changement_classe",
                    f"{_tiret(existant.nom_classe)} → {_tiret(nouvelle.nom_classe if nouvelle else None)} (import PDF)",
                )
                existant.id_classe = id_classe
                existant.classe = nouvelle
                modifie = True

            if existant.statut == STATUT_QUITTE:
                resultat.avertissements.append(
                    f"{existant.nom_complet} est marqué(e) parti(e) mais figure dans le PDF : statut inchangé"
                )

            if modifie:
                resultat.mis_a_jour += 1
            else:
                resultat.inchanges += 1
            continue

        classe = next((c for c in classes if c.id_classe == id_classe), None)
        nouveau = Etudiant(
            nom_complet=nom,
            email=email,
            filiere=filiere,
            id_classe=id_classe,
            statut=STATUT_ACTIF,
            date_inscription=date.today(),
        )
        db.add(nouveau)
        _journal(
            nouveau,
            "inscription",
            f"Importé(e) depuis un PDF en {classe.nom_classe if classe else 'classe non définie'}"
            + (f", filière {filiere}" if filiere else ""),
        )
        resultat.crees += 1

        if email:
            par_email[email] = nouveau
        else:
            par_nom[cle_nom(nom)] = nouveau

    db.commit()
    return resultat