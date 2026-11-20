"""
Module des routers FastAPI
"""
from app.routers import annee_scolaire
from app.routers import classe
from app.routers import prof
from app.routers import matiere
from app.routers import cours
from app.routers import seance
from app.routers import note_cours
from app.routers import etudiant

__all__ = [
    "annee_scolaire",
    "classe",
    "prof",
    "matiere",
    "cours",
    "seance",
    "note_cours",
    "etudiant"
]