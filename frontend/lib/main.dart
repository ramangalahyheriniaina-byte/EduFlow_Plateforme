import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'Administrateur/core/navigation_view_model.dart';
import 'Administrateur/layout/main_layout.dart';
import 'Administrateur/pages/cours/view_models/cours_view_model.dart';
import 'Administrateur/pages/Dashboard/view_model/dashboard_view_model.dart';
import 'Administrateur/pages/edt/view_model/edt_view_model.dart';
import 'Administrateur/pages/messenger/view_model/messenger_view_model.dart';

import 'auth/services/bienvenue_service.dart';
import 'auth/view/forgot_password_view.dart';
import 'auth/view/login.dart';
import 'auth/view/register_view.dart';
import 'auth/view/welcome_view.dart';
import 'auth/view_model/login_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // La page de bienvenue n'est affichée qu'à la première visite
  final bienvenueDejaVue = await BienvenueService.dejaVue();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => NavigationViewModel()),
        ChangeNotifierProvider(create: (_) => CoursViewModel()),
        ChangeNotifierProvider(create: (_) => EdtViewModel()),
        ChangeNotifierProvider(create: (_) => DashboardViewModel()),
        ChangeNotifierProvider(create: (_) => LoginViewModel()),
        ChangeNotifierProvider(create: (_) => MessengerViewModel()),
      ],
      child: EduFlowApp(bienvenueDejaVue: bienvenueDejaVue),
    ),
  );
}

class EduFlowApp extends StatelessWidget {
  /// true : la page de bienvenue a déjà été vue -> on ouvre la connexion.
  final bool bienvenueDejaVue;

  const EduFlowApp({super.key, this.bienvenueDejaVue = false});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'EduFlow',
      // Première visite : bienvenue. Ensuite : directement la connexion.
      initialRoute: bienvenueDejaVue ? '/' : '/welcome',

      // Utilisation de onGenerateRoute pour gérer les paramètres
      onGenerateRoute: (settings) {
        // Route welcome
        if (settings.name == '/welcome') {
          return MaterialPageRoute(
            builder: (context) => const WelcomeView(),
          );
        }

        // Route login
        if (settings.name == '/') {
          return MaterialPageRoute(
            builder: (context) => const LoginScreen(),
          );
        }

        // Route création de compte
        if (settings.name == '/register') {
          return MaterialPageRoute(
            builder: (context) => const RegisterView(),
          );
        }

        // Route mot de passe oublié
        if (settings.name == '/forgot-password') {
          return MaterialPageRoute(
            builder: (context) => const ForgotPasswordView(),
          );
        }

        // Routes admin avec paramètres
        if (settings.name == '/admin' ||
            settings.name == '/prof/home' ||
            settings.name == '/etudiant/home') {

          // Récupérer les arguments passés
          final args = settings.arguments as Map<String, String>?;

          return MaterialPageRoute(
            builder: (context) => MainLayout(
              userId: args?['userId'] ?? '',
              userName: args?['userName'] ?? '',
              userRole: args?['role'],
            ),
          );
        }

        // Route par défaut
        return MaterialPageRoute(
          builder: (context) => const Scaffold(
            body: Center(
              child: Text('Route non trouvée'),
            ),
          ),
        );
      },

      // Garder routes pour la compatibilité
      routes: {
        '/welcome': (context) => const WelcomeView(),
        '/': (context) => const LoginScreen(),
      },
    );
  }
}