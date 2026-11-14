"""
Schémas Pydantic des notes de cours
"""
from datetime import date, datetime
from typing import Optional

from pydantic import BaseModel, Field, field_validator, model_validator


def _nettoyer(valeur: Optional[str]) -> Optional[str]:
    """Supprime les espaces en trop ; un texte vide devient None."""
    if valeur is None:
        return None
    valeur = valeur.strip()
    return valeur or None


class NoteCoursUpsert(BaseModel):
    """Création ou mise à jour de la note d'un cours pour une date"""
    id_cours: int
    date_note: date
    fait: Optional[str] = Field(None, max_length=5000, description="Ce qui a été fait")
    a_venir: Optional[str] = Field(None, max_length=5000, description="Ce qui est prévu ensuite")

    @field_validator("fait", "a_venir", mode="before")
    @classmethod
    def _valider_texte(cls, v):
        return _nettoyer(v)

    @model_validator(mode="after")
    def _au_moins_un_texte(self):
        if self.fait is None and self.a_venir is None:
            raise ValueError("Écrivez ce qui a été fait et/ou ce qui est prévu")
        return self


class NoteCoursResponse(BaseModel):
    """Note renvoyée par l'API"""
    id_note: int
    id_cours: int
    date_note: date
    fait: Optional[str] = None
    a_venir: Optional[str] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None

    class Config:
        from_attributes = True


class NoteLectureAdmin(BaseModel):
    """
    Note vue par l'administrateur : LECTURE SEULE et uniquement « ce qui a été
    fait ». Le champ « à prévoir » n'existe volontairement pas ici : il ne peut
    donc jamais être renvoyé à l'administrateur.
    """
    id_note: int
    id_cours: int
    date_note: date
    fait: str
    matiere: Optional[str] = None
    classe: Optional[str] = None
    updated_at: Optional[datetime] = None


class ResumeNotesProf(BaseModel):
    """Résumé des notes d'un professeur (liste de l'administrateur)"""
    id_prof: int
    nb_notes: int
    derniere_note: Optional[date] = None