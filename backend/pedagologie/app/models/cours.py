"""
Modèle SQLAlchemy pour la table cours
"""
from sqlalchemy import Column, Integer, Float, String, ForeignKey, Enum
from sqlalchemy.orm import relationship
from app.database import Base
import enum


class StatutCours(str, enum.Enum):
    """Énumération pour le statut d'un cours"""
    NON_COMMENCE = "non_commence"
    EN_COURS = "en_cours"
    TERMINE = "termine"


class Cours(Base):
    __tablename__ = "cours"

    id_cours = Column(Integer, primary_key=True, autoincrement=True)
    statut = Column(Enum(StatutCours, name="statut_cours"), default=StatutCours.NON_COMMENCE)
    id_matiere = Column(Integer, ForeignKey("matiere.id_matiere"))
    id_prof = Column(Integer, ForeignKey("prof.id_prof"))
    # Heures déjà effectuées (décimales : 1h30 = 1.5). Recalculé automatiquement
    # à partir des séances terminées (voir app/crud/progression.py).
    cumul = Column(Float, default=0)

    # Relations
    matiere = relationship("Matiere", back_populates="cours")
    prof = relationship("Prof", back_populates="cours")
    # Supprimer un cours supprime ses séances (sinon elles restaient sans cours
    # et faisaient planter la liste des séances : erreur 500)
    seances = relationship(
        "Seance", back_populates="cours", cascade="all, delete-orphan"
    )
    # Notes du professeur : supprimées avec le cours
    notes = relationship(
        "NoteCours", back_populates="cours", cascade="all, delete-orphan"
    )

    def __repr__(self):
        return f"<Cours(id={self.id_cours}, statut={self.statut}, cumul={self.cumul})>"