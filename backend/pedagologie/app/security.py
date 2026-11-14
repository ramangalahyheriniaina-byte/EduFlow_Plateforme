"""
Identification de l'utilisateur à partir du jeton JWT émis par le service
d'authentification (Node). Les deux services partagent la variable JWT_SECRET.
"""
import os
import re
import unicodedata
from typing import Optional

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

_bearer = HTTPBearer(auto_error=False)


def utilisateur_courant(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(_bearer),
) -> dict:
    """Retourne {"id", "email", "name", "role"} ou lève une erreur 401/503."""
    secret = os.environ.get("JWT_SECRET")
    if not secret:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="JWT_SECRET n'est pas configuré sur le service pédagogie",
        )

    if credentials is None or not credentials.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentification requise",
        )

    try:
        payload = jwt.decode(credentials.credentials, secret, algorithms=["HS256"])
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Session expirée : reconnectez-vous",
        )
    except jwt.InvalidTokenError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Jeton invalide",
        )

    return {
        "id": payload.get("id"),
        "email": (payload.get("email") or "").strip().lower(),
        "name": payload.get("name") or "",
        "role": payload.get("role"),
    }


def cle_nom(nom: Optional[str]) -> str:
    """Nom normalisé : minuscules, sans accents, mots triés (« Jean Rakoto » = « rakoto jean »)."""
    texte = unicodedata.normalize("NFD", (nom or "").lower())
    texte = "".join(c for c in texte if unicodedata.category(c) != "Mn")
    mots = sorted(m for m in re.sub(r"[^a-z0-9 ]", " ", texte).split(" ") if m)
    return " ".join(mots)


def utilisateur_est_prof_du_cours(utilisateur: dict, cours) -> bool:
    """
    Le compte connecté est-il le professeur de ce cours ?
      - fiche avec email : l'email doit être celui du compte (fiable) ;
      - ancienne fiche sans email : rapprochement par le nom (secours).
    """
    prof = cours.prof
    if prof is None:
        return False

    email_prof = (prof.email or "").strip().lower()
    if email_prof:
        return bool(utilisateur["email"]) and email_prof == utilisateur["email"]

    nom_complet = f"{prof.prenom_prof or ''} {prof.nom_prof or ''}"
    return cle_nom(nom_complet) == cle_nom(utilisateur["name"])