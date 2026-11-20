"""
Lecture de la LISTE DES ÉTUDIANTS d'un PDF : nom complet, filière, niveau/classe, email.

1) Tableau : lecture directe (colonnes reconnues par leur en-tête et par leur
   contenu : la colonne qui contient des adresses email est l'email).
2) Texte libre : une ligne qui contient un email et dont les champs sont séparés
   (tabulation, « ; », « | », ou 2 espaces quand l'extraction les conserve) est lue
   directement. Les PDF perdent souvent ces séparateurs.
3) Toutes les autres lignes sont confiées à l'IA (voir main.py).
"""
import re

import pandas as pd

from niveau import normaliser

EMAIL_RE = re.compile(r"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}")

MOTS_NOM = ["nom", "noms", "prenom", "prenoms", "etudiant", "etudiants", "candidat", "identite"]
MOTS_FILIERE = ["filiere", "parcours", "mention", "specialite", "formation", "domaine"]
MOTS_NIVEAU = ["niveau", "classe", "annee", "promotion", "groupe"]
MOTS_IGNORES = ["n", "no", "num", "numero", "matricule", "rang", "ordre", "id"]

_RE_NIVEAU = re.compile(
    r"^(?:(?:licence|master|l|m)\s*-?\s*[0-9]|[0-9]\s*(?:ere|er|eme|e|ieme)?\s*annee)\b",
    re.IGNORECASE,
)
_RE_TOTAL = re.compile(r"\b(total|effectif|liste des|page \d+)\b")
_RE_NUMERO = re.compile(r"^\s*\d+\s*[.\-)]*\s*")


def _texte(valeur):
    if valeur is None or (not isinstance(valeur, str) and pd.isna(valeur)):
        return ""
    return " ".join(str(valeur).split())


def _nettoyer_nom(nom):
    """Retire un numéro de ligne éventuel (« 12. Jean Rakoto » -> « Jean Rakoto »)."""
    return _RE_NUMERO.sub("", _texte(nom)).strip(" -–|;,")


def _email(valeur):
    """Premier email trouvé dans le texte, en minuscules ('' sinon)."""
    correspondance = EMAIL_RE.search(_texte(valeur))
    return correspondance.group(0).lower() if correspondance else ""


def _contient_mot(entete, mots):
    return any(mot in set(entete.split()) for mot in mots)


def _ligne_valide(nom):
    """Un nom d'étudiant : au moins 2 lettres, pas un titre ni un total."""
    if len(nom) < 2 or not re.search(r"[A-Za-zÀ-ÿ]{2}", nom):
        return False
    return not _RE_TOTAL.search(normaliser(nom))


def _fiche(nom, filiere, niveau, email):
    return {
        "nom_complet": _nettoyer_nom(nom),
        "filiere": _texte(filiere),
        "niveau": _texte(niveau),
        "email": _email(email),
    }


# ---------------------------------------------------------------- tableau
def extraire_etudiants_tableau(df):
    """Retourne la liste des fiches lues dans un tableau (vide si ce n'en est pas un)."""
    if df is None or df.empty or list(df.columns) == ["texte"]:
        return []

    entetes = {col: normaliser(col) for col in df.columns}

    # Colonne email : celle dont le contenu ressemble à des emails
    col_email = None
    meilleur = 0.0
    for col in df.columns:
        valeurs = [_texte(v) for v in df[col] if _texte(v)]
        if not valeurs:
            continue
        part = sum(bool(EMAIL_RE.search(v)) for v in valeurs) / len(valeurs)
        if part > meilleur:
            meilleur, col_email = part, col
    if meilleur < 0.4:
        # Pas de contenu email : on se fie à l'en-tête
        col_email = next((c for c, e in entetes.items() if _contient_mot(e, ["email", "mail", "courriel"])), None)
    if col_email is None:
        return []

    col_filiere = next(
        (c for c, e in entetes.items() if c != col_email and _contient_mot(e, MOTS_FILIERE)), None
    )
    col_niveau = next(
        (c for c, e in entetes.items() if c not in (col_email, col_filiere) and _contient_mot(e, MOTS_NIVEAU)),
        None,
    )

    colonnes_nom = [
        c for c, e in entetes.items()
        if c not in (col_email, col_filiere, col_niveau) and _contient_mot(e, MOTS_NOM)
    ]
    if not colonnes_nom:
        # Secours : la colonne de texte la plus longue parmi les autres
        autres = [
            c for c, e in entetes.items()
            if c not in (col_email, col_filiere, col_niveau) and not _contient_mot(e, MOTS_IGNORES)
        ]
        if not autres:
            return []
        colonnes_nom = [max(autres, key=lambda c: sum(len(_texte(v)) for v in df[c]))]

    entetes_valeurs = set(entetes.values())
    fiches = []

    for _, ligne in df.iterrows():
        cellules = {col: _texte(ligne[col]) for col in df.columns}
        valeurs_normalisees = {normaliser(v) for v in cellules.values() if v}
        if not valeurs_normalisees or valeurs_normalisees <= entetes_valeurs:
            continue  # ligne vide ou en-tête répété sur chaque page

        nom = " ".join(cellules[c] for c in colonnes_nom if cellules[c])
        if not _ligne_valide(_nettoyer_nom(nom)):
            continue

        fiches.append(
            _fiche(
                nom,
                cellules.get(col_filiere, "") if col_filiere else "",
                cellules.get(col_niveau, "") if col_niveau else "",
                cellules.get(col_email, ""),
            )
        )

    return fiches


# ---------------------------------------------------------------- texte libre
def _champs_ligne(ligne):
    """Sépare une ligne en champs : tabulation, ';', '|' ou 2 espaces ou plus."""
    return [c.strip() for c in re.split(r"\t|;|\||\s{2,}", ligne) if c.strip()]


def extraire_etudiants_texte(lignes):
    """
    Lit directement les lignes « champs séparés + email ».
    Retourne (fiches, lignes_non_lues) : ces dernières seront confiées à l'IA.
    """
    fiches = []
    non_lues = []

    for brut in lignes:
        ligne = " ".join(str(brut).split()) if "  " not in str(brut) else str(brut).strip()
        if not ligne:
            continue
        if _RE_TOTAL.search(normaliser(ligne)):
            continue

        if not EMAIL_RE.search(ligne):
            non_lues.append(ligne)
            continue

        champs = _champs_ligne(str(brut))
        email = ""
        autres = []
        for champ in champs:
            if not email and EMAIL_RE.search(champ):
                email = _email(champ)
                reste = EMAIL_RE.sub("", champ).strip(" ,;:|-")
                if reste:
                    autres.append(reste)
            else:
                autres.append(champ)

        nom, filiere, niveau = "", "", ""
        for champ in autres:
            if _RE_NIVEAU.match(champ) and not niveau:
                niveau = champ
            elif not nom:
                nom = _nettoyer_nom(champ)
            elif not filiere:
                filiere = champ

        if nom and _ligne_valide(nom) and len(champs) >= 2:
            fiches.append(_fiche(nom, filiere, niveau, email))
        else:
            non_lues.append(ligne)

    return fiches, non_lues


# ---------------------------------------------------------------- IA
def prompt_etudiants(lignes):
    """Prompt d'extraction fidèle pour les lignes qu'on ne sait pas lire directement."""
    texte = "\n".join(str(ligne)[:300] for ligne in lignes)
    return f"""
Tu es un assistant d'extraction de listes d'étudiants.

Extrais UNIQUEMENT les étudiants qui figurent dans les lignes ci-dessous.

Règles :
- "nom_complet" : le nom complet tel qu'il est écrit (sans le numéro de ligne).
- "filiere" : la filière / parcours / mention si elle est écrite, sinon "".
- "niveau" : le niveau ou la classe (ex: "L1", "Licence 2") si écrit, sinon "".
- "email" : l'adresse email telle qu'elle est écrite, sinon "".
- N'invente jamais un nom, un email, une filière ou un niveau.
- Ignore les en-têtes, totaux, dates et signatures.
- Si ces lignes ne contiennent aucun étudiant, renvoie {{"etudiants": []}}.
- Réponds STRICTEMENT en JSON valide, sans texte autour.

Format attendu :

{{
  "etudiants": [
    {{"nom_complet": "", "filiere": "", "niveau": "", "email": ""}}
  ]
}}

Lignes du document :
{texte}
"""


def normaliser_fiches(fiches):
    """Nettoie et dédoublonne (par email, sinon par nom) la liste des fiches."""
    resultat = []
    vus = set()

    for f in fiches:
        if not isinstance(f, dict):
            continue
        fiche = _fiche(
            f.get("nom_complet"), f.get("filiere"), f.get("niveau"), f.get("email")
        )
        if not _ligne_valide(fiche["nom_complet"]):
            continue

        cle = fiche["email"] or "nom:" + normaliser(fiche["nom_complet"])
        if cle in vus:
            continue
        vus.add(cle)
        resultat.append(fiche)

    return resultat