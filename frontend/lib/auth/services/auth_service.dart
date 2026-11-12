import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/login_response.dart';

class AuthService {
  /// URL du backend d'authentification.
  /// Surchargeable au build :
  /// flutter run --dart-define=AUTH_BASE_URL=http://192.168.1.20:3000/api/auth
  static const String baseUrl = String.fromEnvironment(
    'AUTH_BASE_URL',
    defaultValue: 'http://localhost:3000/api/auth',
  );

  Future<LoginResponse> login({
    required String email,
    required String password,
  }) async {
    final data = await _post('/login', {
      'email': email,
      'password': password,
    });

    return LoginResponse.fromJson(data);
  }

  Future<LoginResponse> register({
    required String fullName,
    required String email,
    required String password,
    required String role,
  }) async {
    final data = await _post('/register', {
      'full_name': fullName,
      'email': email,
      'password': password,
      'role': role,
    });

    return LoginResponse.fromJson(data);
  }

  /// Demande l'envoi d'un code de réinitialisation sur l'email du compte.
  Future<Map<String, dynamic>> forgotPassword({required String email}) {
    return _post('/forgot-password', {'email': email});
  }

  /// Vérifie le code reçu par email et remplace le mot de passe.
  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _post('/reset-password', {
      'email': email,
      'code': code,
      'new_password': newPassword,
    });
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl$path'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      Map<String, dynamic> data = {};
      if (response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return data;
      }

      throw Exception(
        data['message']?.toString() ?? 'Erreur serveur (${response.statusCode})',
      );
    } catch (e) {
      final message = e.toString().replaceFirst('Exception: ', '');
      print('Auth error on $path: $message');
      throw Exception(message);
    }
  }
}
