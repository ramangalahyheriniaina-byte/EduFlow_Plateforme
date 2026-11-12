"""
Opérations CRUD pour la séance
"""
import uuid
from datetime import date, timedelta

from sqlalchemy.orm import Session

from app.models.seance import Seance, StatutSeance
from app.schemas.seance import SeanceCreate, SeanceSerieCreate, SeanceUpdate

# Garde-fou : nombre maximum de séances créées d'un coup (≈ 1 an et demi)
MAX_OCCURRENCES = 80


def get_seance(db: Session, seance_id: int):
    """Récupère une séance par son ID"""
    return db.query(Seance).filter(Seance.id_seance == seance_id).first()


def get_seances(db: Session, skip: int = 0, limit: int = 100):
    """Récupère toutes les séances avec pagination"""
    return db.query(Seance).offset(skip).limit(limit).all()


def get_seances_by_cours(db: Session, cours_id: int):
    """Récupère toutes les séances d'un cours"""
    return db.query(Seance).filter(Seance.id_cours == cours_id).all()


def get_seances_by_date(db: Session, date_seance: date):
    """Récupère toutes les séances d'une date donnée"""
    return db.query(Seance).filter(Seance.date_seance == date_seance).all()


def get_seances_by_statut(db: Session, statut: StatutSeance):
    """Récupère toutes les séances avec un statut donné"""
    return db.query(Seance).filter(Seance.statut == statut).all()


def create_seance(db: Session, seance: SeanceCreate):
    """Crée une nouvelle séance"""
    db_seance = Seance(**seance.model_dump())
    db.add(db_seance)
    db.commit()
    db.refresh(db_seance)
    return db_seance


def update_seance(db: Session, seance_id: int, seance: SeanceUpdate):
    """Met à jour une séance"""
    db_seance = get_seance(db, seance_id)
    if db_seance:
        update_data = seance.model_dump(exclude_unset=True)
        for key, value in update_data.items():
            setattr(db_seance, key, value)
        db.commit()
        db.refresh(db_seance)
    return db_seance


def delete_seance(db: Session, seance_id: int):
    """Supprime une séance"""
    db_seance = get_seance(db, seance_id)
    if db_seance:
        db.delete(db_seance)
        db.commit()
        return True
    return False


def cancel_seance(db: Session, seance_id: int):
    """Annule une séance"""
    db_seance = get_seance(db, seance_id)
    if db_seance:
        db_seance.statut = StatutSeance.ANNULE
        db.commit()
        db.refresh(db_seance)
    return db_seance


def create_serie(db: Session, data: SeanceSerieCreate):
    """
    Crée une séance répétée chaque semaine, de data.date_seance jusqu'à
    data.repeter_jusqu_au (incluse). Toutes les séances partagent un serie_id.
    Lève ValueError si les paramètres sont invalides.
    """
    if data.heure_fin <= data.heure_debut:
        raise ValueError("L'heure de fin doit être après l'heure de début")
    if data.repeter_jusqu_au < data.date_seance:
        raise ValueError("La date de fin de répétition précède la première séance")

    dates = []
    jour = data.date_seance
    while jour <= data.repeter_jusqu_au:
        dates.append(jour)
        jour += timedelta(days=7)

    if len(dates) > MAX_OCCURRENCES:
        raise ValueError(
            f"Trop de séances ({len(dates)}) : maximum {MAX_OCCURRENCES}. "
            "Choisissez une date de fin plus proche."
        )

    serie_id = str(uuid.uuid4())
    seances = [
        Seance(
            id_cours=data.id_cours,
            date_seance=jour,
            heure_debut=data.heure_debut,
            heure_fin=data.heure_fin,
            statut=StatutSeance.PREVU,
            serie_id=serie_id,
        )
        for jour in dates
    ]
    db.add_all(seances)
    db.commit()
    return seances


def delete_serie_a_partir_de(db: Session, seance_id: int):
    """
    Supprime cette séance ET les suivantes de la même répétition.
    Pour une séance isolée, supprime seulement cette séance.
    Retourne (nombre de séances supprimées, id du cours) ou None si introuvable.
    """
    seance = get_seance(db, seance_id)
    if not seance:
        return None

    id_cours = seance.id_cours
    if seance.serie_id:
        a_supprimer = (
            db.query(Seance)
            .filter(
                Seance.serie_id == seance.serie_id,
                Seance.date_seance >= seance.date_seance,
            )
            .all()
        )
    else:
        a_supprimer = [seance]

    for s in a_supprimer:
        db.delete(s)
    db.commit()
    return len(a_supprimer), id_cours