"""
Modèles SQLAlchemy du Messenger (conversations de groupe et messages directs).

Identité d'un participant = son EMAIL (en minuscules), le même lien que celui
déjà utilisé entre un compte, fiche étudiant et fiche professeur.

Un groupe peut être « alimenté » par des SOURCES (ex : « étudiants de la classe
L2 Info ») : ses membres sont alors recalculés automatiquement quand la classe
change (nouvel étudiant, étudiant déplacé...). Voir app/crud/messenger.py.
"""
from sqlalchemy import (
    Boolean, Column, DateTime, ForeignKey, Integer, String, Text,
    UniqueConstraint, func,
)
from sqlalchemy.orm import relationship

from app.database import Base

TYPE_GROUPE = "groupe"
TYPE_DIRECT = "direct"

SOURCE_CLASSE_ETUDIANTS = "classe_etudiants"
SOURCE_CLASSE_PROFS = "classe_profs"
SOURCE_TOUS_PROFS = "tous_profs"
SOURCE_TOUS_ETUDIANTS = "tous_etudiants"

ORIGINE_CREATEUR = "createur"
ORIGINE_MANUEL = "manuel"
ORIGINE_AUTO = "auto"


class MsgConversation(Base):
    __tablename__ = "msg_conversation"

    id_conversation = Column(Integer, primary_key=True, autoincrement=True)
    type = Column(String(10), nullable=False, default=TYPE_GROUPE)
    nom = Column(String(120), nullable=True)           # vide pour un message direct
    description = Column(String(500), nullable=True)
    emoji = Column(String(16), nullable=True)
    couleur = Column(String(9), nullable=True)         # « #RRGGBB »
    cree_par = Column(String(255), nullable=False)     # email du créateur
    # Message direct : « email_a|email_b » (emails triés) -> une seule conversation par paire
    cle_direct = Column(String(520), nullable=True, unique=True)
    created_at = Column(DateTime, server_default=func.now())
    derniere_activite = Column(DateTime, server_default=func.now(), index=True)

    sources = relationship(
        "MsgSource", back_populates="conversation", cascade="all, delete-orphan"
    )
    membres = relationship(
        "MsgMembre", back_populates="conversation", cascade="all, delete-orphan"
    )
    messages = relationship(
        "MsgMessage", back_populates="conversation", cascade="all, delete-orphan"
    )


class MsgSource(Base):
    """Règle d'alimentation automatique d'un groupe (par classe, tous les profs...)."""
    __tablename__ = "msg_source"
    __table_args__ = (
        UniqueConstraint("id_conversation", "type", "id_classe", name="uq_msg_source"),
    )

    id_source = Column(Integer, primary_key=True, autoincrement=True)
    id_conversation = Column(
        Integer, ForeignKey("msg_conversation.id_conversation", ondelete="CASCADE"),
        nullable=False, index=True,
    )
    type = Column(String(30), nullable=False)
    # Classe concernée (NULL pour tous_profs / tous_etudiants). Pas de clé étrangère
    # volontairement : supprimer une classe ne doit pas casser un groupe.
    id_classe = Column(Integer, nullable=True)

    conversation = relationship("MsgConversation", back_populates="sources")


class MsgMembre(Base):
    __tablename__ = "msg_membre"
    __table_args__ = (
        UniqueConstraint("id_conversation", "email", name="uq_msg_membre"),
    )

    id_membre = Column(Integer, primary_key=True, autoincrement=True)
    id_conversation = Column(
        Integer, ForeignKey("msg_conversation.id_conversation", ondelete="CASCADE"),
        nullable=False, index=True,
    )
    email = Column(String(255), nullable=False, index=True)
    nom = Column(String(150), nullable=False)
    role = Column(String(20), nullable=False)          # admin | prof | etudiant
    origine = Column(String(10), nullable=False, default=ORIGINE_MANUEL)
    est_admin_groupe = Column(Boolean, nullable=False, default=False)
    dernier_lu_id = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime, server_default=func.now())

    conversation = relationship("MsgConversation", back_populates="membres")


class MsgMessage(Base):
    __tablename__ = "msg_message"

    id_message = Column(Integer, primary_key=True, autoincrement=True)
    id_conversation = Column(
        Integer, ForeignKey("msg_conversation.id_conversation", ondelete="CASCADE"),
        nullable=False, index=True,
    )
    auteur_email = Column(String(255), nullable=True)  # NULL pour un message système
    auteur_nom = Column(String(150), nullable=True)
    auteur_role = Column(String(20), nullable=True)
    contenu = Column(Text, nullable=False)
    systeme = Column(Boolean, nullable=False, default=False)
    reponse_a_id = Column(Integer, nullable=True)
    modifie = Column(Boolean, nullable=False, default=False)
    supprime = Column(Boolean, nullable=False, default=False)
    created_at = Column(DateTime, server_default=func.now())

    conversation = relationship("MsgConversation", back_populates="messages")
    reactions = relationship(
        "MsgReaction", back_populates="message", cascade="all, delete-orphan"
    )


class MsgReaction(Base):
    """Une seule réaction par personne et par message (comme dans Messenger)."""
    __tablename__ = "msg_reaction"
    __table_args__ = (
        UniqueConstraint("id_message", "email", name="uq_msg_reaction"),
    )

    id_reaction = Column(Integer, primary_key=True, autoincrement=True)
    id_message = Column(
        Integer, ForeignKey("msg_message.id_message", ondelete="CASCADE"),
        nullable=False, index=True,
    )
    email = Column(String(255), nullable=False)
    emoji = Column(String(16), nullable=False)

    message = relationship("MsgMessage", back_populates="reactions")
