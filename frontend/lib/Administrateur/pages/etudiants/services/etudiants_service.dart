// Appels à l'API des étudiants (FastAPI : /api/v1/etudiants) et lecture du PDF
// par le service d'analyse (/ai/upload-etudiants).
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../../core/services/api_service.dart';
import '../../../services/ia_service.dart';
import '../models/etudiant_model.dart';

class EtudiantsService {
  final ApiService _api = ApiService();

  Future<List<Etudiant>> getEtudiants() async {
    final response = await _api.get('/etudiants/');
    if (response is! List) {
      throw Exception('Format de réponse invalide (étudiants)');
    }
    return response
        .whereType<Map>()
        .map((e) => Etudiant.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<Etudiant> creer({
    required String nomComplet,
    String? email,
    String? filiere,
    int? idClasse,
    String statut = 'actif',
  }) async {
    final response = await _api.post('/etudiants/', {
      'nom_complet': nomComplet,
      'email': email,
      'filiere': filiere,
      'id_classe': idClasse,
      'statut': statut,
    });
    return Etudiant.fromJson(Map<String, dynamic>.from(response));
  }

  /// Modifie un étudiant : on envoie tous les champs éditables
  /// (une valeur null efface le champ côté serveur).
  Future<Etudiant> modifier(
    int id, {
    required String nomComplet,
    String? email,
    String? filiere,
    int? idClasse,
    required String statut,
  }) async {
    final response = await _api.put('/etudiants/$id', {
      'nom_complet': nomComplet,
      'email': email,
      'filiere': filiere,
      'id_classe': idClasse,
      'statut': statut,
    });
    return Etudiant.fromJson(Map<String, dynamic>.from(response));
  }

  Future<void> supprimer(int id) async {
    await _api.delete('/etudiants/$id');
  }

  Future<List<HistoriqueEtudiant>> historique(int id) async {
    final response = await _api.get('/etudiants/$id/historique');
    if (response is! List) {
      throw Exception('Format de réponse invalide (historique)');
    }
    return response
        .whereType<Map>()
        .map((e) => HistoriqueEtudiant.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Importe la liste lue dans le PDF (mise à jour des étudiants connus, ajout des autres).
  Future<ResultatImport> importer(List<EtudiantAnalyse> etudiants) async {
    final response = await _api.post('/etudiants/import', {
      'etudiants': etudiants.map((e) => e.toJson()).toList(),
    });
    return ResultatImport.fromJson(Map<String, dynamic>.from(response));
  }

  /// Fiche de l'étudiant connecté (null si aucune fiche ne correspond à son email).
  Future<Etudiant?> maFiche() async {
    try {
      final response = await _api.get('/etudiants/moi');
      return Etudiant.fromJson(Map<String, dynamic>.from(response));
    } catch (e) {
      print('Fiche étudiant introuvable: $e');
      return null;
    }
  }

  /// Envoie le PDF au service d'analyse et retourne la liste lue (aperçu : rien n'est enregistré).
  Future<AnalyseEtudiants> analyserPdf(Uint8List pdfBytes) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${IAService.baseUrl}/upload-etudiants'),
    );
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        pdfBytes,
        filename: 'etudiants_${DateTime.now().millisecondsSinceEpoch}.pdf',
      ),
    );

    final streamed = await request.send().timeout(
          const Duration(seconds: IAService.timeoutSeconds),
        );
    final response = await http.Response.fromStream(streamed);

    Map<String, dynamic> data = {};
    try {
      final decode = json.decode(response.body);
      if (decode is Map<String, dynamic>) data = decode;
    } catch (_) {
      // corps non JSON
    }

    if (response.statusCode != 200) {
      throw Exception(data['error']?.toString() ?? 'Erreur d\'analyse (${response.statusCode})');
    }

    final liste = (data['etudiants'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EtudiantAnalyse.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.nomComplet.trim().isNotEmpty)
        .toList();

    return AnalyseEtudiants(mode: (data['mode'] ?? '').toString(), etudiants: liste);
  }
}