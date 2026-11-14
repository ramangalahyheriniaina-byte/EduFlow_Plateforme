// Appels à l'API des notes de cours (FastAPI : /api/v1/notes-cours).
// Le jeton de connexion est ajouté automatiquement par ApiService : seul le
// professeur du cours peut lire et écrire ses notes.
import '../../../../core/services/api_service.dart';
import '../models/note_cours_model.dart';
import '../models/note_lecture_model.dart';

class NotesService {
  final ApiService _api = ApiService();

  /// Notes d'un cours, la plus récente d'abord.
  Future<List<NoteCours>> getNotesDuCours(int idCours) async {
    final response = await _api.get('/notes-cours/cours/$idCours');

    if (response is! List) {
      throw Exception('Format de réponse invalide (notes de cours)');
    }

    final notes = <NoteCours>[];
    for (final item in response) {
      if (item is Map) {
        notes.add(NoteCours.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return notes;
  }

  /// Crée la note du cours pour cette date, ou la remplace si elle existe.
  Future<NoteCours> enregistrer(NoteCours note) async {
    final response = await _api.put('/notes-cours/', note.toJson());
    return NoteCours.fromJson(Map<String, dynamic>.from(response));
  }

  Future<void> supprimer(int idNote) async {
    await _api.delete('/notes-cours/$idNote');
  }

  // ---------- Vue ADMINISTRATEUR (lecture seule, « fait » uniquement) ----------

  /// Nombre de notes et dernière note de chaque professeur.
  Future<List<ResumeNotesProf>> getResumeProfs() async {
    final response = await _api.get('/notes-cours/profs');
    if (response is! List) {
      throw Exception('Format de réponse invalide (résumé des notes)');
    }
    return response
        .whereType<Map>()
        .map((e) => ResumeNotesProf.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Notes « ce qui a été fait » d'un professeur, la plus récente d'abord.
  Future<List<NoteLecture>> getNotesDuProf(int idProf) async {
    final response = await _api.get('/notes-cours/prof/$idProf');
    if (response is! List) {
      throw Exception('Format de réponse invalide (notes du professeur)');
    }
    return response
        .whereType<Map>()
        .map((e) => NoteLecture.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}