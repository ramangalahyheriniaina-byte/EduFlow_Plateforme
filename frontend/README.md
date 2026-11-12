# apk_web_eduflow

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.



#Modification pour l'integration de l'IA analyse pdf

lib/Administrateur/services/ia_service.dart : 
- Communication avec le backend IA
- Méthodes :
    - checkHealth() : Vérifie la connexion
    - analyserPdf() : Envoie PDF et reçoit données filtrées
    - analyserPdfDebug() : Version avec infos debug
    - testConnexion() : Utilitaire de test

lib/Administrateur/services/pdf_services.dart : 
- Utilise IAService pour l'analyse
- Méthode analyser() retourne données filtrées
- Vérification santé serveur avant envoi

lib/Administrateur/pages/Cours/view_models/cours_view_model.dart :
- SUPPRESSION des données mockées (referentielMatieres)
-  Mise à jour de genererDepuisPdf() pour utiliser l'IA
-  Gestion des erreurs améliorée
- Rafraîchissement auto après génération

lib/Administrateur/pages/Cours/view/upload_pdf.dar :
- Interface utilisateur améliorée
- Feedback visuel pendant l'analyse
- Messages d'erreur explicites
- Affichage statut serveur

lib/Administrateur/pages/Cours/view/cours_list_view.dart
-  SUPPRESSION des icônes de matières
- Interface plus épurée


Flux de données:
1.  UploadProgrammeView
   └── Sélection PDF → envoi à CoursViewModel

2.  CoursViewModel
   └── Appelle PdfAnalyseService.analyser()

3.  PdfAnalyseService
   └── Utilise IAService pour communiquer avec backend

4.  Backend IA (Python/Flask)
   ├── Reçoit PDF → /upload
   ├── Extrait texte avec pdf_extractor.py
   ├── Analyse par blocs avec Gemini
   ├── Filtre données (nom_matiere, total_hours)
   └── Retourne JSON filtré

5.  Flutter
   ├── Reçoit données filtrées
   ├── Supprime anciennes matières
   ├── Crée nouvelles matières dans BDD
   └── Affiche dans CoursListView


Configuration réseau
Backend IA
URL par défaut : http://localhost:5000 (surchargeable avec
`--dart-define=IA_BASE_URL=http://<ip-locale>:5000`)

Les URLs de l'authentification et de l'API pédagogie suivent le même principe
avec `AUTH_BASE_URL` et `API_BASE_URL`.

Endpoints:

GET /health - Vérification santé

POST /upload - Analyse PDF

POST /debug - Version debug

---

# Correction : authentification et analyse PDF par niveau

## Authentification

Nouveaux écrans :

- `lib/auth/view/register_view.dart` : création de compte (nom, email, mot de passe,
  confirmation, choix du rôle `admin` / `prof` / `etudiant`).
- `lib/auth/view/forgot_password_view.dart` : demande d'un code par email puis
  réinitialisation du mot de passe.
- `lib/auth/widgets/login_form.dart` : connexion par **email** (plus de nom
  d'utilisateur), liens « Mot de passe oublié ? » et « Créer un compte ».

Services et état :

- `lib/auth/services/auth_service.dart` : `login`, `register`, `forgotPassword`,
  `resetPassword`.
- `lib/auth/view_model/login_view_model.dart` : inscription, réinitialisation,
  normalisation des anciens rôles `teacher` → `prof` et `student` → `etudiant`,
  navigation vers `MainLayout` avec le rôle.
- `lib/main.dart` : routes `/register` et `/forgot-password`.

Le backend d'authentification renvoie toujours `{ id, email, name, role }` ;
`UserModel` accepte aussi l'ancien champ `full_name`.

## Analyse PDF par niveau

Le backend IA renvoie désormais, pour chaque matière, son niveau :

```json
[
  { "niveau": "Licence 1", "nom_matiere": "Programmation 1", "total_hours": 40 }
]
```

- `lib/Administrateur/pages/cours/models/matiere_ia_model.dart` : modèle typé
  (niveau, matière, heures).
- `IAService.analyserPdf()` et `PdfAnalyseService.analyser()` retournent
  `List<MatiereIA>`.
- `CoursViewModel.genererDepuisPdf()` :
  1. regroupe les matières par niveau ;
  2. retrouve la classe correspondante (`Licence 1 Informatique` ↔ `L1`, accents
     normalisés) ;
  3. supprime les anciens cours et matières de cette classe uniquement ;
  4. crée les nouvelles matières dans cette classe.

Les autres classes ne sont plus remplies avec les matières d'un autre niveau.
Si aucune classe ne correspond, un message demande de la créer ou de la
sélectionner dans l'écran d'upload.

## Flux mis à jour

```
UploadProgrammeView
  └── CoursViewModel.genererDepuisPdf(classeSelectionnee: optionnelle)
        └── PdfAnalyseService.analyser()
              └── IAService → POST /upload
                    └── Flask : extrait le texte, détecte le niveau,
                        analyse toutes les lignes avec Gemini,
                        filtre les matières hors niveau,
                        retourne [{ niveau, nom_matiere, total_hours }]
        └── Groupement par niveau → classe correspondante
              └── Suppression de l'ancien programme de CETTE classe
              └── Création des nouvelles matières
```
