#  Intégration IA - EduFlow

## Résumé des modifications

### Date : 21 Février 2026
### Objectif : Remplacer les données mockées par une analyse IA de PDF

---

## 🔧 **1. Backend IA (Python/Flask)**

### Fichiers modifiés/créés :

#### `main.py` (backend IA)
```python
- Ajout des endpoints /upload, /debug, /health
- Gestion des fichiers PDF uploadés
- Analyse par blocs avec Gemini
- Filtrage des données (nom_matiere, total_hours)
- Données de secours en cas d'échec
- Correction du parsing JSON (double parsing évité)




gemini_client.py (modifié) :
- Configuration avec response_mime_type: "application/json"
- Retourne directement un dict Python (pas de double parsing)
- Gestion des erreurs API


Creation : requirements.txt
pandas==2.0.3
pdfplumber==0.10.3
python-dotenv==1.0.0
google-genai==1.63.0
Flask==2.3.3
Flask-CORS==4.0.0
werkzeug==2.3.7


Scripts de lancement :
lance.bat - Version originale (analyse simple)
lance_serveur.bat - Version serveur API

---

## 🎓 **2. Correction du 8 Novembre 2026 — Analyse par niveau**

### Problème

L'analyse PDF appliquait les mêmes matières à toutes les classes : un PDF de
`Licence 1 Informatique` remplissait aussi `Licence 2`, `Master 1`, etc.
De plus :

- `extract_pdf()` ne lisait que les tableaux et plantait sur un PDF en texte plat ;
- l'analyse était limitée aux 40 premières lignes ;
- la déduplication ne tenait pas compte du niveau ;
- les anciennes matières n'étaient pas supprimées en base.

### Solution

#### `pdf_extractor.py`

- extraction des tableaux **ou**, si le PDF n'en contient pas, une ligne par ligne de texte ;
- normalisation des lignes de largeur différente (plus de `rows[0]` sur une liste vide) ;
- nouvelle fonction `extract_text()` pour la détection du niveau.

#### `niveau.py` (nouveau)

- normalisation des accents et de la casse ;
- détection de `Licence 1..5`, `Master 1/2`, `Doctorat`, `L1/M2`, et des niveaux
  secondaires (`6ème` … `Terminale`) ;
- retourne `[{ "cle": "licence1", "libelle": "Licence 1" }]`.

Exemple vérifié sur `exemple_de_programme_eduflow.pdf` : `Licence 1`.

#### `prompt_builder.py`

- le niveau détecté est injecté dans le prompt ;
- interdiction de produire des matières d'un autre niveau ;
- interdiction d'inventer une matière absente des lignes fournies ;
- chaque UE doit renvoyer son propre champ `niveau`.

#### `main.py`

- analyse de **toutes** les lignes (suppression de `MAX_BLOCKS`) ;
- détection du niveau sur le texte complet du PDF ;
- filtrage : une UE dont le niveau n'existe pas dans le PDF est ignorée ;
- déduplication par `(niveau, nom_matiere, total_hours)` ;
- réponse enrichie :

```json
[
  {
    "niveau": "Licence 1",
    "nom_matiere": "Programmation 1",
    "total_hours": 40
  }
]
```

#### Côté Flutter

- `MatiereIA` porte le champ `niveau` ;
- `CoursViewModel.genererDepuisPdf()` groupe les matières par niveau, retrouve la
  classe correspondante (formes `Licence 1` / `L1` / accents) et ne modifie que
  cette classe ;
- `deleteMatiere()` ajouté pour supprimer réellement l'ancien programme ;
- la classe sélectionnée dans l'interface sert uniquement de secours si le niveau
  du PDF ne correspond à aucune classe.

