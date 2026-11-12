import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:apk_web_eduflow/auth/view_model/login_view_model.dart';

class RegisterView extends StatefulWidget {
  const RegisterView({super.key});

  @override
  State<RegisterView> createState() => _RegisterViewState();
}

class _RegisterViewState extends State<RegisterView> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();

  static final RegExp _emailRegex = RegExp(r'^[\w.+\-]+@[\w\-]+\.[\w.\-]+$');

  String _role = 'etudiant';
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;

  static const Map<String, String> _libellesRoles = {
    'etudiant': 'Étudiant',
    'prof': 'Professeur',
    'admin': 'Administrateur',
  };

  @override
  void dispose() {
    _nomController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _creerCompte() async {
    if (!_formKey.currentState!.validate()) return;

    if (_passwordController.text != _confirmationController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Les deux mots de passe ne correspondent pas'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final vm = context.read<LoginViewModel>();
    final ok = await vm.register(
      fullName: _nomController.text,
      email: _emailController.text,
      password: _passwordController.text,
      role: _role,
      context: context,
    );

    if (!mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(vm.errorMessage ?? 'Création du compte impossible'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _retourConnexion() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<LoginViewModel>().isLoading;

    return Scaffold(
      backgroundColor: const Color(0xFF5B9BB0),
      body: Stack(
        children: [
          Positioned(
            left: -140,
            bottom: -140,
            child: _cercle(380, 0.12),
          ),
          Positioned(
            top: -110,
            right: -110,
            child: _cercle(300, 0.10),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Container(
                  width: 440,
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.25)),
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          "Créer un compte",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Choisissez votre rôle et définissez votre propre mot de passe.",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                        const SizedBox(height: 26),
                        _champ(
                          controller: _nomController,
                          icon: Icons.person_outline,
                          hint: "Nom complet",
                          validateur: (value) {
                            if (value == null || value.trim().length < 3) {
                              return 'Entrez votre nom complet';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        _champ(
                          controller: _emailController,
                          icon: Icons.email_outlined,
                          hint: "Email",
                          keyboardType: TextInputType.emailAddress,
                          validateur: (value) {
                            final email = value?.trim() ?? '';
                            if (!_emailRegex.hasMatch(email)) {
                              return 'Adresse email invalide';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        _champ(
                          controller: _passwordController,
                          icon: Icons.lock_outline,
                          hint: "Mot de passe (8 caractères min.)",
                          obscure: _obscurePassword,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: Colors.white54,
                              size: 19,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                          validateur: (value) {
                            if ((value ?? '').length < 8) {
                              return 'Le mot de passe doit contenir au moins 8 caractères';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        _champ(
                          controller: _confirmationController,
                          icon: Icons.lock_outline,
                          hint: "Confirmer le mot de passe",
                          obscure: _obscureConfirmation,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmation
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: Colors.white54,
                              size: 19,
                            ),
                            onPressed: () => setState(
                              () => _obscureConfirmation = !_obscureConfirmation,
                            ),
                          ),
                          validateur: (value) {
                            if (value != _passwordController.text) {
                              return 'Les mots de passe ne correspondent pas';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        _selecteurRole(),
                        const SizedBox(height: 26),
                        SizedBox(
                          height: 44,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: isLoading ? null : _creerCompte,
                            child: isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text("CRÉER MON COMPTE"),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: isLoading ? null : _retourConnexion,
                          child: const Text(
                            "Déjà un compte ? Se connecter",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cercle(double taille, double opacite) {
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(opacite),
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _champ({
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    TextInputType? keyboardType,
    bool obscure = false,
    Widget? suffixIcon,
    String? Function(String?)? validateur,
  }) {
    final InputDecoration decoration = InputDecoration(
      prefixIcon: Icon(icon, color: Colors.white),
      suffixIcon: suffixIcon,
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white70, fontSize: 13),
      errorStyle: const TextStyle(color: Colors.amberAccent),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Colors.white70),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Colors.white),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Colors.amberAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Colors.amberAccent),
      ),
    );

    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscure,
      style: const TextStyle(color: Colors.white),
      validator: validateur,
      decoration: decoration,
    );
  }

  Widget _selecteurRole() {
    return InputDecorator(
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.badge_outlined, color: Colors.white),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Colors.white70),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Colors.white70),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _role,
          isExpanded: true,
          dropdownColor: const Color(0xFF3F7D93),
          icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
          style: const TextStyle(color: Colors.white, fontSize: 14),
          items: LoginViewModel.rolesDisponibles
              .map(
                (role) => DropdownMenuItem<String>(
                  value: role,
                  child: Text(
                    _libellesRoles[role] ?? role,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) setState(() => _role = value);
          },
        ),
      ),
    );
  }
}
