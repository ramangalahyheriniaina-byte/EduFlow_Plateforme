"""
Modèles SQLAlchemy : étudiants et historique de leurs changements
"""
from sqlalchemy import (
    Column, Date, DateTime, ForeignKey, Index, Integer, String, Text, func,
)
from sqlalchemy.orm import relationship

from app.database import Base

STATUT_ACTIF = "actif"
STATUT_QUITTE = "quitte"


class Etudiant(Base):
    """
    Étudiant inscrit. L'email relie la fiche au compte de l'étudiant (rôle
    « etudiant ») : il retrouve ainsi sa classe et son emploi du temps.
    """
    __tablename__ = "etudiant"

    id_etudiant = Column(Integer, primary_key=True, autoincrement=True)
    nom_complet = Column(String(150), nullable=False)
    email = Column(String(255), nullable=True)  # en minuscules, unique
    filiere = Column(String(100), nullable=True)
    id_classe = Column(
        Integer, ForeignKey("classe.id_classe", ondelete="SET NULL"), nullable=True, index=True
    )
    statut = Column(String(20), nullable=False, default=STATUT_ACTIF)  # actif | quitte
    date_inscription = Column(Date, server_default=func.current_date())
    date_depart = Column(Date, nullable=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())

    classe = relationship("Classe")
    historique = relationship(
        "EtudiantHistorique",
        back_populates="etudiant",
        cascade="all, delete-orphan",
        order_by="EtudiantHistorique.id_historique.desc()",
    )

    # Un email = un seul étudiant (insensible à la casse) ; plusieurs sans email possibles
    __table_args__ = (Index("ux_etudiant_email", func.lower(email), unique=True),)

    @property
    def nom_classe(self):
        return self.classe.nom_classe if self.classe else None

    def __repr__(self):
        return f"<Etudiant(id={self.id_etudiant}, nom={self.nom_complet}, statut={self.statut})>"


class EtudiantHistorique(Base):
    """Trace des changements en cours d'année (inscription, filière, classe, départ…)"""
    __tablename__ = "etudiant_historique"

    id_historique = Column(Integer, primary_key=True, autoincrement=True)
    id_etudiant = Column(
        Integer, ForeignKey("etudiant.id_etudiant", ondelete="CASCADE"), nullable=False, index=True
    )
    date_changement = Column(DateTime, server_default=func.now())
    type = Column(String(30), nullable=False)
    detail = Column(Text, nullable=True)

    etudiant = relationship("Etudiant", back_populates="historique")