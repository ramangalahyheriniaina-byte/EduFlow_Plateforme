"""
Routes des notes de cours (cahier de notes du professeur)

Accès contrôlé par le jeton de connexion :
  - le professeur du cours lit, écrit et supprime ses notes ;
  - l'administrateur peut les lire ;
  - les étudiants n'y ont pas accès.
"""
from typing import List

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy.orm import Session, joinedload

from app.crud import note_cours as crud
from app.dependencies import get_db
from app.models.cours import Cours
from app.schemas.note_cours import NoteCoursResponse, NoteCoursUpsert
from app.security import utilisateur_courant, utilisateur_est_prof_du_cours

router = APIRouter(prefix="/notes-cours", tags=["Notes de cours"])


def _charger_cours(db: Session, id_cours: int) -> Cours:
    cours = (
        db.query(Cours)
        .options(joinedload(Cours.prof))
        .filter(Cours.id_cours == id_cours)
        .first()
    )
    if not cours:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Cours {id_cours} non trouvé",
        )
    return cours


def _verifier_lecture(utilisateur: dict, cours: Cours) -> None:
    if utilisateur["role"] == "admin":
        return
    if utilisateur["role"] == "prof" and utilisateur_est_prof_du_cours(utilisateur, cours):
        return
    raise HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="Vous n'avez pas accès aux notes de ce cours",
    )


def _verifier_ecriture(utilisateur: dict, cours: Cours) -> None:
    if utilisateur["role"] == "prof" and utilisateur_est_prof_du_cours(utilisateur, cours):
        return
    raise HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="Seul le professeur de ce cours peut écrire ses notes",
    )


@router.get("/cours/{id_cours}", response_model=List[NoteCoursResponse])
def list_notes_cours(
    id_cours: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """Notes d'un cours, la plus récente d'abord"""
    cours = _charger_cours(db, id_cours)
    _verifier_lecture(utilisateur, cours)
    return crud.get_notes_by_cours(db, id_cours)


@router.put("/", response_model=NoteCoursResponse)
def enregistrer_note(
    data: NoteCoursUpsert,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """Crée la note du cours pour cette date, ou la met à jour si elle existe déjà"""
    cours = _charger_cours(db, data.id_cours)
    _verifier_ecriture(utilisateur, cours)
    return crud.upsert_note(db, data)


@router.delete("/{id_note}", status_code=status.HTTP_204_NO_CONTENT)
def supprimer_note(
    id_note: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """Supprime une note (réservé au professeur du cours)"""
    note = crud.get_note(db, id_note)
    if not note:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Note {id_note} non trouvée",
        )

    cours = _charger_cours(db, note.id_cours)
    _verifier_ecriture(utilisateur, cours)
    crud.delete_note(db, id_note)
    return Response(status_code=status.HTTP_204_NO_CONTENT)