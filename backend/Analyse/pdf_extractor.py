import pandas as pd
import pdfplumber


def _nettoyer_cellule(cellule):
    if cellule is None:
        return ""
    return " ".join(str(cellule).split())


def _construire_dataframe(rows):
    """Construit un DataFrame en normalisant les lignes de largeur différente."""
    largeur = max(len(row) for row in rows)
    rows = [row + [""] * (largeur - len(row)) for row in rows]

    entete = []
    for index, valeur in enumerate(rows[0]):
        nom = _nettoyer_cellule(valeur) or f"colonne_{index + 1}"
        nom_initial = nom
        suffixe = 2
        while nom in entete:
            nom = f"{nom_initial}_{suffixe}"
            suffixe += 1
        entete.append(nom)

    df = pd.DataFrame(rows[1:], columns=entete)
    df = df.replace("", pd.NA).dropna(how="all")
    return df.reset_index(drop=True)


def extract_text(path):
    """Extrait le texte brut du PDF (sert à détecter le niveau du programme)."""
    textes = []

    with pdfplumber.open(path) as pdf:
        for page in pdf.pages:
            try:
                texte = page.extract_text() or ""
            except Exception:
                texte = ""
            if texte.strip():
                textes.append(texte)

    return "\n".join(textes)


def extract_pdf(path):
    """Retourne un DataFrame.

    - Si le PDF contient des tableaux, on les utilise.
    - Sinon (PDF rédigé en texte), on retourne une ligne par ligne de texte.
    L'ancienne version plantait (`rows[0]`) quand aucun tableau n'était détecté.
    """
    rows = []
    lignes_texte = []

    with pdfplumber.open(path) as pdf:
        for page in pdf.pages:
            try:
                tables = page.extract_tables() or []
            except Exception:
                tables = []

            for table in tables:
                for row in table or []:
                    cellules = [_nettoyer_cellule(c) for c in row]
                    if any(cellules):
                        rows.append(cellules)

            try:
                texte = page.extract_text() or ""
            except Exception:
                texte = ""
            lignes_texte.extend(texte.splitlines())

    if len(rows) > 1:
        df = _construire_dataframe(rows)
        if not df.empty:
            return df

    lignes = [" ".join(ligne.split()) for ligne in lignes_texte if ligne.strip()]

    if not lignes:
        raise ValueError("Aucun texte exploitable n'a été trouvé dans le PDF.")

    return pd.DataFrame({"texte": lignes})
