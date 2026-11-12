"""
Lecture DIRECTE des programmes présentés sous forme de TABLEAU (sans IA).

Pourquoi : dans un tableau, le niveau (« L1 », « DEUXIÈME ANNÉE (LICENCE 2) »…)
n'est écrit qu'une fois, en haut de chaque groupe de lignes (cellule fusionnée).
Découpé en petits blocs envoyés à l'IA, les blocs du milieu n'avaient plus
aucune indication de niveau : leurs matières étaient perdues. Ici on lit le
tableau avec du code : le niveau est reporté sur toutes les lignes du groupe,
les en-têtes répétés et les sous-totaux sont ignorés, et rien n'est inventé.
"""
import re

import pandas as pd

from niveau import cle_niveau, libelle_pour_cle, normaliser

# Mots qui reconnaissent la colonne « intitulé » (par ordre de priorité)
MOTS_NOM = [
    "intitule", "matiere", "module", "discipline",
    "enseignement", "unite", "designation", "ue", "cours",
]
# Mots qui reconnaissent la colonne « volume horaire »
MOTS_HEURES = ["volume", "heure", "heures", "duree", "vh", "charge"]
MOTS_CREDITS = ["credit", "credits", "ects"]

LONGUEUR_MAX_NOM = 100  # taille de la colonne nom_matiere en base

_RE_TOTAL = re.compile(r"\b(sous total|total)\b")
_RE_NOMBRE = re.compile(r"(\d+(?:[.,]\d+)?)")
_RE_CELLULE_NOMBRE = re.compile(r"^\s*\d+(?:[.,]\d+)?\s*(?:h|heures?)?\s*$", re.IGNORECASE)


def _texte(valeur):
    if valeur is None or (not isinstance(valeur, str) and pd.isna(valeur)):
        return ""
    return " ".join(str(valeur).split())


def _contient_mot(entete_normalise, mots):
    mots_entete = set(entete_normalise.split())
    return any(mot in mots_entete for mot in mots)


def _nombre(cellule):
    """Premier nombre d'une cellule (« 120 h » -> 120.0), sinon None."""
    correspondance = _RE_NOMBRE.search(_texte(cellule))
    if not correspondance:
        return None
    try:
        return float(correspondance.group(1).replace(",", "."))
    except ValueError:
        return None


def _trouver_colonnes(df):
    """Retourne (colonne_nom, colonne_heures, colonne_credits) ou None."""
    entetes = {col: normaliser(col) for col in df.columns}

    col_nom = None
    for mot in MOTS_NOM:
        for col, entete in entetes.items():
            if mot in entete.split():
                col_nom = col
                break
        if col_nom is not None:
            break

    col_heures = next(
        (c for c, e in entetes.items() if c != col_nom and _contient_mot(e, MOTS_HEURES)),
        None,
    )
    col_credits = next(
        (c for c, e in entetes.items()
         if c not in (col_nom, col_heures) and _contient_mot(e, MOTS_CREDITS)),
        None,
    )

    # Secours : on devine d'après le CONTENU des colonnes
    if col_heures is None and col_credits is None:
        for col in df.columns:
            if col == col_nom or "coeff" in entetes[col]:
                continue
            valeurs = [_texte(v) for v in df[col] if _texte(v)]
            if valeurs and sum(bool(_RE_CELLULE_NOMBRE.match(v)) for v in valeurs) >= 0.5 * len(valeurs):
                col_heures = col
                break

    if col_nom is None:
        candidates = [c for c in df.columns if c not in (col_heures, col_credits)]
        if candidates:
            col_nom = max(
                candidates,
                key=lambda c: sum(len(_texte(v)) for v in df[c]) / max(len(df), 1),
            )

    if col_nom is None or (col_heures is None and col_credits is None):
        return None
    return col_nom, col_heures, col_credits


def _couper_nom(nom):
    """Limite le nom à la taille acceptée par la base, sans couper un mot."""
    if len(nom) <= LONGUEUR_MAX_NOM:
        return nom
    coupe = nom[: LONGUEUR_MAX_NOM - 1].rsplit(" ", 1)[0].rstrip(" ,;:-(")
    return coupe + "…"


def extraire_matieres_tableau(df, niveau_force=None, credits_vers_heures=12):
    """
    Lit un DataFrame issu d'un tableau PDF.

    Retourne (matieres, avertissements). `matieres` est une liste de
    {"niveau", "nom_matiere", "total_hours"} ; vide si le PDF n'est pas un
    tableau exploitable (on passe alors par l'IA).
    """
    if df is None or df.empty or list(df.columns) == ["texte"]:
        return [], []

    colonnes = _trouver_colonnes(df)
    if colonnes is None:
        return [], []
    col_nom, col_heures, col_credits = colonnes

    entetes_normalises = {normaliser(c) for c in df.columns}
    cle_courante = cle_niveau(niveau_force) if niveau_force else None

    matieres = []
    avertissements = []
    deja_vus = set()
    totaux_calcules = {}
    totaux_declares = {}

    for _, ligne in df.iterrows():
        cellules = {col: _texte(ligne[col]) for col in df.columns}
        ligne_texte = normaliser(" ".join(cellules.values()))
        if not ligne_texte:
            continue

        # En-tête répété à chaque page (« NIVEAU | DOMAINE | INTITULÉ… »)
        valeurs_normalisees = {normaliser(v) for v in cellules.values() if v}
        if valeurs_normalisees and valeurs_normalisees <= entetes_normalises:
            continue

        # Sous-totaux / totaux : ni matière, ni niveau
        if _RE_TOTAL.search(ligne_texte):
            if col_heures is not None:
                declare = _nombre(cellules.get(col_heures))
                cle_total = cle_niveau(" ".join(cellules.values()))
                if declare is not None and cle_total and "sous total" in ligne_texte:
                    totaux_declares[cle_total] = declare
            continue

        nom = cellules.get(col_nom, "")
        heures = _nombre(cellules.get(col_heures)) if col_heures is not None else None
        if (heures is None or heures <= 0) and col_credits is not None:
            credits = _nombre(cellules.get(col_credits))
            if credits is not None and credits > 0:
                heures = credits * credits_vers_heures

        est_matiere = len(nom) >= 3 and heures is not None and heures > 0

        # Niveau : lu dans les cellules qui ne sont ni l'intitulé ni les heures
        # (un intitulé comme « Première approche… » ne doit pas changer de niveau).
        cellules_niveau = [
            v for c, v in cellules.items()
            if v and len(v) <= 90
            and (not est_matiere or c not in (col_nom, col_heures, col_credits))
        ]
        for valeur in cellules_niveau:
            cle = cle_niveau(valeur)
            if cle:
                cle_courante = cle
                break

        if not est_matiere:
            continue

        heures_entieres = int(round(heures))
        nom = _couper_nom(nom)
        libelle = libelle_pour_cle(cle_courante) if cle_courante else ""

        cle_dedup = (cle_courante or "", nom.lower(), heures_entieres)
        if cle_dedup in deja_vus:
            continue
        deja_vus.add(cle_dedup)

        matieres.append(
            {"niveau": libelle, "nom_matiere": nom, "total_hours": heures_entieres}
        )
        totaux_calcules[cle_courante] = totaux_calcules.get(cle_courante, 0) + heures_entieres

    # Vérification : la somme lue doit être égale au sous-total écrit dans le PDF
    for cle, declare in totaux_declares.items():
        calcule = totaux_calcules.get(cle)
        if calcule is not None and calcule != int(round(declare)):
            avertissements.append(
                f"{libelle_pour_cle(cle)} : {calcule} h lues mais le sous-total "
                f"du PDF indique {int(round(declare))} h"
            )

    return matieres, avertissements