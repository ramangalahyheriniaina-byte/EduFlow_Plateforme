// Appels à l'API des notes de cours (FastAPI : /api/v1/notes-cours).
// Le jeton de connexion est ajouté automatiquement par ApiService : seul le
// professeur du cours peut lire et écrire ses notes.
import '../../../../core/services/api_service.dart';
import '../models/note_cours_model.dart';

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
}