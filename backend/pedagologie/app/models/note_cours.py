"""
Modèle SQLAlchemy pour la table note_cours (cahier de notes du professeur)
"""
from sqlalchemy import Column, Date, DateTime, ForeignKey, Integer, Text, UniqueConstraint, func
from sqlalchemy.orm import relationship

from app.database import Base


class NoteCours(Base):
    """
    Note d'un professeur pour un cours à une date donnée :
      - fait    : ce qui a été fait pendant la séance
      - a_venir : ce qui est prévu ensuite (prochain sujet, à préparer)
    Une seule note par cours et par date (elle est mise à jour si on la réécrit).
    """
    __tablename__ = "note_cours"
    __table_args__ = (
        UniqueConstraint("id_cours", "date_note", name="uq_note_cours_date"),
    )

    id_note = Column(Integer, primary_key=True, autoincrement=True)
    id_cours = Column(
        Integer, ForeignKey("cours.id_cours", ondelete="CASCADE"), nullable=False, index=True
    )
    date_note = Column(Date, nullable=False)
    fait = Column(Text, nullable=True)
    a_venir = Column(Text, nullable=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())

    cours = relationship("Cours", back_populates="notes")

    def __repr__(self):
        return f"<NoteCours(id={self.id_note}, cours={self.id_cours}, date={self.date_note})>"