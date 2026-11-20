"""
Rapprochement entre un niveau écrit dans un PDF (« Licence 2 », « L2 »,
« DEUXIÈME ANNÉE (LICENCE 2) »…) et les classes de l'application (« L2 »…).
"""
import re
import unicodedata
from typing import Iterable, Optional


def _sans_accents(texte: str) -> str:
    texte = unicodedata.normalize("NFD", (texte or "").lower())
    return "".join(c for c in texte if unicodedata.category(c) != "Mn")


def cle_nom(nom: Optional[str]) -> str:
    """Nom normalisé : minuscules, sans accents, mots triés (« Jean Rakoto » = « rakoto jean »)."""
    texte = re.sub(r"[^a-z0-9 ]", " ", _sans_accents(nom or ""))
    return " ".join(sorted(m for m in texte.split(" ") if m))


def cle_classe(texte: Optional[str]) -> Optional[str]:
    """
    Clé d'un niveau : « Licence 2 », « L2 », « l 2 », « DEUXIÈME ANNÉE (LICENCE 2) » -> « l2 » ;
    « Master 1 » / « M1 » -> « m1 ». Retourne le texte normalisé si aucun motif ne correspond.
    """
    brut = _sans_accents(texte or "").strip()
    if not brut:
        return None

    m = re.search(r"\b(licence|master|l|m)\s*-?\s*([0-9])\b", brut)
    if m:
        return ("m" if m.group(1) in ("master", "m") else "l") + m.group(2)

    return re.sub(r"[^a-z0-9]", "", brut) or None


def trouver_id_classe(classes: Iterable, niveau: Optional[str]) -> Optional[int]:
    """Id de la classe qui correspond au niveau du PDF, ou None."""
    cle = cle_classe(niveau)
    if not cle:
        return None
    for classe in classes:
        if cle_classe(classe.nom_classe) == cle:
            return classe.id_classe
    return None