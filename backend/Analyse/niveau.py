import re
import unicodedata

# Libellés affichés pour chaque niveau canonique.
LIBELLES = {
    "licence1": "Licence 1",
    "licence2": "Licence 2",
    "licence3": "Licence 3",
    "licence4": "Licence 4",
    "licence5": "Licence 5",
    "master1": "Master 1",
    "master2": "Master 2",
    "doctorat": "Doctorat",
    "6eme": "6ème",
    "5eme": "5ème",
    "4eme": "4ème",
    "3eme": "3ème",
    "2nde": "Seconde",
    "1ere": "Première",
    "terminale": "Terminale",
}

NIVEAUX_SECONDAIRES = [
    ("sixieme", "6eme"),
    ("6eme", "6eme"),
    ("cinquieme", "5eme"),
    ("5eme", "5eme"),
    ("quatrieme", "4eme"),
    ("4eme", "4eme"),
    ("troisieme", "3eme"),
    ("3eme", "3eme"),
    ("seconde", "2nde"),
    ("2nde", "2nde"),
    ("premiere", "1ere"),
    ("1ere", "1ere"),
    ("terminale", "terminale"),
]


def sans_accents(texte):
    decompose = unicodedata.normalize("NFD", str(texte or ""))
    return "".join(c for c in decompose if unicodedata.category(c) != "Mn")


def normaliser(texte):
    texte = sans_accents(texte).lower()
    texte = texte.replace("'", " ").replace("’", " ")
    texte = re.sub(r"[^a-z0-9]+", " ", texte)
    return " ".join(texte.split())


def libelle_pour_cle(cle):
    if not cle:
        return None
    return LIBELLES.get(cle, str(cle).upper())


def cle_niveau(texte):
    """Retourne une clé canonique de niveau (ex: licence1, master2, terminale)."""
    if texte is None:
        return None

    brut = str(texte).strip()
    if not brut:
        return None

    normalise = normaliser(brut)

    if re.search(r"\bdoctorat\b", normalise):
        return "doctorat"

    correspondance = re.search(r"\b(licence|master)\s*([1-5])\b", normalise)
    if correspondance:
        return f"{correspondance.group(1)}{correspondance.group(2)}"

    # Formes courtes L1 / M2 (majuscules pour limiter les faux positifs).
    courte = re.search(r"(?<![A-Za-z])([LM])\s?([1-3])(?![0-9])", brut)
    if courte:
        prefixe = "licence" if courte.group(1) == "L" else "master"
        return f"{prefixe}{courte.group(2)}"

    for mot, cle in NIVEAUX_SECONDAIRES:
        if re.search(rf"\b{re.escape(mot)}\b", normalise):
            return cle

    return None


def detecter_niveaux(texte):
    """Détecte les niveaux présents dans le PDF, dans l'ordre d'apparition.

    On privilégie les lignes courtes (titres, en-têtes) pour éviter qu'un niveau
    mentionné dans une description soit pris pour le niveau du programme.
    """
    resultat = []
    vus = set()

    def ajouter(cle):
        if cle and cle not in vus:
            vus.add(cle)
            resultat.append({"cle": cle, "libelle": libelle_pour_cle(cle)})

    for ligne in str(texte or "").splitlines():
        ligne = " ".join(ligne.split())
        if not ligne or len(ligne) > 90:
            continue
        ajouter(cle_niveau(ligne))

    if not resultat:
        # Secours : recherche globale dans le document.
        normalise = normaliser(texte)
        for correspondance in re.finditer(
            r"\b(licence|master|doctorat)\s*([1-5])\b", normalise
        ):
            if correspondance.group(1) == "doctorat":
                ajouter("doctorat")
            else:
                ajouter(f"{correspondance.group(1)}{correspondance.group(2)}")

    return resultat
