"""
Routes des étudiants

  - l'administrateur gère la liste (import PDF, ajout manuel, modification,
    départ, suppression) ;
  - un étudiant lit seulement sa propre fiche (GET /etudiants/moi), ce qui
    permet d'afficher automatiquement l'emploi du temps de sa classe.
"""
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy.orm import Session

from app.crud import etudiant as crud
from app.dependencies import get_db
from app.schemas.etudiant import (
    EtudiantCreate,
    EtudiantResponse,
    EtudiantUpdate,
    HistoriqueResponse,
    ImportEtudiantsRequest,
    ImportEtudiantsResultat,
)
from app.security import utilisateur_courant

router = APIRouter(prefix="/etudiants", tags=["Étudiants"])


def _exiger_admin(utilisateur: dict) -> None:
    if utilisateur["role"] != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Réservé à l'administrateur",
        )


def _introuvable(id_etudiant: int):
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail=f"Étudiant {id_etudiant} non trouvé",
    )


@router.get("/moi", response_model=EtudiantResponse)
def ma_fiche(
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """Fiche de l'étudiant connecté (retrouvée par son email)"""
    etudiant = crud.get_by_email(db, utilisateur["email"])
    if not etudiant:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Aucune fiche étudiant ne correspond à votre email",
        )
    return etudiant


@router.get("/", response_model=List[EtudiantResponse])
def list_etudiants(
    q: Optional[str] = Query(None, description="Recherche : nom, email ou filière"),
    id_classe: Optional[int] = None,
    statut: Optional[str] = Query(None, pattern="^(actif|quitte)$"),
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """(Administrateur) Liste des étudiants, par ordre alphabétique"""
    _exiger_admin(utilisateur)
    return crud.get_etudiants(db, q=q, id_classe=id_classe, statut=statut)


@router.post("/", response_model=EtudiantResponse, status_code=status.HTTP_201_CREATED)
def create_etudiant(
    data: EtudiantCreate,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """(Administrateur) Ajout manuel d'un étudiant (ex: inscription tardive)"""
    _exiger_admin(utilisateur)
    try:
        return crud.creer(db, data)
    except crud.EmailDejaUtilise as erreur:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(erreur))
    except crud.ClasseIntrouvable as erreur:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(erreur))


@router.post("/import", response_model=ImportEtudiantsResultat)
def import_etudiants(
    data: ImportEtudiantsRequest,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """
    (Administrateur) Importe la liste lue dans un PDF : les étudiants déjà connus
    (même email) sont mis à jour, les autres sont ajoutés. Personne n'est supprimé.
    """
    _exiger_admin(utilisateur)
    return crud.importer(db, data.etudiants)


@router.get("/{id_etudiant}/historique", response_model=List[HistoriqueResponse])
def historique_etudiant(
    id_etudiant: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """(Administrateur) Historique des changements d'un étudiant"""
    _exiger_admin(utilisateur)
    if not crud.get_etudiant(db, id_etudiant):
        raise _introuvable(id_etudiant)
    return crud.get_historique(db, id_etudiant)


@router.put("/{id_etudiant}", response_model=EtudiantResponse)
def update_etudiant(
    id_etudiant: int,
    data: EtudiantUpdate,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """(Administrateur) Modifie un étudiant : filière, classe, départ, réintégration…"""
    _exiger_admin(utilisateur)
    etudiant = crud.get_etudiant(db, id_etudiant)
    if not etudiant:
        raise _introuvable(id_etudiant)

    try:
        return crud.modifier(db, etudiant, data)
    except crud.EmailDejaUtilise as erreur:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(erreur))
    except crud.ClasseIntrouvable as erreur:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(erreur))


@router.delete("/{id_etudiant}", status_code=status.HTTP_204_NO_CONTENT)
def delete_etudiant(
    id_etudiant: int,
    db: Session = Depends(get_db),
    utilisateur: dict = Depends(utilisateur_courant),
):
    """(Administrateur) Supprime définitivement une fiche étudiant (ex: erreur de saisie)"""
    _exiger_admin(utilisateur)
    etudiant = crud.get_etudiant(db, id_etudiant)
    if not etudiant:
        raise _introuvable(id_etudiant)
    crud.supprimer(db, etudiant)
    return Response(status_code=status.HTTP_204_NO_CONTENT)