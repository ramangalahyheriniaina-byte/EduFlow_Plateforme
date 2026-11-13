import 'package:flutter/material.dart';

import 'package:apk_web_eduflow/Administrateur/layout/main_layout.dart';
import 'package:apk_web_eduflow/core/services/api_service.dart';

import '../models/login_response.dart';
import '../services/auth_service.dart';

class LoginViewModel extends ChangeNotifier {
  final AuthService _authService = AuthService();

  bool isLoading = false;
  String? errorMessage;
  String? successMessage;

  /// En développement (SMTP non configuré), le backend renvoie le code
  /// directement pour pouvoir tester le parcours sans email.
  String? devCode;

  LoginResponse? loginResponse;

  static const List<String> rolesDisponibles = ['admin', 'prof', 'etudiant'];

  Future<bool> login({
    required String email,
    required String password,
    required BuildContext context,
  }) async {
    _debutChargement();

    try {
      final response = await _authService.login(
        email: email.trim(),
        password: password,
      );

      loginResponse = response;
      _connecterUtilisateur(response, context);
      return true;
    } catch (e) {
      errorMessage = _messageErreur(e);
      print('Login error in ViewModel: $e');
      return false;
    } finally {
      _finChargement();
    }
  }

  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
    required String role,
    required BuildContext context,
  }) async {
    _debutChargement();

    try {
      final response = await _authService.register(
        fullName: fullName.trim(),
        email: email.trim(),
        password: password,
        role: role,
      );

      loginResponse = response;
      _connecterUtilisateur(response, context);
      return true;
    } catch (e) {
      errorMessage = _messageErreur(e);
      print('Register error in ViewModel: $e');
      return false;
    } finally {
      _finChargement();
    }
  }

  Future<bool> forgotPassword({required String email}) async {
    _debutChargement();

    try {
      final result = await _authService.forgotPassword(email: email.trim());
      successMessage = (result['message'] ?? 'Code envoyé.').toString();
      devCode = result['dev_code']?.toString();
      return true;
    } catch (e) {
      errorMessage = _messageErreur(e);
      return false;
    } finally {
      _finChargement();
    }
  }

  Future<bool> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    _debutChargement();

    try {
      final result = await _authService.resetPassword(
        email: email.trim(),
        code: code.trim(),
        newPassword: newPassword,
      );
      successMessage =
          (result['message'] ?? 'Mot de passe réinitialisé.').toString();
      devCode = null;
      return true;
    } catch (e) {
      errorMessage = _messageErreur(e);
      return false;
    } finally {
      _finChargement();
    }
  }

  void _connecterUtilisateur(LoginResponse response, BuildContext context) {
    if (response.token.isNotEmpty) {
      ApiService().setToken(response.token);
    }

    final user = response.user;
    final role = normaliserRole(user.role);
    final userName = user.name.isNotEmpty ? user.name : 'Utilisateur';

    if (!rolesDisponibles.contains(role)) {
      throw Exception('Rôle utilisateur inconnu: ${user.role}');
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => MainLayout(
          userId: user.id.toString(),
          userName: userName,
          userRole: role,
          userEmail: user.email,
          userPhoto: user.photo,
        ),
      ),
    );
  }

  String normaliserRole(String role) {
    switch (role.trim().toLowerCase()) {
      case 'admin':
        return 'admin';
      case 'prof':
      case 'teacher':
      case 'professeur':
        return 'prof';
      case 'etudiant':
      case 'étudiant':
      case 'student':
        return 'etudiant';
      default:
        return role.trim().toLowerCase();
    }
  }

  String _messageErreur(Object e) => e.toString().replaceFirst('Exception: ', '');

  void _debutChargement() {
    isLoading = true;
    errorMessage = null;
    successMessage = null;
    notifyListeners();
  }

  void _finChargement() {
    isLoading = false;
    notifyListeners();
  }

  void clearMessages() {
    errorMessage = null;
    successMessage = null;
    devCode = null;
    notifyListeners();
  }

  void logout() {
    loginResponse = null;
    errorMessage = null;
    successMessage = null;
    devCode = null;
    ApiService().clearToken();
    notifyListeners();
  }

  bool get isLoggedIn => loginResponse != null;

  String? get currentUserRole => loginResponse?.user.role;

  String? get currentUserName => loginResponse?.user.name;

  String? get currentUserToken => loginResponse?.token;
}