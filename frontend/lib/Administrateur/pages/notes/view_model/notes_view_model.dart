// État de la page « Notes de cours » du professeur.
import 'package:flutter/foundation.dart';

import '../models/note_cours_model.dart';
import '../services/notes_service.dart';

class NotesViewModel extends ChangeNotifier {
  final NotesService _service = NotesService();

  List<NoteCours> _notes = [];
  bool _chargement = false;
  bool _enregistrement = false;
  String? _erreur;

  List<NoteCours> get notes => _notes;
  bool get chargement => _chargement;
  bool get enregistrement => _enregistrement;
  String? get erreur => _erreur;

  /// Note écrite pour cette date (null s'il n'y en a pas).
  NoteCours? noteDu(DateTime date) {
    for (final n in _notes) {
      if (n.dateNote.year == date.year &&
          n.dateNote.month == date.month &&
          n.dateNote.day == date.day) {
        return n;
      }
    }
    return null;
  }

  /// Le « à prévoir » de la note la plus récente qui en contient un :
  /// le prochain sujet à traiter.
  NoteCours? get prochainSujet {
    for (final n in _notes) {
      if (n.aDuAVenir) return n;
    }
    return null;
  }

  String _message(Object e) {
    var message = e.toString();
    final i = message.lastIndexOf('Exception: ');
    if (i != -1) message = message.substring(i + 'Exception: '.length);
    return message;
  }

  Future<void> charger(int idCours) async {
    _chargement = true;
    _erreur = null;
    _notes = [];
    notifyListeners();

    try {
      _notes = await _service.getNotesDuCours(idCours);
    } catch (e) {
      _erreur = _message(e);
    }

    _chargement = false;
    notifyListeners();
  }

  /// Enregistre la note (création ou remplacement pour cette date).
  /// Retourne null si tout s'est bien passé, sinon le message d'erreur.
  Future<String?> enregistrer({
    required int idCours,
    required DateTime date,
    String? fait,
    String? aVenir,
  }) async {
    _enregistrement = true;
    notifyListeners();

    try {
      final sauvee = await _service.enregistrer(
        NoteCours(idCours: idCours, dateNote: date, fait: fait, aVenir: aVenir),
      );

      _notes.removeWhere((n) => n.idNote == sauvee.idNote);
      _notes.add(sauvee);
      _notes.sort((a, b) => b.dateNote.compareTo(a.dateNote));

      _enregistrement = false;
      notifyListeners();
      return null;
    } catch (e) {
      _enregistrement = false;
      notifyListeners();
      return _message(e);
    }
  }

  Future<String?> supprimer(NoteCours note) async {
    if (note.idNote == null) return 'Note invalide';

    try {
      await _service.supprimer(note.idNote!);
      _notes.removeWhere((n) => n.idNote == note.idNote);
      notifyListeners();
      return null;
    } catch (e) {
      return _message(e);
    }
  }
}