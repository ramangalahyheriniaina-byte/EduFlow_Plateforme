import 'package:flutter/material.dart';
import 'package:apk_web_eduflow/auth/widgets/login_form.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        color: const Color(0xFF5690A8), // Couleur de fond ajustée
        child: Stack(
          children: [
            // ========= FORME ORGANIQUE DROITE =========
            Positioned.fill(
              child: CustomPaint(
                painter: RightWavePainter(),
              ),
            ),

            // ========= ANNEAU BAS GAUCHE =========
            Positioned(
              left: -140,
              bottom: -140,
              child: Container(
                width: 420,
                height: 420,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF477B91), // Teinte plus foncée pour l'anneau
                    width: 34,
                  ),
                ),
              ),
            ),

            // ========= TEXTE EDUFLOW EN HAUT À GAUCHE =========
            const Positioned(
              top: 35,
              left: 40,
              child: Text(
                "EduFlow",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
            ),

            // ========= CONTENU CENTRAL =========
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ===== LOGO =====
                  Image.asset(
                    'assets/images/logo.png',
                    width: 90,
                    fit: BoxFit.contain,
                  ),

                  const SizedBox(height: 50),

                  // ===== FORM LOGIN =====
                  const SizedBox(
                    width: 300,
                    child: LoginForm(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ========= DESSIN DE LA VAGUE À DROITE =========
class RightWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF4C839A) // Couleur de la vague droite
      ..style = PaintingStyle.fill;

    final path = Path();
    // Point de départ en haut vers le milieu-droit
    path.moveTo(size.width * 0.50, 0);

    // Première courbe vers l'intérieur
    path.quadraticBezierTo(
      size.width * 0.56,
      size.height * 0.14,
      size.width * 0.76,
      size.height * 0.16,
    );

    // Deuxième courbe descendant vers le milieu
    path.quadraticBezierTo(
      size.width * 0.94,
      size.height * 0.18,
      size.width * 0.82,
      size.height * 0.42,
    );

    // Troisième courbe remontant légèrement vers le bord droit
    path.quadraticBezierTo(
      size.width * 0.72,
      size.height * 0.64,
      size.width,
      size.height * 0.68,
    );

    // Fermeture de la forme en haut à droite
    path.lineTo(size.width, 0);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
