"""
Modèle SQLAlchemy pour la table prof
"""
from sqlalchemy import Column, Integer, String
from sqlalchemy.orm import relationship
from app.database import Base


class Prof(Base):
    __tablename__ = "prof"

    id_prof = Column(Integer, primary_key=True, autoincrement=True)
    # nom_prof = NOM DE FAMILLE (anciennes données : nom complet, prenom_prof vide)
    nom_prof = Column(String(100))
    prenom_prof = Column(String(100), nullable=True)
    telephone = Column(String(30), nullable=True)
    # L'email sert de LIEN avec le compte utilisateur du professeur
    # (il retrouve ainsi son planning et ses cours). Unique, en minuscules.
    email = Column(String(255), nullable=True)
    nb_abs = Column(Integer, default=0)

    # Relations
    cours = relationship("Cours", back_populates="prof")

    def __repr__(self):
        return (
            f"<Prof(id={self.id_prof}, nom={self.nom_prof}, "
            f"prenom={self.prenom_prof}, email={self.email}, absences={self.nb_abs})>"
        )