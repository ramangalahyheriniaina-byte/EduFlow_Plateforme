"""
Application FastAPI principale pour EduFlow
"""
from fastapi import FastAPI
from sqlalchemy import text
from fastapi.middleware.cors import CORSMiddleware

from app.config import get_settings
from app.database import engine, Base
from app.routers import (
    annee_scolaire,
    classe,
    prof,
    matiere,
    cours,
    seance,
    note_cours,
    etudiant,
    messenger,
    setup  # ✅ Ajout du router setup ici
)

settings = get_settings()

# Création des tables (en production, utiliser Alembic)
Base.metadata.create_all(bind=engine)


def migrer_table_prof():
    """
    Migration légère et idempotente : ajoute à la table prof les colonnes
    prénom, téléphone et email si la base existe déjà (create_all ne modifie
    jamais une table existante). Sans effet si les colonnes sont présentes.
    """
    with engine.begin() as conn:
        conn.execute(text("ALTER TABLE prof ADD COLUMN IF NOT EXISTS prenom_prof VARCHAR(100)"))
        conn.execute(text("ALTER TABLE prof ADD COLUMN IF NOT EXISTS telephone VARCHAR(30)"))
        conn.execute(text("ALTER TABLE prof ADD COLUMN IF NOT EXISTS email VARCHAR(255)"))
        # Un email = un seul professeur (insensible à la casse)
        conn.execute(text(
            "CREATE UNIQUE INDEX IF NOT EXISTS ux_prof_email "
            "ON prof (lower(email)) WHERE email IS NOT NULL"
        ))


def migrer_progression():
    """
    Migration légère et idempotente pour la progression des cours :
      - cours.cumul passe en DOUBLE PRECISION (heures décimales, ex: 1.5) ;
      - le type enum statut_seance reçoit la valeur TERMINE.
    """
    with engine.begin() as conn:
        type_cumul = conn.execute(text(
            "SELECT data_type FROM information_schema.columns "
            "WHERE table_name = 'cours' AND column_name = 'cumul'"
        )).scalar()
        if type_cumul and type_cumul != "double precision":
            conn.execute(text(
                "ALTER TABLE cours ALTER COLUMN cumul TYPE DOUBLE PRECISION "
                "USING cumul::double precision"
            ))

    # ALTER TYPE ... ADD VALUE doit s'exécuter hors transaction
    with engine.connect().execution_options(isolation_level="AUTOCOMMIT") as conn:
        conn.execute(text("ALTER TYPE statut_seance ADD VALUE IF NOT EXISTS 'TERMINE'"))


def migrer_seances():
    """
    Migration légère et idempotente pour les séances :
      - colonne serie_id (répétition hebdomadaire) ;
      - nettoyage des données orphelines : séances sans cours et cours sans
        matière (laissés par d'anciennes suppressions). Elles faisaient planter
        la liste des séances (erreur 500) donc l'emploi du temps restait vide.
    """
    with engine.begin() as conn:
        conn.execute(text("ALTER TABLE seance ADD COLUMN IF NOT EXISTS serie_id VARCHAR(36)"))
        conn.execute(text("CREATE INDEX IF NOT EXISTS ix_seance_serie_id ON seance (serie_id)"))

        orphelines = conn.execute(text("DELETE FROM seance WHERE id_cours IS NULL")).rowcount
        orphelines += conn.execute(text(
            "DELETE FROM seance WHERE id_cours IN "
            "(SELECT id_cours FROM cours WHERE id_matiere IS NULL)"
        )).rowcount
        cours_orphelins = conn.execute(text("DELETE FROM cours WHERE id_matiere IS NULL")).rowcount

        if orphelines or cours_orphelins:
            print(
                f"🧹 Nettoyage : {orphelines} séance(s) et "
                f"{cours_orphelins} cours orphelin(s) supprimés"
            )


migrer_table_prof()
migrer_progression()
migrer_seances()

# Initialisation de l'application FastAPI
app = FastAPI(
    title=settings.PROJECT_NAME,
    version=settings.VERSION,
    description="API de gestion scolaire pour EduFlow"
)

# Configuration CORS
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.BACKEND_CORS_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Inclusion des routers
app.include_router(annee_scolaire.router, prefix=settings.API_V1_PREFIX)
app.include_router(classe.router, prefix=settings.API_V1_PREFIX)
app.include_router(prof.router, prefix=settings.API_V1_PREFIX)
app.include_router(matiere.router, prefix=settings.API_V1_PREFIX)
app.include_router(cours.router, prefix=settings.API_V1_PREFIX)
app.include_router(seance.router, prefix=settings.API_V1_PREFIX)
app.include_router(note_cours.router, prefix=settings.API_V1_PREFIX)
app.include_router(etudiant.router, prefix=settings.API_V1_PREFIX)
app.include_router(messenger.router, prefix=settings.API_V1_PREFIX)
app.include_router(setup.router, prefix=settings.API_V1_PREFIX)  # ✅ Inclusion du router setup

@app.get("/")
def root():
    """Point d'entrée racine de l'API"""
    return {
        "message": "Bienvenue sur l'API EduFlow",
        "version": settings.VERSION,
        "docs": "/docs"
    }


@app.get("/health")
def health_check():
    """Endpoint de vérification de santé"""
    return {"status": "healthy"}


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "app.main:app",
        host="0.0.0.0",
        port=8000,
        reload=True
    )