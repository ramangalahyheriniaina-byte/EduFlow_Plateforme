"""
Opérations sur les notes de cours
"""
from sqlalchemy.orm import Session

from app.models.note_cours import NoteCours
from app.schemas.note_cours import NoteCoursUpsert


def get_note(db: Session, id_note: int):
    return db.query(NoteCours).filter(NoteCours.id_note == id_note).first()


def get_notes_by_cours(db: Session, id_cours: int):
    """Notes d'un cours, la plus récente d'abord"""
    return (
        db.query(NoteCours)
        .filter(NoteCours.id_cours == id_cours)
        .order_by(NoteCours.date_note.desc(), NoteCours.id_note.desc())
        .all()
    )


def upsert_note(db: Session, data: NoteCoursUpsert):
    """Crée la note du cours pour cette date, ou la remplace si elle existe déjà"""
    note = (
        db.query(NoteCours)
        .filter(NoteCours.id_cours == data.id_cours, NoteCours.date_note == data.date_note)
        .first()
    )

    if note:
        note.fait = data.fait
        note.a_venir = data.a_venir
    else:
        note = NoteCours(
            id_cours=data.id_cours,
            date_note=data.date_note,
            fait=data.fait,
            a_venir=data.a_venir,
        )
        db.add(note)

    db.commit()
    db.refresh(note)
    return note


def delete_note(db: Session, id_note: int) -> bool:
    note = get_note(db, id_note)
    if not note:
        return False
    db.delete(note)
    db.commit()
    return True