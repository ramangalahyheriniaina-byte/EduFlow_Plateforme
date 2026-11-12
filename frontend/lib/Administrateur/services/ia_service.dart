// lib/Administrateur/services/ia_service.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../pages/cours/models/matiere_ia_model.dart';

class IAService {
  /// URL du service d'analyse IA.
  /// Surchargeable au build, par exemple :
  /// flutter run --dart-define=IA_BASE_URL=http://192.168.1.20:5000
  static const String baseUrl = String.fromEnvironment(
    'IA_BASE_URL',
    defaultValue: 'http://localhost:5000',
  );

  // Timeout plus long pour l'analyse PDF (un PDF complet peut contenir
  // plusieurs dizaines de blocs analysés par Gemini).
  static const int timeoutSeconds = int.fromEnvironment(
    'IA_TIMEOUT_SECONDS',
    defaultValue: 180,
  );

  /// Vérifie si le serveur IA est accessible
  Future<bool> checkHealth() async {
    try {
      print('Vérification santé serveur IA...');

      final response = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 5));

      final ok = response.statusCode == 200;
      print(ok ? 'Serveur IA accessible' : 'Serveur IA: code ${response.statusCode}');
      return ok;
    } catch (e) {
      print('Serveur IA inaccessible: $e');
      return false;
    }
  }

  /// Envoie le PDF à l'IA et récupère les matières filtrées par niveau.
  Future<List<MatiereIA>> analyserPdf(Uint8List pdfBytes) async {
    try {
      print('Envoi du PDF à l\'IA (${pdfBytes.length} octets)...');

      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/upload'));

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          pdfBytes,
          filename: 'programme_${DateTime.now().millisecondsSinceEpoch}.pdf',
        ),
      );

      final streamedResponse = await request
          .send()
          .timeout(Duration(seconds: timeoutSeconds));

      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final dynamic jsonData = json.decode(response.body);

        if (jsonData is List) {
          final matieres = jsonData
              .whereType<Map>()
              .map((item) => MatiereIA.fromJson(Map<String, dynamic>.from(item)))
              .where((matiere) => matiere.nomMatiere.isNotEmpty)
              .toList();

          print('IA a retourné ${matieres.length} matière(s)');
          for (var i = 0; i < matieres.length && i < 3; i++) {
            final matiere = matieres[i];
            print(
              '   - [${matiere.niveau}] ${matiere.nomMatiere}: '
              '${matiere.heureTotale}h',
            );
          }

          return matieres;
        }

        print('Format de réponse inattendu: ${jsonData.runtimeType}');
        throw Exception('Format de réponse invalide');
      }

      final errorBody = response.body;
      print('Erreur IA ${response.statusCode}: $errorBody');

      String? messageServeur;
      try {
        final errorJson = json.decode(errorBody);
        if (errorJson is Map && errorJson['error'] != null) {
          messageServeur = errorJson['error'].toString();
        }
      } catch (_) {
        // Corps non JSON : on garde le message générique.
      }

      throw Exception(messageServeur ?? 'Erreur IA: ${response.statusCode}');
    } catch (e) {
      print('Erreur communication IA: $e');
      rethrow;
    }
  }

  /// Version debug qui retourne plus d'informations
  Future<Map<String, dynamic>> analyserPdfDebug(Uint8List pdfBytes) async {
    try {
      print('[DEBUG] Envoi du PDF à l\'IA...');

      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/debug'));
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          pdfBytes,
          filename: 'debug_${DateTime.now().millisecondsSinceEpoch}.pdf',
        ),
      );

      final streamedResponse = await request
          .send()
          .timeout(Duration(seconds: timeoutSeconds));

      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final dynamic jsonData = json.decode(response.body);
        print('[DEBUG] Réponse IA reçue');

        if (jsonData is Map) {
          return Map<String, dynamic>.from(jsonData);
        } else if (jsonData is List) {
          return {
            'matieres': jsonData,
            'count': jsonData.length,
          };
        } else {
          return {'data': jsonData};
        }
      }

      throw Exception('Erreur IA: ${response.statusCode}');
    } catch (e) {
      print('Erreur debug IA: $e');
      rethrow;
    }
  }

  /// Méthode utilitaire pour tester la connexion
  Future<Map<String, dynamic>> testConnexion() async {
    try {
      final health = await checkHealth();

      return {
        'status': health ? 'ok' : 'error',
        'message': health ? 'Connecté au serveur IA' : 'Serveur IA injoignable',
        'url': baseUrl,
      };
    } catch (e) {
      return {
        'status': 'error',
        'message': 'Erreur: $e',
        'url': baseUrl,
      };
    }
  }
}
