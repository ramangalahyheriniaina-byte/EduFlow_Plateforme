"""
Opérations sur les notes de cours
"""
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.models.classe import Classe
from app.models.cours import Cours
from app.models.matiere import Matiere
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


def get_notes_lecture_prof(db: Session, id_prof: int):
    """
    Notes « ce qui a été fait » de tous les cours d'un professeur, avec la
    matière et la classe. Les notes qui ne contiennent que « à prévoir » sont
    exclues, et « à prévoir » n'est jamais lu ici (usage : vue administrateur).
    """
    lignes = (
        db.query(NoteCours, Matiere.nom_matiere, Classe.nom_classe)
        .join(Cours, Cours.id_cours == NoteCours.id_cours)
        .outerjoin(Matiere, Matiere.id_matiere == Cours.id_matiere)
        .outerjoin(Classe, Classe.id_classe == Matiere.id_classe)
        .filter(Cours.id_prof == id_prof, NoteCours.fait.isnot(None))
        .order_by(NoteCours.date_note.desc(), NoteCours.id_note.desc())
        .all()
    )

    return [
        {
            "id_note": note.id_note,
            "id_cours": note.id_cours,
            "date_note": note.date_note,
            "fait": note.fait,
            "matiere": matiere,
            "classe": classe,
            "updated_at": note.updated_at,
        }
        for note, matiere, classe in lignes
    ]


def get_resume_notes_profs(db: Session):
    """Nombre de notes « fait » et date de la dernière, pour chaque professeur"""
    lignes = (
        db.query(
            Cours.id_prof,
            func.count(NoteCours.id_note),
            func.max(NoteCours.date_note),
        )
        .join(NoteCours, NoteCours.id_cours == Cours.id_cours)
        .filter(Cours.id_prof.isnot(None), NoteCours.fait.isnot(None))
        .group_by(Cours.id_prof)
        .all()
    )

    return [
        {"id_prof": id_prof, "nb_notes": nombre, "derniere_note": derniere}
        for id_prof, nombre, derniere in lignes
    ]