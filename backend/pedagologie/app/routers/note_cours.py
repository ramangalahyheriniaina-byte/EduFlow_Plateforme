"""
Routes des notes de cours (cahier de notes du professeur)

Accès contrôlé par le jeton de connexion :
  - le professeur du cours lit, écrit et supprime ses notes (« fait » et « à prévoir ») ;
  - l'administrateur les LIT seulement, et ne voit que « ce qui a été fait »
    (jamais « à prévoir ») : il ne peut ni modifier ni supprimer ;
  - les étudiants n'y ont pas accès.
"""
from typing import List

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy.orm import Session, joinedload

from app.crud import note_cours as crud
from app.dependencies import get_db
from app.models.cours import Cours
from app.models.prof import Prof
from app.schemas.note_cours import (
    NoteCoursResponse,
    NoteCoursUpsert,
    NoteLectureAdmin,
    ResumeNotesProf,
)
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


def _exiger_admin(utilisateur: dict) -> None:
    if utilisateur["role"] != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Réservé à l'administrateur",
        )


@router.get("/profs", response_model=List[ResumeNotesProf])
def resume_notes_profs(
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """(Administrateur) Nombre de notes et date de la dernière note de chaque professeur"""
    _exiger_admin(utilisateur)
    return crud.get_resume_notes_profs(db)


@router.get("/prof/{id_prof}", response_model=List[NoteLectureAdmin])
def notes_d_un_prof(
    id_prof: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """
    (Administrateur) Notes d'un professeur : « ce qui a été fait » uniquement,
    en lecture seule, la plus récente d'abord.
    """
    _exiger_admin(utilisateur)
    prof = db.query(Prof).filter(Prof.id_prof == id_prof).first()
    if not prof:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Professeur {id_prof} non trouvé",
        )
    return crud.get_notes_lecture_prof(db, id_prof)


@router.get("/cours/{id_cours}", response_model=List[NoteCoursResponse])
def list_notes_cours(
    id_cours: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """Notes d'un cours, la plus récente d'abord"""
    cours = _charger_cours(db, id_cours)
    _verifier_lecture(utilisateur, cours)
    notes = crud.get_notes_by_cours(db, id_cours)

    # L'administrateur ne voit que « ce qui a été fait » : « à prévoir » est retiré
    if utilisateur["role"] == "admin":
        return [
            NoteCoursResponse(
                id_note=n.id_note,
                id_cours=n.id_cours,
                date_note=n.date_note,
                fait=n.fait,
                a_venir=None,
                created_at=n.created_at,
                updated_at=n.updated_at,
            )
            for n in notes
            if n.fait
        ]
    return notes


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