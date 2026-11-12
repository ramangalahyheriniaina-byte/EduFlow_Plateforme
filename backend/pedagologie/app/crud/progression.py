"""
Calcul AUTOMATIQUE de la progression des cours.

Règle :
  - une séance est « terminée » quand son heure de fin est passée
    (sauf si elle est annulée) ;
  - le cumul d'un cours = somme des durées de ses séances terminées
    (en heures, décimales : 1h30 = 1.5) ;
  - la progression = cumul / heures totales de la matière ;
  - le statut du cours suit : non commencé -> en cours -> terminé.

On ne fait jamais « reculer » un statut posé à la main : une séance marquée
« en cours » ou « terminée » depuis le dashboard le reste.

Fuseau horaire : les heures des séances sont saisies à l'heure locale. Le
serveur tournant en UTC, on applique un décalage (variable d'environnement
APP_UTC_OFFSET_HOURS, 3 par défaut = Madagascar).
"""
import os
from datetime import datetime, time, timedelta, timezone
from typing import Iterable, Optional

from sqlalchemy.orm import Session, joinedload

from app.models.cours import Cours, StatutCours
from app.models.seance import Seance, StatutSeance


def _decalage_heures() -> float:
    try:
        return float(os.environ.get("APP_UTC_OFFSET_HOURS", "3"))
    except ValueError:
        return 3.0


def maintenant_local() -> datetime:
    """Date et heure actuelles à l'heure locale (sans fuseau)."""
    return (datetime.now(timezone.utc) + timedelta(hours=_decalage_heures())).replace(
        tzinfo=None
    )


def duree_heures(debut: Optional[time], fin: Optional[time]) -> float:
    """Durée en heures entre deux heures (ex: 08:00 -> 09:30 = 1.5)."""
    if debut is None or fin is None:
        return 0.0
    minutes = (fin.hour * 60 + fin.minute) - (debut.hour * 60 + debut.minute)
    return max(minutes, 0) / 60.0


def _avancer_statut_seance(seance: Seance, maintenant: datetime) -> bool:
    """Fait avancer le statut d'une séance selon l'horloge. True si modifié."""
    if seance.statut in (StatutSeance.ANNULE, StatutSeance.TERMINE):
        return False
    if seance.date_seance is None or seance.heure_debut is None or seance.heure_fin is None:
        return False

    debut = datetime.combine(seance.date_seance, seance.heure_debut)
    fin = datetime.combine(seance.date_seance, seance.heure_fin)

    if maintenant >= fin:
        seance.statut = StatutSeance.TERMINE
        return True
    if maintenant >= debut and seance.statut == StatutSeance.PREVU:
        seance.statut = StatutSeance.EN_COURS
        return True
    return False


def recalculer(db: Session, cours_ids: Optional[Iterable[int]] = None) -> None:
    """
    Met à jour le statut des séances, puis le cumul et le statut des cours.

    cours_ids : limite le calcul à ces cours (None = tous les cours).
    """
    ids = None
    if cours_ids is not None:
        ids = {i for i in cours_ids if i is not None}
        if not ids:
            return

    maintenant = maintenant_local()

    # 1) Séances : statuts selon l'horloge
    requete_seances = db.query(Seance)
    if ids is not None:
        requete_seances = requete_seances.filter(Seance.id_cours.in_(ids))
    seances = requete_seances.all()

    modifie = False
    cumuls = {}
    en_cours = set()

    for seance in seances:
        if _avancer_statut_seance(seance, maintenant):
            modifie = True
        if seance.statut == StatutSeance.TERMINE:
            cumuls[seance.id_cours] = cumuls.get(seance.id_cours, 0.0) + duree_heures(
                seance.heure_debut, seance.heure_fin
            )
        elif seance.statut == StatutSeance.EN_COURS:
            en_cours.add(seance.id_cours)

    # 2) Cours : cumul et statut
    requete_cours = db.query(Cours).options(joinedload(Cours.matiere))
    if ids is not None:
        requete_cours = requete_cours.filter(Cours.id_cours.in_(ids))

    for cours in requete_cours.all():
        cumul = round(cumuls.get(cours.id_cours, 0.0), 2)
        total = (cours.matiere.heure_totale or 0) if cours.matiere else 0

        if total > 0 and cumul >= total:
            statut = StatutCours.TERMINE
        elif cumul > 0 or cours.id_cours in en_cours:
            statut = StatutCours.EN_COURS
        else:
            statut = StatutCours.NON_COMMENCE

        if (cours.cumul or 0) != cumul:
            cours.cumul = cumul
            modifie = True
        if cours.statut != statut:
            cours.statut = statut
            modifie = True

    if modifie:
        db.commit()