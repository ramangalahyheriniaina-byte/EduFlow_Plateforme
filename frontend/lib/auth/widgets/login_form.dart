import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:apk_web_eduflow/auth/view_model/login_view_model.dart';

class LoginForm extends StatefulWidget {
  const LoginForm({super.key});

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  static final RegExp _emailRegex =
      RegExp(r'^[\w.+\-]+@[\w\-]+\.[\w.\-]+$');

  bool _obscurePassword = true;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _seConnecter() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (!_emailRegex.hasMatch(email)) {
      _afficherErreur('Veuillez saisir une adresse email valide');
      return;
    }

    if (password.isEmpty) {
      _afficherErreur('Veuillez saisir votre mot de passe');
      return;
    }

    final vm = context.read<LoginViewModel>();
    final ok = await vm.login(
      email: email,
      password: password,
      context: context,
    );

    if (!mounted) return;

    if (!ok) {
      _afficherErreur(vm.errorMessage ?? 'Connexion impossible');
    }
  }

  void _afficherErreur(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<LoginViewModel>().isLoading;

    return Column(
      children: [
        inputField(
          icon: Icons.email_outlined,
          hint: "Email",
          controller: emailController,
        ),

        const SizedBox(height: 15),

        inputField(
          icon: Icons.lock,
          hint: "Mot de passe",
          isPassword: true,
          controller: passwordController,
        ),

        const SizedBox(height: 20),

        // ===== BOUTON PRINCIPAL =====
        SizedBox(
          width: 280,
          height: 42,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF000000),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            onPressed: isLoading ? null : _seConnecter,
            child: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    "SE CONNECTER",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
          ),
        ),

        const SizedBox(height: 10),

        // ===== MOT DE PASSE OUBLIÉ =====
        SizedBox(
          width: 280,
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.pushNamed(context, '/forgot-password'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 24),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                "Mot de passe oublié ?",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 28),

        // ===== SECTION CRÉER UN COMPTE (AMÉLIORÉE) =====
        SizedBox(
          width: 280,
          child: Column(
            children: [
              const Text(
                "Pas encore de compte ?",
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: 280,
                height: 40,
                child: OutlinedButton(
                  onPressed: () => Navigator.pushNamed(context, '/register'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withOpacity(0.10),
                    side: const BorderSide(color: Colors.white54, width: 1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  child: const Text(
                    "Créer un compte",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget inputField({
    required IconData icon,
    required String hint,
    bool isPassword = false,
    required TextEditingController controller,
  }) {
    return SizedBox(
      width: 280,
      child: TextField(
        controller: controller,
        keyboardType: isPassword ? TextInputType.text : TextInputType.emailAddress,
        obscureText: isPassword ? _obscurePassword : false,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: Colors.white),
          suffixIcon: isPassword && controller.text.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off
                        : Icons.visibility,
                    color: Colors.white54,
                    size: 19,
                  ),
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                )
              : null,
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white70),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: Colors.white70),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: Colors.white),
          ),
        ),
      ),
    );
  }
}
