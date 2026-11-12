# Guide d'installation de l'environnement de développement

Ce guide décrit l'installation complète des outils nécessaires pour lancer
EduFlow en local sous Windows (Git Bash / PowerShell). Il ne crée aucun fichier
`.env` : les variables sensibles restent à ta charge (voir §6).

## Récapitulatif

| Outil | Version conseillée | Utilisé par |
| --- | --- | --- |
| Flutter SDK (Dart inclus) | dernière version stable, Dart ≥ 3.10.7 | `frontend/` |
| Google Chrome | version récente | cible web du frontend |
| Node.js + npm | Node ≥ 20 (testé avec 24.22.1, npm 11.19.1) | `backend/Login` |
| Python | 3.11 ou 3.12 | `backend/Analyse`, `backend/pedagologie` |
| PostgreSQL | 16 (ou Docker) | base de données |
| Docker Desktop | optionnel mais recommandé | lancement complet |

> **Important** : la machine ne dispose actuellement que de Python 3.15. Les
> versions épinglées (`pandas==2.0.3`, `Flask==2.3.3`, `psycopg2-binary==2.9.9`)
> ne publient pas de paquets compatibles avec Python 3.15. Installe Python 3.11
> ou 3.12 (les deux peuvent cohabiter grâce au lanceur `py`), ou utilise Docker.

---

## 1. Flutter SDK

Le SDK Flutter embarque Dart : il ne faut **pas** installer Dart séparément.

### Option A — archive officielle (recommandée)

1. Télécharger l'archive stable Windows sur
   <https://docs.flutter.dev/get-started/install/windows>.
2. Extraire l'archive dans un chemin court, sans espace ni accent :
   `C:\dev\flutter` (le dossier doit contenir `bin\flutter.bat`).
3. Ajouter `C:\dev\flutter\bin` au `PATH` de l'utilisateur.

   Interface graphique : *Paramètres Windows → Système → Informations système
   → Paramètres avancés du système → Variables d'environnement*, puis modifier
   la variable utilisateur `Path`.

   En PowerShell, sans écraser le `PATH` existant :

   ```powershell
   $path = [Environment]::GetEnvironmentVariable("Path", "User")
   [Environment]::SetEnvironmentVariable("Path", "$path;C:\dev\flutter\bin", "User")
   ```

   Éviter `setx PATH "%PATH%;..."` : la valeur est tronquée au-delà de
   1024 caractères et peut casser le `PATH`.

4. Fermer puis rouvrir le terminal, et vérifier :

   ```bash
   flutter --version
   flutter doctor
   ```

5. Activer la cible web (une seule fois) et installer les dépendances :

   ```bash
   flutter config --enable-web
   cd frontend
   flutter pub get
   ```

### Option B — clone Git de la branche stable

```bash
mkdir -p /c/dev && cd /c/dev
git clone https://github.com/flutter/flutter.git -b stable --depth 1
echo 'export PATH="$PATH:/c/dev/flutter/bin"' >> ~/.bashrc
source ~/.bashrc
flutter --version
```

### Vérification

`flutter doctor -v` doit signaler **Flutter** et **Chrome** en vert. Les lignes
Android Studio / Visual Studio peuvent rester en rouge : elles ne concernent que
les cibles mobiles et Windows desktop, pas le web utilisé par ce projet.

### Lancer le frontend

```bash
cd frontend
flutter run -d chrome --web-port=8080
```

Le port 8080 est important : le backend d'authentification n'autorise que les
origines `8080`, `5555`, `3000` et `3001` (CORS). Sans `--web-port`, Flutter
choisit un port aléatoire et les appels à l'API sont bloqués par le navigateur.

Les URLs des services sont configurables au build :

```bash
flutter run -d chrome --web-port=8080 \
  --dart-define=AUTH_BASE_URL=http://localhost:3000/api/auth \
  --dart-define=API_BASE_URL=http://localhost:8000 \
  --dart-define=IA_BASE_URL=http://localhost:5000
```

---

## 2. Backend d'authentification (Node.js)

```bash
cd backend/Login
npm install
npm start
```

- Node ≥ 20 est requis par les dépendances actuelles ; Node 24 est testé.
- Le serveur lit `backend/Login/.env` (chargé par `dotenv` depuis le dossier
  courant) et écoute sur `http://localhost:3000`.
- Pour le développement avec rechargement : `npm run dev` (nodemon).
- Vérification rapide : `curl http://localhost:3000/api/health`.

---

## 3. Services Python

### Option A — Docker (recommandée)

Docker Desktop doit être démarré, puis à la racine du dépôt :

```bash
docker compose up -d --build
docker compose ps
docker compose logs -f
```

Services exposés : frontend <http://localhost:8081>, authentification
<http://localhost:3000>, pédagogie <http://localhost:8000>, analyse
<http://localhost:5000>.

### Option B — installation locale

Installer Python 3.11 ou 3.12 depuis <https://www.python.org/downloads/windows/>.
Le lanceur `py` permet de choisir la version (`py -0p` liste les versions).

**Service d'analyse IA** (Flask + Gemini) :

```bash
cd backend/Analyse
py -3.12 -m venv .venv
source .venv/Scripts/activate
python -m pip install --upgrade pip
pip install -r requirements.txt
python main.py
```

**API pédagogie** (FastAPI) :

```bash
cd backend/pedagologie
py -3.12 -m venv .venv
source .venv/Scripts/activate
python -m pip install --upgrade pip
pip install -r requirements.txt
python run.py
```

Sous Git Bash, l'activation d'un venv Windows se fait avec
`source .venv/Scripts/activate` (et non `bin/activate`). Pour quitter :
`deactivate`.

---

## 4. Base de données PostgreSQL

Deux possibilités :

- **Docker** : le service `postgres` de `docker-compose.yml` crée la base et
  joue `database/init.sql` automatiquement au premier démarrage.
- **PostgreSQL local** : créer la base puis exécuter les scripts dans l'ordre :

  ```bash
  psql -U postgres -f database/init.sql
  ```

  Pour une base déjà existante, appliquer la migration décrite dans le
  `README.md` (§6).

---

## 5. Vérifications après installation

```bash
flutter --version          # SDK Flutter disponible
flutter doctor             # Chrome détecté
cd frontend && flutter analyze
cd ../../backend/Login && node --check src/app.js
cd ../Analyse && python -m py_compile main.py niveau.py pdf_extractor.py prompt_builder.py
cd ../pedagologie && python -m py_compile run.py
```

Puis démarrer chaque service et vérifier :

```bash
curl http://localhost:3000/api/health
curl http://localhost:8000/api/v1/health
curl http://localhost:5000/health
```

---

## 6. Variables d'environnement

Ne jamais committer de fichier `.env`. Les variables attendues sont documentées
dans le `README.md` (§5) ; les principales :

| Variable | Service | Rôle |
| --- | --- | --- |
| `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD` | Login | connexion PostgreSQL |
| `JWT_SECRET`, `JWT_EXPIRE` | Login | signature des tokens |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM`, `SMTP_SECURE` | Login | envoi des codes de réinitialisation |
| `GEMINI_API_KEY` | Analyse | accès à l'API Gemini |
| `DATABASE_URL` | pédagogie | connexion SQLAlchemy |

Sans configuration SMTP, le code de réinitialisation est écrit dans la console
du backend (pratique en développement).

---

## 7. Dépannage

| Symptôme | Cause / solution |
| --- | --- |
| `flutter: command not found` | `C:\dev\flutter\bin` absent du `PATH`, ou terminal non rouvert. |
| `flutter doctor` ne voit pas Chrome | Installer Google Chrome, puis relancer `flutter doctor`. |
| `ModuleNotFoundError: No module named 'flask'` | Le venv n'est pas activé, ou `pip install -r requirements.txt` n'a pas été exécuté. |
| Échec de compilation de `pandas` / `psycopg2` | Python 3.15 installé : utiliser Python 3.11/3.12 ou Docker. |
| Requêtes API bloquées (CORS) | Lancer Flutter avec `--web-port=8080`, ou ajouter l'origine dans `backend/Login/src/app.js`. |
| `JWT_SECRET est absent` | Ajouter `JWT_SECRET` dans `backend/Login/.env`. |
| Port déjà utilisé | `docker compose down`, ou changer le port dans `.env` (`*_PORT`). |
| Analyse PDF très lente | Augmenter `IA_TIMEOUT_SECONDS` via `--dart-define`. |
