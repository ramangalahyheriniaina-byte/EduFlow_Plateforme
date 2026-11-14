// État de la page « Notes des profs » de l'administrateur (lecture seule).
import 'package:flutter/foundation.dart';

import '../models/note_lecture_model.dart';
import '../services/notes_service.dart';

class NotesProfsViewModel extends ChangeNotifier {
  final NotesService _service = NotesService();

  Map<int, ResumeNotesProf> _resume = {};
  List<NoteLecture> _notes = [];
  bool _chargementResume = false;
  bool _chargementNotes = false;
  String? _erreur;
  int? _profCourant;

  Map<int, ResumeNotesProf> get resume => _resume;
  List<NoteLecture> get notes => _notes;
  bool get chargementResume => _chargementResume;
  bool get chargementNotes => _chargementNotes;
  String? get erreur => _erreur;

  String _message(Object e) {
    var message = e.toString();
    final i = message.lastIndexOf('Exception: ');
    if (i != -1) message = message.substring(i + 'Exception: '.length);
    return message;
  }

  /// Nombre de notes et dernière note de chaque professeur.
  Future<void> chargerResume() async {
    _chargementResume = true;
    _erreur = null;
    notifyListeners();

    try {
      final liste = await _service.getResumeProfs();
      _resume = {for (final r in liste) r.idProf: r};
    } catch (e) {
      _erreur = _message(e);
    }

    _chargementResume = false;
    notifyListeners();
  }

  /// Notes (« ce qui a été fait ») d'un professeur.
  Future<void> chargerNotes(int idProf) async {
    _profCourant = idProf;
    _chargementNotes = true;
    _erreur = null;
    _notes = [];
    notifyListeners();

    try {
      final notes = await _service.getNotesDuProf(idProf);
      // On ignore la réponse si l'administrateur a cliqué sur un autre professeur entre-temps
      if (_profCourant != idProf) return;
      _notes = notes;
    } catch (e) {
      if (_profCourant != idProf) return;
      _erreur = _message(e);
    }

    _chargementNotes = false;
    notifyListeners();
  }

  void oublierProf() {
    _profCourant = null;
    _notes = [];
    _erreur = null;
    notifyListeners();
  }
}