"""
Routes API pour la gestion des professeurs
"""
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from typing import List

from app.dependencies import get_db
from app.schemas.prof import ProfCreate, ProfUpdate, ProfResponse
from app.crud import prof as crud

router = APIRouter(
    prefix="/professeurs",
    tags=["Professeurs"]
)


@router.get("/", response_model=List[ProfResponse])
def list_profs(
    skip: int = 0,
    limit: int = 100,
    db: Session = Depends(get_db)
):
    """Liste tous les professeurs"""
    return crud.get_profs(db, skip=skip, limit=limit)


@router.get("/by-email", response_model=ProfResponse)
def get_prof_by_email(email: str, db: Session = Depends(get_db)):
    """Récupère le professeur lié à un email (compte utilisateur)"""
    prof = crud.get_prof_by_email(db, email)
    if not prof:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Aucun professeur n'est lié à cet email"
        )
    return prof


@router.get("/{prof_id}", response_model=ProfResponse)
def get_prof(prof_id: int, db: Session = Depends(get_db)):
    """Récupère un professeur par son ID"""
    prof = crud.get_prof(db, prof_id)
    if not prof:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Professeur {prof_id} non trouvé"
        )
    return prof


@router.post("/", response_model=ProfResponse, status_code=status.HTTP_201_CREATED)
def create_prof(prof: ProfCreate, db: Session = Depends(get_db)):
    """Crée un nouveau professeur (l'email doit être unique)"""
    if prof.email and crud.get_prof_by_email(db, prof.email):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Un professeur avec cet email existe déjà"
        )
    return crud.create_prof(db, prof)


@router.put("/{prof_id}", response_model=ProfResponse)
def update_prof(
    prof_id: int,
    prof: ProfUpdate,
    db: Session = Depends(get_db)
):
    """Met à jour un professeur (l'email doit rester unique)"""
    if prof.email:
        autre = crud.get_prof_by_email(db, prof.email)
        if autre and autre.id_prof != prof_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Un autre professeur utilise déjà cet email"
            )
    db_prof = crud.update_prof(db, prof_id, prof)
    if not db_prof:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Professeur {prof_id} non trouvé"
        )
    return db_prof


@router.delete("/{prof_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_prof(prof_id: int, db: Session = Depends(get_db)):
    """Supprime un professeur"""
    if not crud.delete_prof(db, prof_id):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Professeur {prof_id} non trouvé"
        )


@router.post("/{prof_id}/absences", response_model=ProfResponse)
def increment_absences(prof_id: int, db: Session = Depends(get_db)):
    """Incrémente le nombre d'absences d'un professeur"""
    db_prof = crud.increment_absences(db, prof_id)
    if not db_prof:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Professeur {prof_id} non trouvé"
        )
    return db_prof