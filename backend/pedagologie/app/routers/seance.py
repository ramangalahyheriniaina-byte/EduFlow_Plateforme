"""
Routes API pour la gestion des séances
"""
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session, joinedload  # AJOUT: joinedload
from typing import List
from datetime import date

from app.dependencies import get_db
from app.schemas.seance import (
    SeanceCreate,
    SeanceSerieCreate,
    SeanceUpdate,
    SeanceResponse,
)
from app.models.seance import Seance, StatutSeance  # AJOUT: Seance
from app.models.cours import Cours  # AJOUT: Cours
from app.models.matiere import Matiere  # Déjà présent
from app.crud import seance as crud
from app.crud import cours as crud_cours
from app.crud import progression

router = APIRouter(
    prefix="/seances",
    tags=["Séances"]
)


@router.get("/", response_model=List[SeanceResponse])
def list_seances(
    skip: int = 0,
    limit: int = 5000,
    db: Session = Depends(get_db)
):
    """Liste toutes les séances avec leurs relations (toutes les semaines)"""
    # Met à jour statuts des séances et progression des cours (selon l'heure)
    progression.recalculer(db)
    return (
        db.query(Seance)
        .options(
            joinedload(Seance.cours)  # CORRECTION: pas de point après cours
            .joinedload(Cours.matiere),
            joinedload(Seance.cours)
            .joinedload(Cours.prof)
        )
        # Une séance sans cours est inutilisable (et faisait planter la liste)
        .filter(Seance.id_cours.isnot(None))
        .order_by(Seance.date_seance, Seance.heure_debut)
        .offset(skip)
        .limit(limit)
        .all()
    )

@router.get("/cours/{cours_id}", response_model=List[SeanceResponse])
def list_seances_by_cours(cours_id: int, db: Session = Depends(get_db)):
    """Liste toutes les séances d'un cours"""
    # Vérifier que le cours existe
    cours = crud_cours.get_cours(db, cours_id)
    if not cours:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Cours {cours_id} non trouvé"
        )
    
    # Récupérer les séances avec les relations
    progression.recalculer(db, {cours_id})
    return (
        db.query(Seance)
        .options(
            joinedload(Seance.cours)
            .joinedload(Cours.matiere),
            joinedload(Seance.cours)
            .joinedload(Cours.prof)
        )
        .filter(Seance.id_cours == cours_id)
        .all()
    )


@router.get("/date/{date_seance}", response_model=List[SeanceResponse])
def list_seances_by_date(date_seance: date, db: Session = Depends(get_db)):
    """Liste toutes les séances d'une date donnée"""
    return (
        db.query(Seance)
        .options(
            joinedload(Seance.cours)
            .joinedload(Cours.matiere),
            joinedload(Seance.cours)
            .joinedload(Cours.prof)
        )
        .filter(Seance.date_seance == date_seance)
        .all()
    )


@router.get("/statut/{statut}", response_model=List[SeanceResponse])
def list_seances_by_statut(statut: StatutSeance, db: Session = Depends(get_db)):
    """Liste toutes les séances avec un statut donné"""
    return (
        db.query(Seance)
        .options(
            joinedload(Seance.cours)
            .joinedload(Cours.matiere),
            joinedload(Seance.cours)
            .joinedload(Cours.prof)
        )
        .filter(Seance.statut == statut)
        .all()
    )


@router.get("/{seance_id}", response_model=SeanceResponse)
def get_seance(seance_id: int, db: Session = Depends(get_db)):
    """Récupère une séance par son ID"""
    seance = (
        db.query(Seance)
        .options(
            joinedload(Seance.cours)
            .joinedload(Cours.matiere),
            joinedload(Seance.cours)
            .joinedload(Cours.prof)
        )
        .filter(Seance.id_seance == seance_id)  # CORRECTION : id_seance
        .first()
    )
    
    if not seance:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Séance {seance_id} non trouvée"
        )
    return seance


@router.post("/serie", response_model=List[SeanceResponse], status_code=status.HTTP_201_CREATED)
def create_seance_serie(data: SeanceSerieCreate, db: Session = Depends(get_db)):
    """
    Crée une séance répétée CHAQUE SEMAINE (même jour, mêmes heures) de la
    date indiquée jusqu'à « repeter_jusqu_au » incluse.
    """
    cours = crud_cours.get_cours(db, data.id_cours)
    if not cours:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Cours {data.id_cours} non trouvé"
        )

    try:
        creees = crud.create_serie(db, data)
    except ValueError as erreur:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(erreur)
        )

    # Les séances déjà passées comptent tout de suite dans la progression
    progression.recalculer(db, {data.id_cours})

    ids = [s.id_seance for s in creees]
    return (
        db.query(Seance)
        .options(
            joinedload(Seance.cours).joinedload(Cours.matiere),
            joinedload(Seance.cours).joinedload(Cours.prof),
        )
        .filter(Seance.id_seance.in_(ids))
        .order_by(Seance.date_seance)
        .all()
    )


@router.post("/", response_model=SeanceResponse, status_code=status.HTTP_201_CREATED)
def create_seance(seance: SeanceCreate, db: Session = Depends(get_db)):
    """Crée une nouvelle séance"""
    # Vérifier que le cours existe
    cours = crud_cours.get_cours(db, seance.id_cours)
    if not cours:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Cours {seance.id_cours} non trouvé"
        )
    
    # Vérifier que l'heure de fin est après l'heure de début
    if seance.heure_fin <= seance.heure_debut:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="L'heure de fin doit être après l'heure de début"
        )
    
    created = crud.create_seance(db, seance)
    # Une séance passée compte tout de suite dans la progression du cours
    progression.recalculer(db, {seance.id_cours})
    db.refresh(created)
    return created


@router.put("/{seance_id}", response_model=SeanceResponse)
def update_seance(
    seance_id: int,
    seance: SeanceUpdate,
    db: Session = Depends(get_db)
):
    """Met à jour une séance"""
    # Vérifier le cours si fourni
    if seance.id_cours is not None:
        cours = crud_cours.get_cours(db, seance.id_cours)
        if not cours:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Cours {seance.id_cours} non trouvé"
            )
    
    # Vérifier les heures si fournies
    if seance.heure_debut is not None and seance.heure_fin is not None:
        if seance.heure_fin <= seance.heure_debut:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="L'heure de fin doit être après l'heure de début"
            )
    
    avant = crud.get_seance(db, seance_id)
    ancien_cours = avant.id_cours if avant else None

    db_seance = crud.update_seance(db, seance_id, seance)
    if not db_seance:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Séance {seance_id} non trouvée"
        )

    # Recalculer la progression (ancien et nouveau cours si la séance a changé de cours)
    progression.recalculer(db, {ancien_cours, db_seance.id_cours})

    # Recharger avec les relations pour la réponse
    return get_seance(seance_id, db)


@router.delete("/{seance_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_seance(seance_id: int, db: Session = Depends(get_db)):
    """Supprime une séance"""
    existante = crud.get_seance(db, seance_id)
    id_cours = existante.id_cours if existante else None

    if not crud.delete_seance(db, seance_id):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Séance {seance_id} non trouvée"
        )

    # Les heures de cette séance ne comptent plus dans la progression
    progression.recalculer(db, {id_cours})


@router.delete("/{seance_id}/serie")
def delete_seance_et_suivantes(seance_id: int, db: Session = Depends(get_db)):
    """
    Supprime cette séance ET toutes les suivantes de la même répétition
    hebdomadaire (les séances passées de la série sont conservées).
    Pour une séance isolée, supprime uniquement cette séance.
    """
    resultat = crud.delete_serie_a_partir_de(db, seance_id)
    if resultat is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Séance {seance_id} non trouvée"
        )

    nombre, id_cours = resultat
    progression.recalculer(db, {id_cours})
    return {"supprimees": nombre}


@router.patch("/{seance_id}/annuler", response_model=SeanceResponse)
def cancel_seance(seance_id: int, db: Session = Depends(get_db)):
    """Annule une séance"""
    db_seance = crud.cancel_seance(db, seance_id)
    if not db_seance:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Séance {seance_id} non trouvée"
        )
    
    # Une séance annulée ne compte pas dans la progression
    progression.recalculer(db, {db_seance.id_cours})

    # Recharger avec les relations pour la réponse
    return get_seance(seance_id, db)