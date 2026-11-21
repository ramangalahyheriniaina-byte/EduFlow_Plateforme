"""
Schémas Pydantic du Messenger (entrées de l'API).
Les réponses sont construites par app/crud/messenger.py (dictionnaires JSON).
"""
import re
from typing import List, Literal, Optional

from pydantic import BaseModel, Field, field_validator, model_validator

TypeSource = Literal["classe_etudiants", "classe_profs", "tous_profs", "tous_etudiants"]

_COULEUR = re.compile(r"^#[0-9a-fA-F]{6}$")


def _nettoyer(valeur: Optional[str]) -> Optional[str]:
    if valeur is None:
        return None
    valeur = valeur.strip()
    return valeur or None


class SourceIn(BaseModel):
    """Règle d'alimentation d'un groupe : « tous les étudiants de la classe 3 »..."""
    type: TypeSource
    id_classe: Optional[int] = None

    @model_validator(mode="after")
    def _classe_requise(self):
        if self.type in ("classe_etudiants", "classe_profs") and self.id_classe is None:
            raise ValueError("Choisissez une classe")
        if self.type in ("tous_profs", "tous_etudiants"):
            self.id_classe = None
        return self


class ApercuRequest(BaseModel):
    sources: List[SourceIn] = []
    emails: List[str] = []


class ConversationCreate(BaseModel):
    type: Literal["groupe", "direct"] = "groupe"
    nom: Optional[str] = Field(None, max_length=120)
    description: Optional[str] = Field(None, max_length=500)
    emoji: Optional[str] = Field(None, max_length=16)
    couleur: Optional[str] = None
    sources: List[SourceIn] = []
    # Personnes ajoutées une par une (ou l'interlocuteur d'un message direct)
    emails: List[str] = []

    @field_validator("nom", "description", "emoji", mode="before")
    @classmethod
    def _texte(cls, v):
        return _nettoyer(v)

    @field_validator("couleur")
    @classmethod
    def _couleur(cls, v):
        if v is None:
            return v
        if not _COULEUR.match(v):
            raise ValueError("Couleur invalide (attendu : #RRGGBB)")
        return v

    @model_validator(mode="after")
    def _coherence(self):
        if self.type == "direct":
            if len(self.emails) != 1 or self.sources:
                raise ValueError("Un message direct concerne exactement une personne")
        else:
            if not self.nom:
                raise ValueError("Donnez un nom au groupe")
            if not self.sources and not self.emails:
                raise ValueError("Ajoutez au moins une classe ou une personne")
        return self


class ConversationUpdate(BaseModel):
    nom: Optional[str] = Field(None, max_length=120)
    description: Optional[str] = Field(None, max_length=500)
    emoji: Optional[str] = Field(None, max_length=16)
    couleur: Optional[str] = None

    @field_validator("nom", "description", "emoji", mode="before")
    @classmethod
    def _texte(cls, v):
        return _nettoyer(v)

    @field_validator("couleur")
    @classmethod
    def _couleur(cls, v):
        if v is not None and not _COULEUR.match(v):
            raise ValueError("Couleur invalide (attendu : #RRGGBB)")
        return v


class CompositionUpdate(BaseModel):
    """Nouvelle composition d'un groupe : sources automatiques + personnes ajoutées à la main."""
    sources: List[SourceIn] = []
    emails: List[str] = []


class MessageCreate(BaseModel):
    contenu: str = Field(..., max_length=4000)
    reponse_a_id: Optional[int] = None

    @field_validator("contenu")
    @classmethod
    def _non_vide(cls, v):
        v = v.strip()
        if not v:
            raise ValueError("Le message est vide")
        return v


class MessageUpdate(BaseModel):
    contenu: str = Field(..., max_length=4000)

    @field_validator("contenu")
    @classmethod
    def _non_vide(cls, v):
        v = v.strip()
        if not v:
            raise ValueError("Le message est vide")
        return v


class ReactionIn(BaseModel):
    """emoji = None : retire sa réaction."""
    emoji: Optional[str] = Field(None, max_length=16)


class LuIn(BaseModel):
    jusqua_id: int
