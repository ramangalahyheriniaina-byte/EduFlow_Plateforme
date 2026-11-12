// frontend/lib/Administrateur/pages/edt/view_model/edt_view_model.dart
import 'package:flutter/material.dart';
import 'package:apk_web_eduflow/core/services/api_service.dart';
import '../services/edt_service.dart';
import '../../../core/status_enum.dart';
import '../../cours/services/cours_service.dart';
import '../../cours/models/cours_model.dart';
import '../../cours/models/classe_model.dart';
import '../Model/edtModel.dart';

class EdtViewModel extends ChangeNotifier {
  // ========== SERVICES ==========
  final EdtService _edtService = EdtService();
  final CoursService _coursService = CoursService();

  // ========== DONNÉES ==========
  Classe? _selectedClasse;
  DateTime _lundiSemaineSelectionnee = DateTime.now();
  Cours? _coursSelectionne;
  List<Edt> _seances = [];
  List<Classe> _classes = [];
  List<Cours> _cours = [];

  bool _isLoading = false;
  String? _error;

  // ========== GETTERS ==========
  Classe? get selectedClasse => _selectedClasse;
  DateTime get lundiSemaineSelectionnee => _lundiSemaineSelectionnee;
  Cours? get coursSelectionne => _coursSelectionne;
  List<Edt> get seances => _seances;
  List<Classe> get classes => _classes;
  List<Cours> get cours => _cours;
  bool get isLoading => _isLoading;
  String? get error => _error;

  EdtViewModel() {
    _initDate();
  }

  void _initDate() {
    _lundiSemaineSelectionnee = _lundiDe(DateTime.now());
  }

  /// Lundi (à minuit) de la semaine qui contient [date].
  DateTime _lundiDe(DateTime date) =>
      DateTime(date.year, date.month, date.day - (date.weekday - 1));

  // ========== CHARGEMENT DES DONNÉES ==========
  Future<void> loadInitialData() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print('🔄 Chargement des données EDT...');

      final classesResponse = await _coursService.getAllClasses();
      _classes = classesResponse is List ? classesResponse : [];

      final coursResponse = await _coursService.getAllCours();
      _cours = coursResponse is List ? coursResponse : [];

      _seances = await _edtService.getAllSeances();

      print('✅ Données EDT chargées:');
      print('   - Classes: ${_classes.length}');
      print('   - Cours: ${_cours.length}');
      print('   - Séances: ${_seances.length}');

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors du chargement des données EDT: $e';
      print('❌ Erreur loadInitialData EDT: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== GESTION CLASSE ==========
  void changerClasse(Classe classe) {
    _selectedClasse = classe;
    _coursSelectionne = null;
    notifyListeners();
  }

  // ========== GESTION SEMAINE ==========
  void changerSemaine(DateTime lundi) {
    _lundiSemaineSelectionnee = _lundiDe(lundi);
    notifyListeners();
  }

  void semaineProchaine() {
    final l = _lundiSemaineSelectionnee;
    _lundiSemaineSelectionnee = DateTime(l.year, l.month, l.day + 7);
    notifyListeners();
  }

  void semainePrecedente() {
    final l = _lundiSemaineSelectionnee;
    _lundiSemaineSelectionnee = DateTime(l.year, l.month, l.day - 7);
    notifyListeners();
  }

  void retourSemaineActuelle() {
    _lundiSemaineSelectionnee = _lundiDe(DateTime.now());
    notifyListeners();
  }

  // ========== GESTION COURS ==========
  void selectionnerCours(Cours? cours) {
    _coursSelectionne = cours;
    notifyListeners();
  }

  // ========== GESTION SÉANCES ==========
  Future<void> ajouterSeance({
    required Cours cours,
    required DateTime dateSeance,
    required String heureDebut,
    required String heureFin,
    DateTime? repeterJusquAu, // si renseigné : répétée chaque semaine jusqu'à cette date
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print('🔄 Ajout séance pour cours: ${cours.idCours}');

      if (cours.idCours == null) {
        throw Exception('Le cours doit avoir un ID');
      }

      final nouvelleSeance = Edt(
        idCours: cours.idCours!,
        dateSeance: dateSeance,
        heureDebut: heureDebut,
        heureFin: heureFin,
        statut: StatutSeance.prevu,
        cours: cours,
      );

      if (repeterJusquAu == null) {
        // ----- Séance unique -----
        if (verifierConflit(dateSeance: dateSeance, heureDebut: heureDebut, heureFin: heureFin)) {
          throw Exception('Conflit d\'horaire détecté');
        }

        final seanceCree = await _edtService.createSeance(nouvelleSeance);
        _seances.add(seanceCree);
        print('✅ Séance ajoutée: ${seanceCree.idSeance}');
      } else {
        // ----- Répétition chaque semaine : on vérifie CHAQUE semaine -----
        var jour = DateTime(dateSeance.year, dateSeance.month, dateSeance.day);
        final fin = DateTime(repeterJusquAu.year, repeterJusquAu.month, repeterJusquAu.day);

        while (!jour.isAfter(fin)) {
          if (verifierConflit(dateSeance: jour, heureDebut: heureDebut, heureFin: heureFin)) {
            final jj = jour.day.toString().padLeft(2, '0');
            final mm = jour.month.toString().padLeft(2, '0');
            throw Exception('Conflit d\'horaire le $jj/$mm/${jour.year} : aucune séance créée');
          }
          jour = DateTime(jour.year, jour.month, jour.day + 7);
        }

        final creees = await _edtService.createSeanceSerie(nouvelleSeance, fin);
        for (final s in creees) {
          s.cours ??= cours;
        }
        _seances.addAll(creees);
        print('✅ ${creees.length} séances ajoutées (chaque semaine)');
      }

      _coursSelectionne = null;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors de l\'ajout de la séance: $e';
      print('❌ Erreur ajouterSeance: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Supprime une séance. Avec [etSuivantes] = true, supprime aussi toutes les
  /// séances suivantes de la même répétition hebdomadaire.
  Future<void> supprimerSeance(int idSeance, {bool etSuivantes = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (etSuivantes) {
        await _edtService.deleteSeanceEtSuivantes(idSeance);
        // On recharge : plusieurs séances (et la progression des cours) ont changé
        _seances = await _edtService.getAllSeances();
        final coursResponse = await _coursService.getAllCours();
        _cours = coursResponse is List ? coursResponse : _cours;
      } else {
        await _edtService.deleteSeance(idSeance);
        _seances.removeWhere((s) => s.idSeance == idSeance);
      }

      print('✅ Séance supprimée: $idSeance');
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors de la suppression de la séance: $e';
      print('❌ Erreur supprimerSeance: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> modifierStatut(int idSeance, StatutSeance nouveauStatut) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (nouveauStatut == StatutSeance.annule) {
        final seanceUpdate = await _edtService.annulerSeance(idSeance);

        final index = _seances.indexWhere((s) => s.idSeance == idSeance);
        if (index != -1) {
          _seances[index] = seanceUpdate;
        }
      } else {
        final seance = _seances.firstWhere((s) => s.idSeance == idSeance);
        final seanceUpdate = seance.copyWith(statut: nouveauStatut);

        await _edtService.updateSeance(idSeance, seanceUpdate);

        final index = _seances.indexWhere((s) => s.idSeance == idSeance);
        if (index != -1) {
          _seances[index] = seanceUpdate;
        }
      }

      print('✅ Statut mis à jour: $idSeance -> ${nouveauStatut.value}');
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors de la modification du statut: $e';
      print('❌ Erreur modifierStatut: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== RÉCUPÉRATION SÉANCES ==========
  List<Edt> seancesDeLaSemaine() {
    // Comparaison par JOUR (sans l'heure) : une séance du lundi suivant
    // n'est plus comptée dans la semaine précédente.
    final lundi = _lundiDe(_lundiSemaineSelectionnee);
    final dimanche = DateTime(lundi.year, lundi.month, lundi.day + 6);

    final seancesSemaine = _seances.where((seance) {
      final jour = DateTime(
        seance.dateSeance.year,
        seance.dateSeance.month,
        seance.dateSeance.day,
      );
      return !jour.isBefore(lundi) && !jour.isAfter(dimanche);
    }).toList();

    if (_selectedClasse != null) {
      return seancesSemaine.where((seance) {
        return seance.cours?.matiere?.idClasse == _selectedClasse!.idClasse;
      }).toList();
    }

    return seancesSemaine;
  }

  List<Edt> seancesDuJour(DateTime date) {
    final seancesJour = _seances.where((seance) =>
    seance.dateSeance.year == date.year &&
        seance.dateSeance.month == date.month &&
        seance.dateSeance.day == date.day).toList();

    if (_selectedClasse != null) {
      final seancesFiltrees = seancesJour.where((seance) {
        return seance.cours?.matiere?.idClasse == _selectedClasse!.idClasse;
      }).toList();

      seancesFiltrees.sort((a, b) => a.heureDebut.compareTo(b.heureDebut));
      return seancesFiltrees;
    }

    seancesJour.sort((a, b) => a.heureDebut.compareTo(b.heureDebut));
    return seancesJour;
  }

  List<Edt> seancesParClasse(int idClasse) {
    return _seances.where((seance) {
      return seance.cours?.matiere?.idClasse == idClasse;
    }).toList();
  }

  List<Edt> seancesParCours(int idCours) {
    return _seances.where((seance) {
      return seance.idCours == idCours;
    }).toList();
  }

  // ========== STATISTIQUES ==========
  int nombreSeancesSemaine() {
    return seancesDeLaSemaine().length;
  }

  double heuresTotalesSemaine() {
    final seances = seancesDeLaSemaine();
    double total = 0.0;

    for (var seance in seances) {
      final debut = _parseHeureToDateTime(seance.heureDebut, seance.dateSeance);
      final fin = _parseHeureToDateTime(seance.heureFin, seance.dateSeance);
      if (debut != null && fin != null) {
        total += fin.difference(debut).inMinutes / 60.0;
      }
    }

    return total;
  }

  bool verifierConflit({
    required DateTime dateSeance,
    required String heureDebut,
    required String heureFin,
  }) {
    final seancesJour = seancesDuJour(dateSeance);

    for (var seance in seancesJour) {
      // Une séance annulée libère son créneau
      if (seance.statut == StatutSeance.annule) continue;

      final debut1 = _parseHeureToDateTime(heureDebut, dateSeance);
      final fin1 = _parseHeureToDateTime(heureFin, dateSeance);
      final debut2 = _parseHeureToDateTime(seance.heureDebut, dateSeance);
      final fin2 = _parseHeureToDateTime(seance.heureFin, dateSeance);

      if (debut1 != null && fin1 != null && debut2 != null && fin2 != null) {
        if ((debut1.isBefore(fin2) && fin1.isAfter(debut2))) {
          return true;
        }
      }
    }

    return false;
  }

  // ========== HELPERS ==========
  TimeOfDay? _parseHeure(String heure) {
    final parts = heure.split(':');
    if (parts.length != 2) return null;

    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);

    if (h == null || m == null) return null;

    return TimeOfDay(hour: h, minute: m);
  }

  DateTime? _parseHeureToDateTime(String heure, DateTime date) {
    final parts = heure.split(':');
    if (parts.length != 2) return null;

    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);

    if (h == null || m == null) return null;

    return DateTime(date.year, date.month, date.day, h, m);
  }

  // ========== CHARGEMENT SPÉCIFIQUE ==========
  Future<void> chargerSeancesSemaine(DateTime lundi) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final dimanche = lundi.add(const Duration(days: 6));

      final seancesSemaine = await _edtService.getSeancesByDateRange(lundi, dimanche);

      // On REMPLACE seulement les séances de cette semaine : les autres
      // semaines restent en mémoire (elles ne doivent jamais disparaître).
      bool dansLaSemaine(Edt seance) =>
          seance.dateSeance.isAfter(lundi.subtract(const Duration(days: 1))) &&
          seance.dateSeance.isBefore(dimanche.add(const Duration(days: 1)));

      _seances.removeWhere(dansLaSemaine);
      _seances.addAll(seancesSemaine.where(dansLaSemaine));

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors du chargement des séances de la semaine: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> chargerSeancesAujourdhui() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final aujourdhui = DateTime.now();

      final seancesAujourdhui = await _edtService.getSeancesByDate(aujourdhui);

      _seances.removeWhere((s) =>
      s.dateSeance.year == aujourdhui.year &&
          s.dateSeance.month == aujourdhui.month &&
          s.dateSeance.day == aujourdhui.day);

      _seances.addAll(seancesAujourdhui);
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Erreur lors du chargement des séances d\'aujourd\'hui: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== RÉINITIALISATION ==========
  void reset() {
    _seances.clear();
    _selectedClasse = null;
    _coursSelectionne = null;
    _initDate();
    notifyListeners();
  }

  void resetSeances() {
    _seances.clear();
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}