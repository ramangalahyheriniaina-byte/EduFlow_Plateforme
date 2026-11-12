import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:apk_web_eduflow/auth/view_model/login_view_model.dart';

class ForgotPasswordView extends StatefulWidget {
  const ForgotPasswordView({super.key});

  @override
  State<ForgotPasswordView> createState() => _ForgotPasswordViewState();
}

class _ForgotPasswordViewState extends State<ForgotPasswordView> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();

  static final RegExp _emailRegex = RegExp(r'^[\w.+\-]+@[\w\-]+\.[\w.\-]+$');

  int _etape = 0;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _demanderCode() async {
    final email = _emailController.text.trim();

    if (!_emailRegex.hasMatch(email)) {
      _erreur("Veuillez saisir une adresse email valide");
      return;
    }

    final vm = context.read<LoginViewModel>();
    final ok = await vm.forgotPassword(email: email);

    if (!mounted) return;

    if (!ok) {
      _erreur(vm.errorMessage ?? "Impossible d'envoyer le code");
      return;
    }

    setState(() => _etape = 1);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(vm.successMessage ?? 'Code envoyé'),
        backgroundColor: const Color(0xFF2D7A8F),
      ),
    );
  }

  Future<void> _reinitialiser() async {
    if (!_formKey.currentState!.validate()) return;

    if (_passwordController.text != _confirmationController.text) {
      _erreur('Les deux mots de passe ne correspondent pas');
      return;
    }

    final vm = context.read<LoginViewModel>();
    final ok = await vm.resetPassword(
      email: _emailController.text,
      code: _codeController.text,
      newPassword: _passwordController.text,
    );

    if (!mounted) return;

    if (!ok) {
      _erreur(vm.errorMessage ?? 'Réinitialisation impossible');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mot de passe réinitialisé'),
        content: Text(
          vm.successMessage ?? 'Vous pouvez maintenant vous connecter.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Se connecter'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
  }

  void _erreur(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LoginViewModel>();

    return Scaffold(
      backgroundColor: const Color(0xFF5B9BB0),
      body: Stack(
        children: [
          Positioned(left: -140, bottom: -140, child: _cercle(380, 0.12)),
          Positioned(top: -110, right: -110, child: _cercle(300, 0.10)),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Container(
                  width: 420,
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
                        Icon(
                          _etape == 0 ? Icons.lock_reset : Icons.mark_email_read_outlined,
                          color: Colors.white,
                          size: 44,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _etape == 0
                              ? "Mot de passe oublié"
                              : "Vérification du code",
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _etape == 0
                              ? "Saisissez l'email de votre compte : un code de vérification y sera envoyé."
                              : "Saisissez le code reçu par email, puis votre nouveau mot de passe.",
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (_etape == 0) ...[
                          _champEmail(),
                          const SizedBox(height: 26),
                          _bouton(
                            label: "ENVOYER LE CODE",
                            loading: vm.isLoading,
                            onPressed: _demanderCode,
                          ),
                        ] else ...[
                          _champ(
                            controller: _emailController,
                            icon: Icons.email_outlined,
                            hint: "Email du compte",
                            enabled: false,
                          ),
                          const SizedBox(height: 14),
                          _champ(
                            controller: _codeController,
                            icon: Icons.pin_outlined,
                            hint: "Code à 6 chiffres",
                            keyboardType: TextInputType.number,
                            validateur: (value) {
                              if (!RegExp(r'^\d{6}$')
                                  .hasMatch((value ?? '').trim())) {
                                return 'Le code doit contenir 6 chiffres';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          _champ(
                            controller: _passwordController,
                            icon: Icons.lock_outline,
                            hint: "Nouveau mot de passe",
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
                            obscure: _obscurePassword,
                            validateur: (value) {
                              if (value != _passwordController.text) {
                                return 'Les mots de passe ne correspondent pas';
                              }
                              return null;
                            },
                          ),
                          if (vm.devCode != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.orangeAccent),
                              ),
                              child: Text(
                                'Mode développement (SMTP non configuré) : code = ${vm.devCode}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 26),
                          _bouton(
                            label: "RÉINITIALISER LE MOT DE PASSE",
                            loading: vm.isLoading,
                            onPressed: _reinitialiser,
                          ),
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: vm.isLoading ? null : _demanderCode,
                            child: const Text(
                              "Renvoyer un code",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () {
                            if (Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            } else {
                              Navigator.pushNamedAndRemoveUntil(
                                context,
                                '/',
                                (route) => false,
                              );
                            }
                          },
                          child: const Text(
                            "Retour à la connexion",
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

  Widget _champEmail() {
    return _champ(
      controller: _emailController,
      icon: Icons.email_outlined,
      hint: "Email du compte",
      keyboardType: TextInputType.emailAddress,
      validateur: (value) {
        if (!_emailRegex.hasMatch((value ?? '').trim())) {
          return 'Adresse email invalide';
        }
        return null;
      },
    );
  }

  Widget _champ({
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    TextInputType? keyboardType,
    bool obscure = false,
    bool enabled = true,
    Widget? suffixIcon,
    String? Function(String?)? validateur,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscure,
      enabled: enabled,
      style: TextStyle(color: enabled ? Colors.white : Colors.white70),
      validator: validateur,
      decoration: InputDecoration(
        prefixIcon: Icon(icon, color: Colors.white),
        suffixIcon: suffixIcon,
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white70, fontSize: 13),
        errorStyle: const TextStyle(color: Colors.amberAccent),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Colors.white70),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Colors.white30),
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
      ),
    );
  }

  Widget _bouton({
    required String label,
    required bool loading,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      height: 44,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );
  }
}
