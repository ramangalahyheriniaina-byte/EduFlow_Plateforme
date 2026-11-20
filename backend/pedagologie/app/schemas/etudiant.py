"""
Schémas Pydantic des étudiants
"""
import re
from datetime import date, datetime
from typing import List, Literal, Optional

from pydantic import BaseModel, Field, field_validator

_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def _nettoyer(valeur: Optional[str]) -> Optional[str]:
    if valeur is None:
        return None
    valeur = " ".join(str(valeur).split())
    return valeur or None


def _verifier_email(valeur: Optional[str]) -> Optional[str]:
    valeur = _nettoyer(valeur)
    if valeur is None:
        return None
    valeur = valeur.lower()
    if not _EMAIL_RE.match(valeur):
        raise ValueError("Adresse email invalide")
    return valeur


Statut = Literal["actif", "quitte"]


class EtudiantCreate(BaseModel):
    """Ajout manuel d'un étudiant (ex: inscription tardive)"""
    nom_complet: str = Field(..., max_length=150)
    email: Optional[str] = Field(None, max_length=255)
    filiere: Optional[str] = Field(None, max_length=100)
    id_classe: Optional[int] = None
    statut: Statut = "actif"

    @field_validator("nom_complet")
    @classmethod
    def _nom(cls, v):
        v = _nettoyer(v)
        if not v or len(v) < 2:
            raise ValueError("Le nom complet est obligatoire")
        return v

    @field_validator("email", mode="before")
    @classmethod
    def _email(cls, v):
        return _verifier_email(v)

    @field_validator("filiere", mode="before")
    @classmethod
    def _filiere(cls, v):
        return _nettoyer(v)


class EtudiantUpdate(BaseModel):
    """Modification d'un étudiant : seuls les champs envoyés sont modifiés"""
    nom_complet: Optional[str] = Field(None, max_length=150)
    email: Optional[str] = Field(None, max_length=255)
    filiere: Optional[str] = Field(None, max_length=100)
    id_classe: Optional[int] = None
    statut: Optional[Statut] = None

    @field_validator("nom_complet", mode="before")
    @classmethod
    def _nom(cls, v):
        if v is None:
            return None
        v = _nettoyer(v)
        if not v or len(v) < 2:
            raise ValueError("Le nom complet ne peut pas être vide")
        return v

    @field_validator("email", mode="before")
    @classmethod
    def _email(cls, v):
        return _verifier_email(v)

    @field_validator("filiere", mode="before")
    @classmethod
    def _filiere(cls, v):
        return _nettoyer(v)


class EtudiantResponse(BaseModel):
    id_etudiant: int
    nom_complet: str
    email: Optional[str] = None
    filiere: Optional[str] = None
    id_classe: Optional[int] = None
    nom_classe: Optional[str] = None
    statut: str
    date_inscription: Optional[date] = None
    date_depart: Optional[date] = None

    class Config:
        from_attributes = True


class HistoriqueResponse(BaseModel):
    id_historique: int
    date_changement: Optional[datetime] = None
    type: str
    detail: Optional[str] = None

    class Config:
        from_attributes = True


class ImportEtudiantItem(BaseModel):
    """Une ligne de la liste PDF"""
    nom_complet: str = Field(..., max_length=150)
    email: Optional[str] = Field(None, max_length=255)
    filiere: Optional[str] = Field(None, max_length=100)
    niveau: Optional[str] = Field(None, max_length=100)  # texte du PDF : « L2 », « Licence 2 »…


class ImportEtudiantsRequest(BaseModel):
    etudiants: List[ImportEtudiantItem] = Field(..., max_length=3000)


class ImportEtudiantsResultat(BaseModel):
    crees: int = 0
    mis_a_jour: int = 0
    inchanges: int = 0
    ignores: int = 0
    avertissements: List[str] = []