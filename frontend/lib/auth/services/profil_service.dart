// Profil du compte connecté : photo de profil (enregistrer / supprimer) et
// photos des professeurs (pour l'affichage dans la liste de l'administrateur).
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/services/api_service.dart';
import 'auth_service.dart';

class ProfilService {
  Map<String, String> _entetes() {
    final token = ApiService().token;
    if (token == null || token.isEmpty) {
      throw Exception('Session expirée : reconnectez-vous.');
    }
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  /// Lit la réponse JSON ; lève une exception avec le message du serveur en cas d'erreur.
  Map<String, dynamic> _lire(http.Response reponse) {
    Map<String, dynamic> data = {};
    if (reponse.body.isNotEmpty) {
      try {
        final decode = jsonDecode(reponse.body);
        if (decode is Map<String, dynamic>) data = decode;
      } catch (_) {
        // corps non JSON
      }
    }

    if (reponse.statusCode < 200 || reponse.statusCode >= 300) {
      throw Exception(
        data['message']?.toString() ?? 'Erreur serveur (${reponse.statusCode})',
      );
    }
    return data;
  }

  /// Enregistre la photo (JPEG) et retourne la photo au format « data URL ».
  Future<String> enregistrerPhoto(Uint8List jpeg) async {
    final photo = 'data:image/jpeg;base64,${base64Encode(jpeg)}';

    final reponse = await http.put(
      Uri.parse('${AuthService.baseUrl}/me/photo'),
      headers: _entetes(),
      body: jsonEncode({'photo': photo}),
    );
    _lire(reponse);
    return photo;
  }

  /// Supprime la photo du compte connecté.
  Future<void> supprimerPhoto() async {
    final reponse = await http.delete(
      Uri.parse('${AuthService.baseUrl}/me/photo'),
      headers: _entetes(),
    );
    _lire(reponse);
  }

  /// (Administrateur) Photos des comptes professeur, indexées par email.
  Future<Map<String, String>> photosParEmail(Iterable<String> emails) async {
    final liste = emails.map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty).toSet();
    if (liste.isEmpty) return {};

    final uri = Uri.parse('${AuthService.baseUrl}/users/photos').replace(
      queryParameters: {'emails': liste.join(',')},
    );
    final reponse = await http.get(uri, headers: _entetes());
    final data = _lire(reponse);

    final photos = data['photos'];
    if (photos is! Map) return {};

    final Map<String, String> resultat = {};
    photos.forEach((cle, valeur) {
      if (valeur is String && valeur.isNotEmpty) {
        resultat[cle.toString().toLowerCase()] = valeur;
      }
    });
    return resultat;
  }
}