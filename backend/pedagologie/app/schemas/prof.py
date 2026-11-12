"""
Schémas Pydantic pour la validation des données du professeur
"""
import re
from typing import Optional

from pydantic import BaseModel, Field, field_validator

_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
_TEL_RE = re.compile(r"^[0-9+()\-.\s]{6,30}$")


def _nettoyer(valeur: Optional[str]) -> Optional[str]:
    """Supprime les espaces ; une chaîne vide devient None."""
    if valeur is None:
        return None
    valeur = valeur.strip()
    return valeur or None


class ProfBase(BaseModel):
    """Schéma de base pour le professeur"""
    nom_prof: str = Field(..., max_length=100, description="Nom de famille du professeur")
    prenom_prof: Optional[str] = Field(None, max_length=100, description="Prénom")
    telephone: Optional[str] = Field(None, max_length=30, description="Numéro de téléphone")
    email: Optional[str] = Field(
        None, max_length=255,
        description="Email = lien avec le compte du professeur",
    )

    @field_validator("nom_prof")
    @classmethod
    def _valider_nom(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Le nom est obligatoire")
        return v

    @field_validator("prenom_prof", mode="before")
    @classmethod
    def _valider_prenom(cls, v):
        return _nettoyer(v)

    @field_validator("telephone", mode="before")
    @classmethod
    def _valider_telephone(cls, v):
        v = _nettoyer(v)
        if v is not None and not _TEL_RE.match(v):
            raise ValueError("Numéro de téléphone invalide")
        return v

    @field_validator("email", mode="before")
    @classmethod
    def _valider_email(cls, v):
        v = _nettoyer(v)
        if v is None:
            return None
        v = v.lower()
        if not _EMAIL_RE.match(v):
            raise ValueError("Adresse email invalide")
        return v


class ProfCreate(ProfBase):
    """Schéma pour la création d'un professeur"""
    nb_abs: int = Field(default=0, ge=0, description="Nombre d'absences")


class ProfUpdate(BaseModel):
    """Schéma pour la mise à jour d'un professeur"""
    nom_prof: Optional[str] = Field(None, max_length=100, description="Nom de famille")
    prenom_prof: Optional[str] = Field(None, max_length=100, description="Prénom")
    telephone: Optional[str] = Field(None, max_length=30, description="Téléphone")
    email: Optional[str] = Field(None, max_length=255, description="Email")
    nb_abs: Optional[int] = Field(None, ge=0, description="Nombre d'absences")

    @field_validator("nom_prof", mode="before")
    @classmethod
    def _valider_nom(cls, v):
        v = _nettoyer(v)
        if v is None:
            raise ValueError("Le nom ne peut pas être vide")
        return v

    @field_validator("prenom_prof", mode="before")
    @classmethod
    def _valider_prenom(cls, v):
        return _nettoyer(v)

    @field_validator("telephone", mode="before")
    @classmethod
    def _valider_telephone(cls, v):
        v = _nettoyer(v)
        if v is not None and not _TEL_RE.match(v):
            raise ValueError("Numéro de téléphone invalide")
        return v

    @field_validator("email", mode="before")
    @classmethod
    def _valider_email(cls, v):
        v = _nettoyer(v)
        if v is None:
            return None
        v = v.lower()
        if not _EMAIL_RE.match(v):
            raise ValueError("Adresse email invalide")
        return v


class ProfResponse(BaseModel):
    """Schéma pour la réponse d'un professeur"""
    id_prof: int
    nom_prof: str
    prenom_prof: Optional[str] = None
    telephone: Optional[str] = None
    email: Optional[str] = None
    nb_abs: int = 0

    class Config:
        from_attributes = True