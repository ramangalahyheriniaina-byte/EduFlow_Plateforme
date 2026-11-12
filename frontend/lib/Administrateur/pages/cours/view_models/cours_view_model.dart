// lib/Administrateur/pages/Cours/view_models/cours_view_model.dart
import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'package:apk_web_eduflow/core/services/api_service.dart';
import '../services/cours_service.dart';
import '../../../core/status_enum.dart';
import '../models/annee_scolaire_model.dart';
import '../models/classe_model.dart';
import '../models/cours_model.dart';
import '../models/matiere_ia_model.dart';
import '../models/matiere_model.dart';
import '../models/prof_model.dart';
import '../../../services/pdf_services.dart';

class CoursViewModel extends ChangeNotifier {
  // ========== SERVICES ==========
  final CoursService _coursService = CoursService();
  final PdfAnalyseService _pdfService = PdfAnalyseService();

  // ========== DONNÉES ==========
  AnneeScolaire? _anneeScolaire;
  List<Classe> _classes = [];
  List<Prof> _profs = [];
  List<Cours> _cours = [];

  bool _isLoading = false;
  String? _error;
  bool _isInitialized = false;

  // ========== NOUVEAU : SETUP ==========
  bool _setupChecked = false;
  bool _needsSetup = true;

  bool get needsSetup => _needsSetup;
  bool get setupChecked => _setupChecked;

  // ========== DERNIÈRE ANALYSE PDF ==========
  String? _dernierNiveauDetecte;
  String? _dernierAvertissement;

  String? get dernierNiveauDetecte => _dernierNiveauDetecte;
  String? get dernierAvertissement => _dernierAvertissement;

  // ========== GETTERS ==========
  AnneeScolaire? get anneeScolaire => _anneeScolaire;
  List<Classe> get classes => _classes;
  List<Prof> get profs => _profs;

  // GETTER : Retourne les cours avec leurs relations enrichies
  List<Cours> get coursList {
    return _cours.map((cours) {
      return cours.copyWith(
        matiere: getMatiereById(cours.idMatiere),
        prof: getProfById(cours.idProf),
        classe: _getClasseByMatiereId(cours.idMatiere),
      );
    }).toList();
  }

  List<Cours> get cours => coursList;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isInitialized => _isInitialized;

  // ========== NOUVELLE MÉTHODE : CHECK SETUP ==========
  Future<bool> checkIfSetupNeeded() async {
    if (_setupChecked) return _needsSetup;

    _isLoading = true;
    notifyListeners();

    try {
      print('🔍 Vérification si configuration nécessaire...');

      final isComplete = await _coursService.isSetupComplete();

      if (isComplete) {
        print('✅ Système déjà configuré, chargement des données...');
        await loadInitialData();
        _needsSetup = false;
      } else {
        print('⚠️ Configuration requise');
        _needsSetup = true;
      }

      _setupChecked = true;
      _isLoading = false;
      notifyListeners();

      return _needsSetup;
    } catch (e) {
      print('❌ Erreur checkIfSetupNeeded: $e');
      _needsSetup = true;
      _setupChecked = true;
      _isLoading = false;
      notifyListeners();
      return true;
    }
  }

  // ========== CHARGEMENT INITIAL DES DONNÉES ==========
  Future<void> loadInitialData() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print('🔄 Chargement des données depuis API...');

      final classesData = await _coursService.getAllClasses();
      final profsData = await _coursService.getAllProfs();
      final coursData = await _coursService.getAllCours();
      final anneesData = await _coursService.getAllAnneeScolaires();

      _classes = classesData;
      _profs = profsData;
      _cours = coursData;

      _anneeScolaire = anneesData.isNotEmpty
          ? anneesData.firstWhere(
              (a) => a.isActive,
              orElse: () => anneesData.first,
            )
          : null;

      // Mettre à jour needsSetup
      // Même critère que le backend : année active + au moins 1 classe.
      // (Les profs s'ajoutent après l'assistant, on ne les exige pas ici.)
      _needsSetup = !(_anneeScolaire != null && _classes.isNotEmpty);

      if (!_needsSetup) {
        print('✅ Données existantes trouvées, setup non nécessaire');
      }

      print('📊 Données chargées:');
      print('   - Classes: ${_classes.length}');
      print('   - Profs: ${_profs.length}');
      print('   - Cours: ${_cours.length}');
      print('   - Année scolaire: ${_anneeScolaire?.displayName ?? "Aucune"}');
      print('   - Needs setup: $_needsSetup');

      _isInitialized = true;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors du chargement des données: $e';
      print('❌ Erreur loadInitialData: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== INITIALISATION ANNÉE SCOLAIRE ==========
  /// Crée l'année scolaire et les classes demandées.
  /// - Réutilise l'année si elle existe déjà (le backend évite les doublons).
  /// - Ignore les classes qui existent déjà au lieu de planter.
  /// Retourne true si tout s'est bien passé, false sinon (voir [error]).
  Future<bool> initialiserAnneeScolaire({
    required int startYear,
    required int endYear,
    required List<String> nomsClasses,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print('🚀 Initialisation nouvelle année scolaire...');

      final annee = AnneeScolaire(
        startYear: startYear,
        endYear: endYear,
        isActive: true,
      );

      _anneeScolaire = await _coursService.createAnneeScolaire(annee);
      print('✅ Année scolaire prête: ${_anneeScolaire!.displayName}');

      // On repart des classes déjà présentes en base
      _classes = await _coursService.getAllClasses();

      for (final nomBrut in nomsClasses) {
        final nomClasse = nomBrut.trim();
        if (nomClasse.isEmpty) continue;

        final existeDeja = _classes.any(
          (c) => c.nomClasse.trim().toLowerCase() == nomClasse.toLowerCase(),
        );
        if (existeDeja) {
          print('ℹ️ Classe « $nomClasse » déjà existante, ignorée');
          continue;
        }

        try {
          final classeCreee =
              await _coursService.createClasse(Classe(nomClasse: nomClasse));
          _classes.add(classeCreee);
          print('✅ Classe créée: $nomClasse');
        } catch (e) {
          // Filet de sécurité : si le backend dit qu'elle existe, on continue
          if (e.toString().contains('existe déjà')) {
            print('ℹ️ Classe « $nomClasse » déjà existante (backend)');
            continue;
          }
          rethrow;
        }
      }

      // Rafraîchit la liste pour avoir toutes les classes (et leurs matières)
      _classes = await _coursService.getAllClasses();

      _needsSetup = false;
      _isInitialized = true;
      _isLoading = false;
      notifyListeners();

      print('✅ Initialisation terminée avec succès!');
      return true;
    } catch (e) {
      _error = 'Erreur lors de l\'initialisation: $e';
      print('❌ Erreur initialiserAnneeScolaire: $e');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ========== RESET SETUP CHECK ==========
  void resetSetupCheck() {
    _setupChecked = false;
    notifyListeners();
  }

  // ========== GÉNÉRER LES MATIÈRES DEPUIS PDF (AVEC IA) ==========
  /// Analyse le PDF et rattache chaque matière au niveau (classe) auquel elle
  /// appartient réellement. Les autres classes ne sont jamais touchées.
  Future<int> genererDepuisPdf(
    Uint8List pdfBytes, {
    String? classeSelectionnee,
  }) async {
    _isLoading = true;
    _error = null;
    _dernierNiveauDetecte = null;
    _dernierAvertissement = null;
    notifyListeners();

    try {
      print(' Génération des matières depuis PDF via IA...');

      final List<MatiereIA> matieresIA = await _pdfService.analyser(pdfBytes);

      print(' Matières extraites par l\'IA: ${matieresIA.length}');

      if (matieresIA.isEmpty) {
        throw Exception('Aucune matière détectée dans le PDF');
      }

      final niveaux = <String>{
        for (final matiere in matieresIA)
          if (matiere.niveau.isNotEmpty) matiere.niveau,
      };
      _dernierNiveauDetecte = niveaux.isEmpty ? null : niveaux.join(', ');

      // Grouper les matières par niveau : chaque groupe va dans SA classe.
      final Map<String, List<MatiereIA>> parNiveau = {};
      for (final matiere in matieresIA) {
        parNiveau.putIfAbsent(matiere.niveau, () => []).add(matiere);
      }

      final Map<String, Classe?> classesResolues = {};
      for (final niveau in parNiveau.keys) {
        if (niveau.isEmpty) continue;
        classesResolues[niveau] =
            _trouverClassePourNiveau(niveau, classeSelectionnee);
      }

      final niveauxNonRattaches = <String>[];
      final matieresEnErreur = <String>[];
      var totalCreees = 0;
      var totalMisesAJour = 0;
      var totalTraitees = 0;

      for (final entree in parNiveau.entries) {
        final Classe? classe = entree.key.isEmpty
            ? _trouverClassePourMatiereSansNiveau(
                classesResolues,
                classeSelectionnee,
              )
            : classesResolues[entree.key];

        if (classe == null) {
          niveauxNonRattaches.add(
            entree.key.isEmpty ? 'niveau non détecté' : entree.key,
          );
          continue;
        }

        print(' Niveau « ${entree.key} » → classe ${classe.nomClasse}');

        // On NE SUPPRIME PLUS le programme existant : supprimer les matières
        // effaçait aussi leurs cours (affectations de professeurs) et leurs
        // séances. Chaque matière du PDF est mise à jour si elle existe déjà
        // (même nom), sinon elle est ajoutée.
        final existantes = List<Matiere>.from(classe.matieres ?? const <Matiere>[]);

        for (final matiereIA in entree.value) {
          final cleNom = _normaliserTexte(matiereIA.nomMatiere);
          Matiere? existante;
          for (final m in existantes) {
            if (_normaliserTexte(m.nomMatiere) == cleNom) {
              existante = m;
              break;
            }
          }

          try {
            if (existante != null && existante.idMatiere != null) {
              if (existante.heureTotale != matiereIA.heureTotale) {
                await _coursService.updateMatiere(
                  existante.idMatiere!,
                  heureTotale: matiereIA.heureTotale,
                );
                totalMisesAJour++;
                print('    mise à jour ${matiereIA.nomMatiere} → ${matiereIA.heureTotale}h');
              } else {
                print('    inchangée ${matiereIA.nomMatiere}');
              }
              totalTraitees++;
              continue;
            }

            final nouvelleMatiere = Matiere(
              nomMatiere: matiereIA.nomMatiere,
              heureTotale: matiereIA.heureTotale,
              idClasse: classe.idClasse!,
            );
            final matiereCreee = await _coursService.createMatiere(nouvelleMatiere);
            classe.matieres ??= [];
            classe.matieres!.add(matiereCreee);
            existantes.add(matiereCreee);
            totalCreees++;
            totalTraitees++;
            print('    ajoutée ${matiereCreee.nomMatiere} - ${matiereCreee.heureTotale}h');
          } catch (e) {
            print('    Erreur ${matiereIA.nomMatiere}: $e');
            matieresEnErreur.add(matiereIA.nomMatiere);
          }
        }
      }

      if (niveauxNonRattaches.isNotEmpty) {
        final details = niveauxNonRattaches.toSet().join(', ');
        _dernierAvertissement =
            'Aucune classe ne correspond au niveau « $details ». '
            'Créez cette classe ou sélectionnez-la explicitement.';
        print('⚠️ $_dernierAvertissement');
      }

      if (matieresEnErreur.isNotEmpty) {
        final liste = matieresEnErreur.take(3).join(', ');
        final suite = matieresEnErreur.length > 3 ? '…' : '';
        final erreurs =
            '${matieresEnErreur.length} matière(s) non enregistrée(s) : $liste$suite';
        _dernierAvertissement = _dernierAvertissement == null
            ? erreurs
            : '$_dernierAvertissement $erreurs';
      }

      if (totalTraitees == 0) {
        throw Exception(
          _dernierAvertissement ??
              'Aucune matière n\'a pu être rattachée à une classe',
        );
      }

      await loadInitialData();
      _isLoading = false;
      notifyListeners();
      print(' Génération IA terminée: $totalCreees ajoutée(s), '
          '$totalMisesAJour mise(s) à jour, $totalTraitees traitée(s)');
      return totalTraitees;
    } catch (e) {
      _error = 'Erreur lors de la génération IA: $e';
      _isLoading = false;
      notifyListeners();
      print('❌ Erreur genererDepuisPdf: $e');
      rethrow;
    }
  }

  /// Retrouve la classe correspondant au niveau détecté dans le PDF.
  Classe? _trouverClassePourNiveau(String niveau, String? classeSelectionnee) {
    final cle = _cleNiveau(niveau);

    if (cle != null) {
      final candidats = _classes
          .where((classe) => _cleNiveau(classe.nomClasse) == cle)
          .toList();

      if (candidats.isNotEmpty) {
        if (classeSelectionnee != null) {
          final selection = _trouverClasseParNom(classeSelectionnee);
          if (selection != null && candidats.contains(selection)) {
            return selection;
          }
        }
        return candidats.first;
      }
    }

    final normalise = _normaliserTexte(niveau);
    if (normalise.isNotEmpty) {
      for (final classe in _classes) {
        final nom = _normaliserTexte(classe.nomClasse);
        if (nom == normalise ||
            nom.contains(normalise) ||
            normalise.contains(nom)) {
          return classe;
        }
      }
    }

    if (classeSelectionnee != null && classeSelectionnee.trim().isNotEmpty) {
      return _trouverClasseParNom(classeSelectionnee);
    }

    if (_classes.length == 1) return _classes.first;

    return null;
  }

  Classe? _trouverClassePourMatiereSansNiveau(
    Map<String, Classe?> classesResolues,
    String? classeSelectionnee,
  ) {
    if (classeSelectionnee != null && classeSelectionnee.trim().isNotEmpty) {
      final selection = _trouverClasseParNom(classeSelectionnee);
      if (selection != null) return selection;
    }

    final resolues =
        classesResolues.values.whereType<Classe>().toSet().toList();
    if (resolues.length == 1) return resolues.first;
    if (_classes.length == 1) return _classes.first;

    return null;
  }

  Classe? _trouverClasseParNom(String nom) {
    final cible = _normaliserTexte(nom);
    if (cible.isEmpty) return null;

    for (final classe in _classes) {
      if (_normaliserTexte(classe.nomClasse) == cible) return classe;
    }

    for (final classe in _classes) {
      final nomClasse = _normaliserTexte(classe.nomClasse);
      if (nomClasse.contains(cible) || cible.contains(nomClasse)) {
        return classe;
      }
    }

    return null;
  }

  String _normaliserTexte(String valeur) {
    const remplacements = {
      'à': 'a', 'â': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i',
      'ô': 'o', 'ö': 'o',
      'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c', 'œ': 'oe',
      '’': ' ', "'": ' ',
    };

    var texte = valeur.toLowerCase();
    remplacements.forEach((source, cible) {
      texte = texte.replaceAll(source, cible);
    });

    return texte.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }

  String? _cleNiveau(String texte) {
    final normalise = _normaliserTexte(texte);

    if (normalise.contains('doctorat')) return 'doctorat';

    final diplome =
        RegExp(r'\b(licence|master)\s*([1-5])\b').firstMatch(normalise);
    if (diplome != null) {
      return '${diplome.group(1)}${diplome.group(2)}';
    }

    final courte = RegExp(r'\b([lm])\s?([1-3])\b').firstMatch(texte.toLowerCase());
    if (courte != null) {
      return courte.group(1) == 'l'
          ? 'licence${courte.group(2)}'
          : 'master${courte.group(2)}';
    }

    const secondaire = {
      'sixieme': '6eme', '6eme': '6eme',
      'cinquieme': '5eme', '5eme': '5eme',
      'quatrieme': '4eme', '4eme': '4eme',
      'troisieme': '3eme', '3eme': '3eme',
      'seconde': '2nde', '2nde': '2nde',
      'premiere': '1ere', '1ere': '1ere',
      'terminale': 'terminale',
    };

    for (final entree in secondaire.entries) {
      if (RegExp('\\b${entree.key}\\b').hasMatch(normalise)) {
        return entree.value;
      }
    }

    return null;
  }

  // ========== GESTION DES PROFS ==========
  /// Message lisible à partir d'une exception (retire les préfixes techniques).
  String _messageUtilisateur(Object e) {
    var message = e.toString();
    final i = message.lastIndexOf('Exception: ');
    if (i != -1) message = message.substring(i + 'Exception: '.length);
    return message;
  }

  /// Ajoute un professeur (nom, prénom, téléphone, email).
  /// Retourne null si tout s'est bien passé, sinon le message d'erreur à afficher.
  Future<String?> ajouterProf({
    required String nom,
    String? prenom,
    String? telephone,
    String? email,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print(' Ajout professeur: $prenom $nom ($email)');

      final newProf = Prof(
        nom: nom,
        prenom: prenom,
        telephone: telephone,
        email: email,
        nbAbs: 0,
      );
      final profCree = await _coursService.createProf(newProf);
      _profs.add(profCree);

      print(' Professeur ajouté: ${profCree.nomProf} (ID: ${profCree.idProf})');

      _isLoading = false;
      notifyListeners();
      return null;
    } catch (e) {
      print('❌ Erreur ajouterProf: $e');
      _isLoading = false;
      notifyListeners();
      return _messageUtilisateur(e);
    }
  }

  /// Modifie la fiche d'un professeur.
  /// Retourne null si tout s'est bien passé, sinon le message d'erreur à afficher.
  Future<String?> modifierProf(Prof prof) async {
    if (prof.idProf == null) return 'Professeur invalide';

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final misAJour = await _coursService.updateProf(prof.idProf!, prof);

      final index = _profs.indexWhere((p) => p.idProf == prof.idProf);
      if (index != -1) {
        _profs[index] = misAJour;
      }

      print(' Professeur modifié: ${misAJour.nomProf}');

      _isLoading = false;
      notifyListeners();
      return null;
    } catch (e) {
      print('❌ Erreur modifierProf: $e');
      _isLoading = false;
      notifyListeners();
      return _messageUtilisateur(e);
    }
  }

  Future<void> supprimerProf(int idProf) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print(' Suppression professeur ID: $idProf');

      final coursDuProf = _cours.where((c) => c.idProf == idProf).toList();
      for (var cours in coursDuProf) {
        if (cours.idCours != null) {
          await _coursService.deleteCours(cours.idCours!);
        }
      }

      await _coursService.deleteProf(idProf);
      _profs.removeWhere((p) => p.idProf == idProf);
      _cours.removeWhere((c) => c.idProf == idProf);

      print(' Professeur supprimé avec succès');

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors de la suppression du professeur: $e';
      print('❌ Erreur supprimerProf: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== AFFECTATION PROF À MATIÈRE ==========
  Future<void> affecterProfAMatiere({required int idMatiere, required int idProf}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print(' Affectation prof $idProf à matière $idMatiere');

      final existingCoursIndex = _cours.indexWhere((c) => c.idMatiere == idMatiere);

      if (existingCoursIndex != -1) {
        final cours = _cours[existingCoursIndex];
        final coursUpdate = cours.copyWith(idProf: idProf);

        if (cours.idCours != null) {
          await _coursService.updateCours(cours.idCours!, coursUpdate);
          _cours[existingCoursIndex] = coursUpdate;
          print(' Cours mis à jour: ${cours.idCours}');
        }
      } else {
        final newCours = Cours(
          statut: StatutCours.nonCommence,
          idMatiere: idMatiere,
          idProf: idProf,
          cumul: 0,
        );

        final coursCree = await _coursService.createCours(newCours);
        _cours.add(coursCree);
        print(' Nouveau cours créé: ${coursCree.idCours}');
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors de l\'affectation: $e';
      print('❌ Erreur affecterProfAMatiere: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== UTILITAIRES ==========
  Classe? getClasseById(int id) {
    try {
      return _classes.firstWhere((c) => c.idClasse == id);
    } catch (e) {
      return null;
    }
  }

  Matiere? getMatiereById(int id) {
    for (var classe in _classes) {
      if (classe.matieres != null) {
        try {
          return classe.matieres!.firstWhere((m) => m.idMatiere == id);
        } catch (e) {
          continue;
        }
      }
    }
    return null;
  }

  Prof? getProfById(int id) {
    try {
      return _profs.firstWhere((p) => p.idProf == id);
    } catch (e) {
      return null;
    }
  }

  Classe? _getClasseByMatiereId(int idMatiere) {
    for (var classe in _classes) {
      if (classe.matieres != null) {
        if (classe.matieres!.any((m) => m.idMatiere == idMatiere)) {
          return classe;
        }
      }
    }
    return null;
  }

  Cours? getCoursForMatiere(int idMatiere) {
    try {
      final cours = _cours.firstWhere((c) => c.idMatiere == idMatiere);
      return cours.copyWith(
        matiere: getMatiereById(cours.idMatiere),
        prof: getProfById(cours.idProf),
        classe: _getClasseByMatiereId(cours.idMatiere),
      );
    } catch (e) {
      return null;
    }
  }

  int getTotalHeuresClasse(Classe classe) {
    if (classe.matieres == null) return 0;
    return classe.matieres!.fold(0, (sum, m) => sum + m.heureTotale);
  }

  // ========== STATISTIQUES ==========
  int get totalClasses => _classes.length;

  int get totalMatieres {
    return _classes.fold(0, (sum, c) => sum + (c.matieres?.length ?? 0));
  }

  int get totalCours => _cours.length;
  int get matieresAvecProf => _cours.length;
  int get matieresSansProf => totalMatieres - matieresAvecProf;

  // ========== MISE À JOUR DU CUMUL ==========
  Future<void> updateCumulHeures(int coursId, int nouvellesHeures) async {
    _isLoading = true;
    notifyListeners();

    try {
      final coursUpdate = await _coursService.updateCumul(coursId, nouvellesHeures);

      final index = _cours.indexWhere((c) => c.idCours == coursId);
      if (index != -1) {
        _cours[index] = coursUpdate;
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur mise à jour cumul: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== RECHARGEMENT ==========
  Future<void> refreshData() async {
    await loadInitialData();
  }

  // ========== RESET ==========
  void reset() {
    _anneeScolaire = null;
    _classes.clear();
    _profs.clear();
    _cours.clear();
    _isInitialized = false;
    _error = null;
    notifyListeners();
  }

  // ========== GESTION DES ERREURS ==========
  void clearError() {
    _error = null;
    notifyListeners();
  }
}