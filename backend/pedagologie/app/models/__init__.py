"""
Module des modèles SQLAlchemy
"""
from app.models.annee_scolaire import AnneeScolaire
from app.models.classe import Classe
from app.models.prof import Prof
from app.models.matiere import Matiere
from app.models.cours import Cours, StatutCours
from app.models.seance import Seance, StatutSeance
from app.models.note_cours import NoteCours
from app.models.etudiant import Etudiant, EtudiantHistorique
from app.models.messenger import (
    MsgConversation, MsgSource, MsgMembre, MsgMessage, MsgReaction,
)

__all__ = [
    "AnneeScolaire",
    "Classe",
    "Prof",
    "Matiere",
    "Cours",
    "StatutCours",
    "Seance",
    "StatutSeance",
    "NoteCours",
    "Etudiant",
    "EtudiantHistorique",
    "MsgConversation",
    "MsgSource",
    "MsgMembre",
    "MsgMessage",
    "MsgReaction",
]