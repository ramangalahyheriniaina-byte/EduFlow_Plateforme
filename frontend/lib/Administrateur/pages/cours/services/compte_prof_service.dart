// Recherche des comptes « professeur » déjà inscrits (réservé à l'admin).
//
// Appelle GET /api/auth/users/search?q=...&role=prof du backend d'authentification.
// Sert, dans le formulaire « Ajouter un professeur », à retrouver
// automatiquement le nom et l'email saisis par le professeur à son inscription.
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../auth/services/auth_service.dart';
import '../../../../core/services/api_service.dart';

/// Un compte utilisateur trouvé par la recherche.
class CompteUtilisateur {
  final int id;
  final String nomComplet;
  final String email;
  final String? photo; // photo de profil du compte (data URL) ou null

  CompteUtilisateur({
    required this.id,
    required this.nomComplet,
    required this.email,
    this.photo,
  });

  factory CompteUtilisateur.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];
    return CompteUtilisateur(
      id: idValue is int ? idValue : int.tryParse('$idValue') ?? 0,
      nomComplet: (json['name'] ?? json['full_name'] ?? '').toString(),
      email: (json['email'] ?? '').toString().toLowerCase(),
      photo: (json['photo'] == null || json['photo'].toString().isEmpty)
          ? null
          : json['photo'].toString(),
    );
  }
}

class CompteProfService {
  /// Cherche les comptes « prof » dont le nom ou l'email contient [texte].
  /// Retourne une liste vide si [texte] fait moins de 2 caractères.
  Future<List<CompteUtilisateur>> rechercherProfs(String texte) async {
    final q = texte.trim();
    if (q.length < 2) return [];

    final token = ApiService().token;
    if (token == null || token.isEmpty) {
      throw Exception('Session expirée : reconnectez-vous.');
    }

    final uri = Uri.parse('${AuthService.baseUrl}/users/search').replace(
      queryParameters: {'q': q, 'role': 'prof'},
    );

    final response = await http.get(
      uri,
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    Map<String, dynamic> data = {};
    if (response.body.isNotEmpty) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) data = decoded;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data['message']?.toString() ??
            'Erreur de recherche (${response.statusCode})',
      );
    }

    final users = data['users'];
    if (users is! List) return [];

    return users
        .whereType<Map<String, dynamic>>()
        .map(CompteUtilisateur.fromJson)
        .toList();
  }
}