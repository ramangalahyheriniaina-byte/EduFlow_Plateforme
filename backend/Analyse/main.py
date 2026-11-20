import json
import os
import re
import time

from flask import Flask, jsonify, request
from flask_cors import CORS
from werkzeug.utils import secure_filename

from gemini_client import call_gemini
from niveau import cle_niveau, detecter_niveaux, libelle_pour_cle, normaliser
from pdf_extractor import extract_pdf, extract_text
from prompt_builder import create_block_prompt
from etudiants_pdf import (
    extraire_etudiants_tableau,
    extraire_etudiants_texte,
    normaliser_fiches,
    prompt_etudiants,
)
from structure_tableau import LONGUEUR_MAX_NOM, extraire_matieres_tableau

app = Flask(__name__)
CORS(app)

# ---------------------------------------------------------------- Configuration
UPLOAD_FOLDER = "uploads"
ALLOWED_EXTENSIONS = {"pdf"}

# Nombre maximum de lignes envoyées à l'IA par appel (programmes non tabulaires).
# Un bloc ne mélange jamais deux niveaux. Peu d'appels = moins de risque de
# dépasser le quota Gemini (offre gratuite : environ 5 requêtes par minute).
BLOCK_SIZE = int(os.getenv("BLOCK_SIZE", "40"))
# Listes d'étudiants lues par l'IA : lignes courtes, donc des blocs plus grands
# (moins d'appels = moins de risque de dépasser le quota Gemini)
BLOCK_SIZE_ETUDIANTS = int(os.getenv("BLOCK_SIZE_ETUDIANTS", "80"))
# Si le PDF indique des crédits au lieu des heures : heures = crédits × ce facteur
CREDITS_VERS_HEURES = float(os.getenv("CREDITS_VERS_HEURES", "12"))
# Nombre d'essais par appel à l'IA (erreurs réseau, surcharge, quota passager)
GEMINI_TENTATIVES = int(os.getenv("GEMINI_TENTATIVES", "5"))
# Limite de requêtes par minute de votre offre Gemini (5 = offre gratuite).
# Les appels sont espacés pour ne jamais la dépasser. 0 = pas d'espacement.
GEMINI_REQUETES_PAR_MINUTE = float(os.getenv("GEMINI_REQUETES_PAR_MINUTE", "5"))
# Durée maximale d'une analyse (secondes) : l'application attend 180 s.
DUREE_MAX_ANALYSE = float(os.getenv("DUREE_MAX_ANALYSE", "150"))

os.makedirs(UPLOAD_FOLDER, exist_ok=True)
app.config["UPLOAD_FOLDER"] = UPLOAD_FOLDER

_RE_TOTAL = re.compile(r"\b(sous total|total)\b")


class AnalyseIncomplete(Exception):
    """L'IA n'a pas pu analyser tout le document : on refuse un résultat partiel."""


_derniere_requete_gemini = 0.0


# ---------------------------------------------------------------- Utilitaires
def allowed_file(filename):
    return "." in filename and filename.rsplit(".", 1)[1].lower() in ALLOWED_EXTENSIONS


def _supprimer_fichier(filepath):
    """Supprime un PDF temporaire, sans faire échouer la requête."""
    try:
        if filepath and os.path.exists(filepath):
            os.remove(filepath)
    except OSError as erreur:
        print(f"⚠️ Impossible de supprimer {filepath}: {erreur}")


def _nettoyer_nom_matiere(nom):
    nom = " ".join(str(nom or "").split())
    if ":" in nom:
        prefixe, reste = nom.split(":", 1)
        # On ne retire le préfixe que s'il ressemble à un code d'UE
        # (ex: "UE 1 : ...", "Module : ..."), pas à un intitulé de matière.
        if re.match(r"^(ue|u\.e\.|module|mati[eè]re)\b", prefixe.strip(), re.IGNORECASE):
            nom = reste.strip() or nom
    if len(nom) > LONGUEUR_MAX_NOM:
        nom = nom[: LONGUEUR_MAX_NOM - 1].rsplit(" ", 1)[0].rstrip(" ,;:-(") + "…"
    return nom


def _detecter_niveaux_document(filepath):
    try:
        texte = extract_text(filepath)
    except Exception as erreur:
        print(f"⚠️ Impossible d'extraire le texte pour détecter le niveau : {erreur}")
        return []

    niveaux = detecter_niveaux(texte)

    if niveaux:
        details = ", ".join(f"{n['libelle']} ({n['cle']})" for n in niveaux)
        print(f"🎓 Niveau(x) détecté(s) dans le PDF : {details}")
    else:
        print("⚠️ Aucun niveau détecté dans le PDF.")

    return niveaux


# ---------------------------------------------------------------- Chemin IA
def _lignes_du_document(df):
    """Transforme le DataFrame extrait du PDF en lignes de texte."""
    if list(df.columns) == ["texte"]:
        return [str(valeur) for valeur in df["texte"]]

    lignes = []
    for _, ligne in df.iterrows():
        morceaux = []
        for colonne in df.columns:
            valeur = " ".join(str(ligne[colonne]).split())
            if valeur and valeur.lower() not in ("nan", "<na>", "none"):
                morceaux.append(f"{colonne}: {valeur[:120]}")
        if morceaux:
            lignes.append(" | ".join(morceaux))
    return lignes


def _construire_blocs(lignes, niveau_force=None):
    """
    Découpe le document en blocs de BLOCK_SIZE lignes, SANS jamais mélanger
    deux niveaux : le niveau détecté dans un titre est reporté sur toutes les
    lignes qui suivent (c'est ce qui manquait : les blocs du milieu perdaient
    leur niveau et leurs matières étaient écartées).
    """
    cle_courante = cle_niveau(niveau_force) if niveau_force else None
    blocs = []
    courant = None

    for ligne in lignes:
        brut = " ".join(str(ligne).split())
        if not brut:
            continue

        # Les sous-totaux et totaux ne sont ni des matières ni des niveaux
        if _RE_TOTAL.search(normaliser(brut)):
            continue

        if not niveau_force and len(brut) <= 90:
            cle = cle_niveau(brut)
            if cle:
                cle_courante = cle

        if (
            courant is None
            or courant["cle"] != cle_courante
            or len(courant["lignes"]) >= BLOCK_SIZE
        ):
            courant = {"cle": cle_courante, "lignes": []}
            blocs.append(courant)

        courant["lignes"].append(brut)

    return blocs


def _est_erreur_quota(erreur):
    texte = str(erreur)
    return "429" in texte or "RESOURCE_EXHAUSTED" in texte


def _delai_conseille(erreur):
    """Délai demandé par Gemini (« Please retry in 13.2s »), sinon None."""
    texte = str(erreur)
    correspondance = re.search(r"retry in ([\d.]+)\s*s", texte, re.IGNORECASE) or re.search(
        r"retryDelay'?\"?\s*:\s*'?\"?(\d+(?:\.\d+)?)s", texte
    )
    return float(correspondance.group(1)) if correspondance else None


def _attendre_creneau():
    """Espace les appels pour respecter la limite de requêtes par minute."""
    global _derniere_requete_gemini
    if GEMINI_REQUETES_PAR_MINUTE > 0:
        espacement = 60.0 / GEMINI_REQUETES_PAR_MINUTE + 1.0
        ecoule = time.monotonic() - _derniere_requete_gemini
        if _derniere_requete_gemini and ecoule < espacement:
            time.sleep(espacement - ecoule)
    _derniere_requete_gemini = time.monotonic()


def _appeler_gemini_avec_reprises(prompt, debut_analyse):
    """
    Appelle Gemini en réessayant :
      - quota dépassé (429) : on attend le délai indiqué par Gemini ;
      - autre erreur passagère (503, JSON coupé…) : courte attente.
    On abandonne si l'analyse dépasse DUREE_MAX_ANALYSE.
    """
    derniere_erreur = None
    for tentative in range(1, GEMINI_TENTATIVES + 1):
        _attendre_creneau()
        try:
            return call_gemini(prompt)
        except Exception as erreur:  # noqa: BLE001 - on réessaie quelle que soit l'erreur
            derniere_erreur = erreur
            print(f"   ⚠️ Essai {tentative}/{GEMINI_TENTATIVES} échoué : {str(erreur)[:160]}")

            if tentative == GEMINI_TENTATIVES:
                break

            if _est_erreur_quota(erreur):
                attente = min((_delai_conseille(erreur) or 15 * tentative) + 1, 90)
            else:
                attente = 2 * tentative

            if time.monotonic() - debut_analyse + attente > DUREE_MAX_ANALYSE:
                print("   ⏱️ Durée maximale d'analyse atteinte, abandon du bloc")
                break

            print(f"   ⏳ Nouvel essai dans {attente:.0f} s")
            time.sleep(attente)
    raise derniere_erreur


def _analyser_avec_ia(df, niveaux_pdf, niveau_force):
    lignes = _lignes_du_document(df)
    blocs = _construire_blocs(lignes, niveau_force)
    libelles_document = [n["libelle"] for n in niveaux_pdf]

    resultats = []
    echecs = []
    quota_depasse = False
    debut_analyse = time.monotonic()

    for numero, bloc in enumerate(blocs, start=1):
        # Un bloc sans aucun chiffre (titre, en-tête) ne contient ni heures ni
        # crédits : inutile de l'envoyer à l'IA.
        if not any(re.search(r"\d", ligne) for ligne in bloc["lignes"]):
            print(f"⏭️ Bloc {numero}/{len(blocs)} ignoré (aucun volume horaire)")
            continue

        libelle_bloc = libelle_pour_cle(bloc["cle"]) if bloc["cle"] else None
        print(
            f"📝 Bloc {numero}/{len(blocs)} "
            f"[{libelle_bloc or 'niveau non détecté'}] : {len(bloc['lignes'])} ligne(s)"
        )

        prompt = create_block_prompt(
            bloc["lignes"], niveau=libelle_bloc, niveaux=libelles_document
        )

        try:
            donnees = _appeler_gemini_avec_reprises(prompt, debut_analyse)
        except Exception as erreur:  # noqa: BLE001
            print(f"   ❌ Bloc {numero} abandonné : {str(erreur)[:160]}")
            echecs.append(numero)
            quota_depasse = quota_depasse or _est_erreur_quota(erreur)
            continue

        if isinstance(donnees, dict):
            nb = len(donnees.get("ues") or [])
            print(f"   ✅ {nb} matière(s)")
            resultats.append((libelle_bloc, donnees))
        else:
            print("   ⚠️ Réponse inattendue, bloc considéré vide")

    # Jamais de résultat partiel en silence : mieux vaut un message clair
    if echecs:
        if quota_depasse:
            raise AnalyseIncomplete(
                "Quota Gemini dépassé : l'offre gratuite limite le nombre de requêtes "
                "par minute (et par jour). Attendez environ une minute puis réessayez, "
                "ou changez de modèle (GEMINI_MODEL) / de clé. Aucune matière n'a été importée."
            )
        raise AnalyseIncomplete(
            f"L'analyse IA est incomplète : {len(echecs)} bloc(s) sur {len(blocs)} "
            "n'ont pas pu être analysés (service Gemini indisponible ou surchargé). "
            "Aucune matière n'a été importée, réessayez dans quelques instants."
        )

    return resultats


def _normaliser_resultats_ia(resultats):
    """Réponses de l'IA -> liste de {"niveau", "nom_matiere", "total_hours"}."""
    matieres = []
    deja_vus = set()

    for libelle_bloc, donnees in resultats:
        for ue in donnees.get("ues") or []:
            if not isinstance(ue, dict):
                continue

            nom = _nettoyer_nom_matiere(ue.get("ue_name") or ue.get("nom_matiere"))
            if not nom:
                continue

            # Le niveau du bloc (déduit du titre du document) prime sur celui de l'IA
            if libelle_bloc:
                niveau = libelle_bloc
            else:
                brut = ue.get("niveau") or donnees.get("niveau")
                cle = cle_niveau(brut) if brut else None
                niveau = libelle_pour_cle(cle) if cle else (str(brut).strip() if brut else "")

            try:
                heures = float(ue.get("total_hours", ue.get("heure_totale", 0)) or 0)
            except (TypeError, ValueError):
                heures = 0.0
            if heures <= 0:
                try:
                    heures = float(ue.get("credits", 0) or 0) * CREDITS_VERS_HEURES
                except (TypeError, ValueError):
                    heures = 0.0
            heures = int(round(heures))

            cle_dedup = ((niveau or "").lower(), nom.lower(), heures)
            if cle_dedup in deja_vus:
                continue
            deja_vus.add(cle_dedup)

            matieres.append(
                {"niveau": niveau, "nom_matiere": nom, "total_hours": heures}
            )

    return matieres


# ---------------------------------------------------------------- Pipeline
def analyser_programme(filepath, niveau_force=None):
    """
    Analyse un PDF de programme.

    1) Tableau : lecture directe (exacte, sans IA, sans quota).
    2) Sinon : IA Gemini, par blocs qui ne mélangent jamais deux niveaux.
    """
    df = extract_pdf(filepath)
    print(f"📊 PDF extrait: {len(df)} lignes")

    niveaux_pdf = _detecter_niveaux_document(filepath)
    niveau_force_libelle = None
    if niveau_force:
        cle = cle_niveau(niveau_force)
        niveau_force_libelle = libelle_pour_cle(cle) if cle else str(niveau_force).strip()

    matieres, avertissements = extraire_matieres_tableau(
        df,
        niveau_force=niveau_force_libelle,
        credits_vers_heures=CREDITS_VERS_HEURES,
    )

    if matieres:
        mode = "tableau"
        print(f"📋 Tableau lu directement : {len(matieres)} matière(s), IA non nécessaire")
    else:
        mode = "ia"
        print("🤖 Pas de tableau exploitable : analyse par l'IA")
        resultats = _analyser_avec_ia(df, niveaux_pdf, niveau_force_libelle)
        matieres = _normaliser_resultats_ia(resultats)

    for avertissement in avertissements:
        print(f"⚠️ {avertissement}")

    return {
        "mode": mode,
        "niveaux": niveaux_pdf,
        "matieres": matieres,
        "avertissements": avertissements,
    }


def analyser_etudiants(filepath):
    """
    Lit la liste des étudiants d'un PDF (nom complet, filière, niveau/classe, email).

    1) tableau : lecture directe ; 2) lignes « champs séparés + email » : lecture
    directe ; 3) le reste est confié à l'IA (par blocs, avec reprises).
    """
    df = extract_pdf(filepath)
    print(f"📊 PDF extrait: {len(df)} lignes")

    fiches = extraire_etudiants_tableau(df)
    if fiches:
        print(f"📋 Tableau lu directement : {len(fiches)} étudiant(s), IA non nécessaire")
        return {"mode": "tableau", "etudiants": normaliser_fiches(fiches)}

    lignes = _lignes_du_document(df)
    fiches, non_lues = extraire_etudiants_texte(lignes)
    mode = "texte"

    # Lignes à confier à l'IA : celles qu'on n'a pas su lire (ou tout le texte
    # si aucune ligne ne contient d'email). On ignore celles sans lettres/chiffres.
    a_confier = [ligne for ligne in non_lues if re.search(r"[A-Za-zÀ-ÿ]{2}", ligne)]
    if a_confier and (not fiches or any("@" in ligne for ligne in a_confier)):
        mode = "ia"
        print(f"🤖 {len(a_confier)} ligne(s) confiée(s) à l'IA")
        debut_analyse = time.monotonic()
        echecs = 0
        quota = False
        taille = max(BLOCK_SIZE_ETUDIANTS, 20)

        for debut in range(0, len(a_confier), taille):
            bloc = a_confier[debut: debut + taille]
            numero = debut // taille + 1
            print(f"📝 Bloc {numero} : {len(bloc)} ligne(s)")
            try:
                donnees = _appeler_gemini_avec_reprises(prompt_etudiants(bloc), debut_analyse)
            except Exception as erreur:  # noqa: BLE001
                print(f"   ❌ Bloc {numero} abandonné : {str(erreur)[:160]}")
                echecs += 1
                quota = quota or _est_erreur_quota(erreur)
                continue

            liste = donnees.get("etudiants") if isinstance(donnees, dict) else None
            if isinstance(liste, list):
                print(f"   ✅ {len(liste)} étudiant(s)")
                fiches.extend(e for e in liste if isinstance(e, dict))

        if echecs:
            if quota:
                raise AnalyseIncomplete(
                    "Quota Gemini dépassé : attendez environ une minute puis réessayez. "
                    "Aucun étudiant n'a été importé."
                )
            raise AnalyseIncomplete(
                "L'analyse IA est incomplète (service Gemini indisponible ou surchargé). "
                "Aucun étudiant n'a été importé, réessayez dans quelques instants."
            )
    else:
        print(f"📄 Lignes lues directement : {len(fiches)} étudiant(s)")

    return {"mode": mode, "etudiants": normaliser_fiches(fiches)}


def _sauvegarder_pdf():
    """Enregistre le PDF reçu. Retourne (chemin, None) ou (None, réponse d'erreur)."""
    if "file" not in request.files:
        return None, (jsonify({"error": "Aucun fichier envoyé"}), 400)

    file = request.files["file"]

    if file.filename == "":
        return None, (jsonify({"error": "Nom de fichier vide"}), 400)

    if not allowed_file(file.filename):
        return None, (jsonify({"error": "Format non autorisé. Utilisez PDF uniquement."}), 400)

    filename = secure_filename(file.filename)
    filepath = os.path.join(app.config["UPLOAD_FOLDER"], filename)
    file.save(filepath)
    print(f"✅ Fichier sauvegardé: {filepath}")
    return filepath, None


# ---------------------------------------------------------------- Routes
@app.route("/health", methods=["GET"])
def health_check():
    return jsonify({"status": "ok", "message": "IA EduFlow service is running"})


@app.route("/upload", methods=["POST"])
def upload_pdf():
    """Endpoint principal : retourne la liste des matières du PDF."""
    filepath = None
    try:
        print("🔄 Réception du PDF...")
        filepath, erreur = _sauvegarder_pdf()
        if erreur:
            return erreur

        # Champ optionnel : forcer le niveau (ex: "Licence 2")
        niveau_force = (request.form.get("niveau") or "").strip() or None

        try:
            resultat = analyser_programme(filepath, niveau_force)
        except AnalyseIncomplete as erreur_ia:
            print(f"❌ {erreur_ia}")
            return jsonify({"error": str(erreur_ia)}), 502
        except ValueError as erreur_pdf:
            return jsonify({"error": f"Erreur extraction PDF: {erreur_pdf}"}), 500

        matieres = resultat["matieres"]
        print(f"✅ Analyse terminée ({resultat['mode']}): {len(matieres)} matières extraites")
        for matiere in matieres:
            print(
                f"   - [{matiere.get('niveau')}] {matiere['nom_matiere']}: "
                f"{matiere['total_hours']}h"
            )

        return jsonify(matieres), 200

    except Exception as e:  # noqa: BLE001
        import traceback

        traceback.print_exc()
        return jsonify({"error": str(e)}), 500
    finally:
        _supprimer_fichier(filepath)


@app.route("/upload-etudiants", methods=["POST"])
def upload_etudiants():
    """Lit la liste des étudiants d'un PDF et la renvoie pour aperçu (rien n'est enregistré ici)."""
    filepath = None
    try:
        print("🔄 Réception de la liste d'étudiants (PDF)...")
        filepath, erreur = _sauvegarder_pdf()
        if erreur:
            return erreur

        try:
            resultat = analyser_etudiants(filepath)
        except AnalyseIncomplete as erreur_ia:
            print(f"❌ {erreur_ia}")
            return jsonify({"error": str(erreur_ia)}), 502
        except ValueError as erreur_pdf:
            return jsonify({"error": f"Erreur extraction PDF: {erreur_pdf}"}), 500

        etudiants = resultat["etudiants"]
        sans_email = sum(1 for e in etudiants if not e["email"])
        print(f"✅ {len(etudiants)} étudiant(s) lus ({resultat['mode']}), {sans_email} sans email")

        return jsonify(
            {
                "mode": resultat["mode"],
                "etudiants": etudiants,
                "sans_email": sans_email,
            }
        ), 200

    except Exception as e:  # noqa: BLE001
        import traceback

        traceback.print_exc()
        return jsonify({"error": str(e)}), 500
    finally:
        _supprimer_fichier(filepath)


@app.route("/debug", methods=["POST"])
def debug_upload():
    """Même analyse que /upload, avec le détail (mode, niveaux, totaux par niveau)."""
    filepath = None
    try:
        filepath, erreur = _sauvegarder_pdf()
        if erreur:
            return erreur

        niveau_force = (request.form.get("niveau") or "").strip() or None
        resultat = analyser_programme(filepath, niveau_force)

        par_niveau = {}
        for matiere in resultat["matieres"]:
            etat = par_niveau.setdefault(
                matiere["niveau"] or "(non détecté)", {"matieres": 0, "heures": 0}
            )
            etat["matieres"] += 1
            etat["heures"] += matiere["total_hours"]

        return jsonify(
            {
                "success": True,
                "mode": resultat["mode"],
                "niveaux": resultat["niveaux"],
                "matieres": resultat["matieres"],
                "par_niveau": par_niveau,
                "avertissements": resultat["avertissements"],
            }
        ), 200

    except AnalyseIncomplete as erreur_ia:
        return jsonify({"error": str(erreur_ia)}), 502
    except Exception as e:  # noqa: BLE001
        import traceback

        traceback.print_exc()
        return jsonify({"error": str(e)}), 500
    finally:
        _supprimer_fichier(filepath)


if __name__ == "__main__":
    print("=" * 60)
    print("🚀 Serveur IA EduFlow - Démarrage...")
    print("=" * 60)
    print("📡 Endpoints disponibles :")
    print("   - GET  /health")
    print("   - POST /upload   (champ optionnel : niveau)")
    print("   - POST /upload-etudiants")
    print("   - POST /debug")
    print(f"⚙️  Taille des blocs : {BLOCK_SIZE} lignes")
    print(f"⚙️  Limite Gemini : {GEMINI_REQUETES_PAR_MINUTE:g} requêtes/minute")
    print(f"⚙️  Conversion crédits → heures : ×{CREDITS_VERS_HEURES:g}")
    print("=" * 60)

    app.run(host="0.0.0.0", port=5000, debug=False)