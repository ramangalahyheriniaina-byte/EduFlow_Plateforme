"""
Routes du Messenger : conversations de groupe et messages directs.

Règles d'accès (appliquées ici, pas seulement dans l'interface) :
  - il faut être MEMBRE d'une conversation pour la lire ou y écrire (tous les rôles) ;
  - l'administrateur crée des groupes avec n'importe quelle classe ;
  - le professeur crée des groupes avec les classes où il enseigne (leurs étudiants et
    les professeurs de ces classes) ;
  - l'étudiant ne crée rien : il rejoint les groupes dont il fait partie ;
  - le créateur d'un groupe le gère (membres, nom, suppression) et peut supprimer
    n'importe quel message ; chacun modifie ou supprime ses propres messages.
"""
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import bindparam, text
from sqlalchemy.orm import Session

from app.crud import messenger as crud
from app.dependencies import get_db
from app.models.messenger import MsgMembre
from app.schemas.messenger import (
    ApercuRequest,
    CompositionUpdate,
    ConversationCreate,
    ConversationUpdate,
    LuIn,
    MessageCreate,
    MessageUpdate,
    ReactionIn,
)
from app.security import utilisateur_courant

router = APIRouter(prefix="/messenger", tags=["Messenger"])


def _exiger_email(utilisateur: dict) -> None:
    if not utilisateur["email"]:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, detail="Compte sans adresse email"
        )


def _conversation_geree(db: Session, id_conversation: int, utilisateur: dict):
    """Conversation de GROUPE que l'utilisateur connecté a créée (donc peut gérer)."""
    conv = crud.charger_conversation(db, id_conversation, utilisateur)
    membre = crud.membre_de(db, id_conversation, utilisateur["email"])
    if membre is None or not membre.est_admin_groupe:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Seul le créateur du groupe peut le gérer",
        )
    if conv.type != "groupe":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cette action concerne uniquement les groupes",
        )
    return conv


# ----------------------------------------------------------------- annuaire
@router.get("/annuaire")
def annuaire(
    db: Session = Depends(get_db), utilisateur: dict = Depends(utilisateur_courant)
):
    """(Admin, professeur) Classes avec effectifs + personnes que je peux ajouter."""
    classes = crud.portee_creation(db, utilisateur)
    return crud.annuaire(db, classes)


@router.post("/apercu")
def apercu(
    data: ApercuRequest,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """(Admin, professeur) Qui serait dans le groupe avec ces classes / personnes ?"""
    crud.verifier_portee(db, utilisateur, data.sources, data.emails)
    resultat = crud.apercu(db, data.sources, data.emails)
    # Le créateur est membre d'office : inutile de l'afficher comme « ajouté »
    resultat["membres"] = [m for m in resultat["membres"] if m["email"] != utilisateur["email"]]
    return resultat


# ------------------------------------------------------------ conversations
@router.get("/conversations")
def lister_conversations(
    db: Session = Depends(get_db), utilisateur: dict = Depends(utilisateur_courant)
):
    _exiger_email(utilisateur)
    return crud.lister_conversations(db, utilisateur)


@router.get("/non-lus")
def non_lus(
    db: Session = Depends(get_db), utilisateur: dict = Depends(utilisateur_courant)
):
    """Nombre total de messages non lus (pastille du menu)."""
    _exiger_email(utilisateur)
    return {"total": crud.total_non_lus(db, utilisateur["email"])}


@router.post("/conversations", status_code=status.HTTP_201_CREATED)
def creer_conversation(
    data: ConversationCreate,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    _exiger_email(utilisateur)
    crud.verifier_portee(db, utilisateur, data.sources, data.emails)
    if data.type == "direct":
        conv = crud.ouvrir_direct(db, utilisateur, data.emails[0])
    else:
        conv = crud.creer_groupe(db, utilisateur, data)
    return crud.serialiser_detail(db, conv, utilisateur["email"])


@router.get("/conversations/{id_conversation}")
def detail_conversation(
    id_conversation: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    conv = crud.charger_conversation(db, id_conversation, utilisateur)
    crud.synchroniser(db, conv)
    return crud.serialiser_detail(db, conv, utilisateur["email"])


@router.patch("/conversations/{id_conversation}")
def modifier_conversation(
    id_conversation: int,
    data: ConversationUpdate,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    conv = _conversation_geree(db, id_conversation, utilisateur)
    conv = crud.modifier_infos(db, conv, data)
    return crud.serialiser_detail(db, conv, utilisateur["email"])


@router.put("/conversations/{id_conversation}/composition")
def modifier_composition(
    id_conversation: int,
    data: CompositionUpdate,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """Remplace les classes (automatiques) et les personnes ajoutées à la main."""
    conv = _conversation_geree(db, id_conversation, utilisateur)
    crud.verifier_portee(
        db, utilisateur, data.sources, data.emails,
        sources_existantes=[(src.type, src.id_classe) for src in conv.sources],
        emails_existants=[m.email for m in conv.membres],
    )
    conv = crud.modifier_composition(db, conv, utilisateur, data)
    return crud.serialiser_detail(db, conv, utilisateur["email"])


@router.delete("/conversations/{id_conversation}", status_code=status.HTTP_204_NO_CONTENT)
def supprimer_conversation(
    id_conversation: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    conv = crud.charger_conversation(db, id_conversation, utilisateur)
    membre = crud.membre_de(db, id_conversation, utilisateur["email"])
    if membre is None or not membre.est_admin_groupe:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Seul le créateur peut supprimer cette discussion",
        )
    crud.supprimer_conversation(db, conv)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ----------------------------------------------------------------- messages
@router.get("/conversations/{id_conversation}/messages")
def lister_messages(
    id_conversation: int,
    limite: int = Query(50, ge=1, le=100),
    avant: Optional[int] = Query(None, description="Messages plus anciens que cet identifiant"),
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """
    Les derniers messages (ou une page plus ancienne avec `avant`).
    L'application relit régulièrement la dernière page : les modifications,
    suppressions et réactions se propagent ainsi sans autre mécanisme.
    """
    conv = crud.charger_conversation(db, id_conversation, utilisateur)
    lot, il_en_reste = crud.lister_messages(db, conv.id_conversation, limite, avant)
    return {
        "messages": crud.serialiser_messages(db, lot, utilisateur["email"]),
        "il_en_reste": il_en_reste,
    }


@router.post("/conversations/{id_conversation}/messages", status_code=status.HTTP_201_CREATED)
def envoyer_message(
    id_conversation: int,
    data: MessageCreate,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    conv = crud.charger_conversation(db, id_conversation, utilisateur)
    msg = crud.envoyer_message(db, conv, utilisateur, data.contenu, data.reponse_a_id)
    return crud.serialiser_messages(db, [msg], utilisateur["email"])[0]


@router.post("/conversations/{id_conversation}/lu", status_code=status.HTTP_204_NO_CONTENT)
def marquer_lu(
    id_conversation: int,
    data: LuIn,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    conv = crud.charger_conversation(db, id_conversation, utilisateur)
    crud.marquer_lu(db, conv, utilisateur["email"], data.jusqua_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.patch("/messages/{id_message}")
def modifier_message(
    id_message: int,
    data: MessageUpdate,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    msg = crud.charger_message(db, id_message, utilisateur)
    if msg.systeme or msg.supprime or msg.auteur_email != utilisateur["email"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Vous ne pouvez modifier que vos propres messages",
        )
    msg.contenu = data.contenu
    msg.modifie = True
    db.commit()
    db.refresh(msg)
    return crud.serialiser_messages(db, [msg], utilisateur["email"])[0]


@router.delete("/messages/{id_message}", status_code=status.HTTP_204_NO_CONTENT)
def supprimer_message(
    id_message: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    msg = crud.charger_message(db, id_message, utilisateur)
    est_auteur = msg.auteur_email == utilisateur["email"]
    membre = crud.membre_de(db, msg.id_conversation, utilisateur["email"])
    est_gestionnaire = bool(membre and membre.est_admin_groupe)
    if msg.systeme or not (est_auteur or est_gestionnaire):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Vous ne pouvez pas supprimer ce message",
        )
    # Suppression « douce » : la conversation affiche « Message supprimé »
    msg.supprime = True
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.put("/messages/{id_message}/reaction")
def reagir(
    id_message: int,
    data: ReactionIn,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    msg = crud.charger_message(db, id_message, utilisateur)
    if msg.systeme or msg.supprime:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail="Impossible de réagir à ce message"
        )
    crud.reagir(db, msg, utilisateur["email"], data.emoji)
    return crud.serialiser_messages(db, [msg], utilisateur["email"])[0]


# ------------------------------------------------------------------ photos
@router.get("/photos")
def photos(
    emails: str = Query("", description="Emails séparés par des virgules"),
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """
    Photos de profil des personnes avec qui je partage au moins une conversation
    (tous rôles). Lues dans la table `users` du service d'authentification, qui
    partage la même base de données. Si elle est absente, on répond simplement
    sans photo : l'interface affiche les initiales.
    """
    demandes = {e.strip().lower() for e in emails.split(",") if e.strip()}
    demandes = set(list(demandes)[:200])
    if not demandes:
        return {"photos": {}}

    mes_conv = [
        c for (c,) in db.query(MsgMembre.id_conversation)
        .filter(MsgMembre.email == utilisateur["email"]).all()
    ]
    if not mes_conv:
        return {"photos": {}}
    autorises = {
        e for (e,) in db.query(MsgMembre.email)
        .filter(MsgMembre.id_conversation.in_(mes_conv), MsgMembre.email.in_(demandes))
        .distinct().all()
    }
    if not autorises:
        return {"photos": {}}

    try:
        lignes = db.execute(
            text(
                "SELECT LOWER(email) AS email, photo FROM users "
                "WHERE is_active = TRUE AND photo IS NOT NULL "
                "AND LOWER(email) IN :emails"
            ).bindparams(bindparam("emails", expanding=True)),
            {"emails": list(autorises)},
        ).all()
    except Exception as e:  # table absente (SQLite de test) ou autre schéma
        db.rollback()
        print(f"Photos du Messenger indisponibles : {e}")
        return {"photos": {}}

    return {"photos": {ligne.email: ligne.photo for ligne in lignes}}