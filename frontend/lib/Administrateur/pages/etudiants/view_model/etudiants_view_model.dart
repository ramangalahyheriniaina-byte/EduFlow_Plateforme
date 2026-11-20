// État de la page « Étudiants » de l'administrateur.
import 'package:flutter/foundation.dart';

import '../models/etudiant_model.dart';
import '../services/etudiants_service.dart';

class EtudiantsViewModel extends ChangeNotifier {
  final EtudiantsService _service = EtudiantsService();

  List<Etudiant> _tous = [];
  bool _chargement = false;
  String? _erreur;

  // Filtres
  String _recherche = '';
  int? _filtreClasse; // null : toutes les classes
  String _filtreStatut = 'actif'; // 'actif' | 'quitte' | 'tous'

  EtudiantsService get service => _service;
  List<Etudiant> get tous => _tous;
  bool get chargement => _chargement;
  String? get erreur => _erreur;
  String get recherche => _recherche;
  int? get filtreClasse => _filtreClasse;
  String get filtreStatut => _filtreStatut;

  int get nbActifs => _tous.where((e) => e.estActif).length;
  int get nbPartis => _tous.where((e) => !e.estActif).length;
  int get nbSansEmail => _tous.where((e) => e.estActif && !e.aUnEmail).length;
  int get nbSansClasse => _tous.where((e) => e.estActif && e.idClasse == null).length;

  String _sansAccents(String texte) {
    const accents = {
      'à': 'a', 'â': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i',
      'ô': 'o', 'ö': 'o',
      'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c',
    };
    return texte.toLowerCase().split('').map((c) => accents[c] ?? c).join();
  }

  /// Étudiants après application de la recherche et des filtres.
  List<Etudiant> get etudiants {
    final q = _sansAccents(_recherche.trim());

    return _tous.where((e) {
      if (_filtreStatut == 'actif' && !e.estActif) return false;
      if (_filtreStatut == 'quitte' && e.estActif) return false;
      if (_filtreClasse != null && e.idClasse != _filtreClasse) return false;
      if (q.isEmpty) return true;

      final texte = _sansAccents('${e.nomComplet} ${e.email ?? ''} ${e.filiere ?? ''}');
      return texte.contains(q);
    }).toList();
  }

  void rechercher(String texte) {
    _recherche = texte;
    notifyListeners();
  }

  void filtrerClasse(int? idClasse) {
    _filtreClasse = idClasse;
    notifyListeners();
  }

  void filtrerStatut(String statut) {
    _filtreStatut = statut;
    notifyListeners();
  }

  String _message(Object e) {
    var message = e.toString();
    final i = message.lastIndexOf('Exception: ');
    if (i != -1) message = message.substring(i + 'Exception: '.length);
    return message;
  }

  void _trier() {
    _tous.sort(
      (a, b) => _sansAccents(a.nomComplet).compareTo(_sansAccents(b.nomComplet)),
    );
  }

  Future<void> charger() async {
    _chargement = true;
    _erreur = null;
    notifyListeners();

    try {
      _tous = await _service.getEtudiants();
      _trier();
    } catch (e) {
      _erreur = _message(e);
    }

    _chargement = false;
    notifyListeners();
  }

  /// Ajoute un étudiant. Retourne null si tout s'est bien passé, sinon le message d'erreur.
  Future<String?> creer({
    required String nomComplet,
    String? email,
    String? filiere,
    int? idClasse,
  }) async {
    try {
      final cree = await _service.creer(
        nomComplet: nomComplet,
        email: email,
        filiere: filiere,
        idClasse: idClasse,
      );
      _tous.add(cree);
      _trier();
      notifyListeners();
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Modifie un étudiant (filière, classe, départ…). Retourne null si tout s'est bien passé.
  Future<String?> modifier(
    Etudiant etudiant, {
    required String nomComplet,
    String? email,
    String? filiere,
    int? idClasse,
    required String statut,
  }) async {
    try {
      final modifie = await _service.modifier(
        etudiant.idEtudiant,
        nomComplet: nomComplet,
        email: email,
        filiere: filiere,
        idClasse: idClasse,
        statut: statut,
      );
      final i = _tous.indexWhere((e) => e.idEtudiant == etudiant.idEtudiant);
      if (i != -1) _tous[i] = modifie;
      _trier();
      notifyListeners();
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Marque un étudiant comme parti, ou le réintègre.
  Future<String?> changerStatut(Etudiant etudiant, String statut) {
    return modifier(
      etudiant,
      nomComplet: etudiant.nomComplet,
      email: etudiant.email,
      filiere: etudiant.filiere,
      idClasse: etudiant.idClasse,
      statut: statut,
    );
  }

  Future<String?> supprimer(Etudiant etudiant) async {
    try {
      await _service.supprimer(etudiant.idEtudiant);
      _tous.removeWhere((e) => e.idEtudiant == etudiant.idEtudiant);
      notifyListeners();
      return null;
    } catch (e) {
      return _message(e);
    }
  }
}