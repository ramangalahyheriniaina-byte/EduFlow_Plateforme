import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/navigation_view_model.dart';
import '../app/routes.dart';

import '../pages/cours/view/cours_init_view.dart';
import '../pages/cours/view/cours_list_view.dart';
import '../pages/cours/view/upload_pdf.dart';
import '../pages/edt/view/edt_view.dart';
import '../pages/Dashboard/view/dashboard_view.dart';
import '../pages/prof/view/prof_mes_cours_view.dart';
import '../pages/notes/view/notes_cours_view.dart';
import '../pages/notes/view/notes_profs_view.dart';
import '../pages/etudiants/view/etudiants_view.dart';
import '../pages/etudiants/services/etudiants_service.dart';
import '../pages/messenger/view/messenger_view.dart';
import '../pages/messenger/view_model/messenger_view_model.dart';

import '../pages/cours/view_models/cours_view_model.dart';
import '../pages/edt/view_model/edt_view_model.dart';
import '../pages/Dashboard/view_model/dashboard_view_model.dart';
import '../../auth/view/login.dart';
import '../../auth/view_model/login_view_model.dart';
import '../../auth/view/photo_profil_dialog.dart';
import '../../core/widgets/avatar_utilisateur.dart';

class MainLayout extends StatefulWidget {
  final String userId;
  final String userName;
  final String? userRole;

  /// Email du compte connecté : sert à relier un professeur à sa fiche
  /// (planning et cours) dans la page « Mes cours ».
  final String userEmail;

  /// Photo de profil du compte (data URL) ou null.
  final String? userPhoto;

  const MainLayout({
    super.key,
    required this.userId,
    required this.userName,
    this.userRole,
    this.userEmail = '',
    this.userPhoto,
  });

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  String? _anneeEnCours;
  bool _isLoading = true;
  bool _needsInitialization = false;
  bool _needsUpload = false;
  bool _isCheckingSetup = true;

  // Seuils de largeur de la mise en page adaptative
  static const double _largeurGrand = 1180; // barre latérale complète
  static const double _largeurMoyen = 760; // barre compacte ; en dessous : tiroir

  /// Photo de profil affichée (mise à jour quand l'utilisateur la change)
  String? _photo;

  /// Classe de l'étudiant connecté (d'après sa fiche) : son emploi du temps
  /// s'affiche directement.
  int? _classeEtudiantId;

  /// Seul l'administrateur configure et modifie. Étudiants et professeurs
  /// consultent uniquement.
  bool get _isAdmin => widget.userRole == 'admin';
  bool get _isProf => widget.userRole == 'prof';

  @override
  void initState() {
    super.initState();
    _photo = widget.userPhoto;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkSetupStatus();
      // Messenger (tous les rôles) : démarre le rafraîchissement des messages,
      // ce qui alimente la pastille « non lus » du menu.
      if (widget.userEmail.isNotEmpty) {
        context.read<MessengerViewModel>().demarrer(
              email: widget.userEmail,
              nom: widget.userName,
            );
      }
    });
  }

  /// Ouvre la fenêtre « Ma photo de profil » (importer / caméra / supprimer).
  Future<void> _modifierPhoto() async {
    final resultat = await showDialog<ResultatPhoto>(
      context: context,
      builder: (_) => PhotoProfilDialog(
        nom: widget.userName,
        photoActuelle: _photo,
      ),
    );

    if (resultat != null && mounted) {
      setState(() => _photo = resultat.photo);
    }
  }

  // Force la mise à jour de la navigation
  void _forceNavigationRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  // Vérification intelligente du setup
  Future<void> _checkSetupStatus() async {
    final coursVM = context.read<CoursViewModel>();

    // ÉTUDIANT / PROF : pas d'assistant de configuration. On charge les
    // données et on ouvre directement l'emploi du temps (consultation).
    if (!_isAdmin) {
      final navVM = context.read<NavigationViewModel>();
      try {
        await coursVM.loadInitialData();
      } catch (e) {
        print('Erreur chargement données (consultation): $e');
      }
      // Étudiant : sa fiche (retrouvée par son email) donne sa classe
      int? classeEtudiant;
      if (widget.userRole == 'etudiant') {
        final fiche = await EtudiantsService().maFiche();
        classeEtudiant = fiche?.idClasse;
      }
      if (!mounted) return;

      navVM.setCurrentRoute(Routes.programme);
      setState(() {
        _classeEtudiantId = classeEtudiant;
        _anneeEnCours = coursVM.anneeScolaire?.displayName;
        _needsInitialization = false;
        _needsUpload = false;
        _isLoading = false;
        _isCheckingSetup = false;
      });
      return;
    }

    try {
      coursVM.resetSetupCheck();
      final needsSetup = await coursVM.checkIfSetupNeeded();

      if (!mounted) return;

      if (needsSetup) {
        setState(() {
          _needsInitialization = true;
          _needsUpload = false;
          _anneeEnCours = null;
          _isLoading = false;
          _isCheckingSetup = false;
        });
        print('Système non configuré, redirection vers initialisation');
      } else {
        if (!coursVM.isInitialized) {
          await coursVM.loadInitialData();
        }

        if (!mounted) return;

        setState(() {
          _anneeEnCours = coursVM.anneeScolaire?.displayName;
          _needsInitialization = false;
          _needsUpload = false;
          _isLoading = false;
          _isCheckingSetup = false;
        });

        _forceNavigationRefresh();
        print('Système déjà configuré, affichage du dashboard');
      }
    } catch (e) {
      print('Erreur vérification setup: $e');
      if (!mounted) return;

      setState(() {
        _needsInitialization = true;
        _isLoading = false;
        _isCheckingSetup = false;
      });
    }
  }

  void _onInitializationComplete() {
    setState(() {
      _needsInitialization = false;
      _needsUpload = true;
    });
    _forceNavigationRefresh();
  }

  void _onUploadComplete() {
    final coursVM = context.read<CoursViewModel>();
    final navVM = context.read<NavigationViewModel>(); // AJOUT

    setState(() {
      _needsUpload = false;
      _anneeEnCours = coursVM.anneeScolaire?.displayName;
    });

    // FORCER LA NAVIGATION VERS LA LISTE DES COURS
    navVM.setCurrentRoute(Routes.cours);

    _forceNavigationRefresh();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Configuration terminée avec succès!'),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _showLogoutDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('Se déconnecter', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _performLogout();
    }
  }

  void _performLogout() {
    final coursVM = context.read<CoursViewModel>();
    coursVM.reset();
    coursVM.resetSetupCheck();
    context.read<MessengerViewModel>().arreter();
    context.read<LoginViewModel>().logout();

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
          (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Écran de chargement
    if (_isLoading || _isCheckingSetup) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF629EB9)),
              ),
              const SizedBox(height: 24),
              Text(
                _isCheckingSetup ? 'Vérification de la configuration...' : 'Chargement...',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final navVM = context.watch<NavigationViewModel>();
    final coursVM = context.watch<CoursViewModel>();
    final edtVM = context.watch<EdtViewModel>();
    final dashboardVM = context.watch<DashboardViewModel>();

    // Mise à jour des données
    dashboardVM.updateSeancesList(edtVM.seances);
    dashboardVM.updateCoursList(coursVM.cours);

    // Mise à jour des flags de navigation
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (edtVM.seances.isNotEmpty) {
        navVM.markEdtExists(true);
      }
      if (coursVM.cours.isNotEmpty) {
        navVM.markCoursExists(true);
      }
    });

    // ========== SOLUTION : DÉTERMINATION DU CONTENU À AFFICHER ==========
    Widget content;
    String titrePage = 'EduFlow'; // affiché dans la barre du haut sur petit écran

    if (_needsInitialization) {
      print('📋 Affichage: Initialisation');
      titrePage = 'Configuration';
      content = CoursInitView(onComplete: _onInitializationComplete);
    } else if (_needsUpload) {
      print(' Affichage: Upload PDF');
      titrePage = 'Programme';
      content = UploadProgrammeView(onComplete: _onUploadComplete);
    } else {
      print(' Navigation normale - Route: ${navVM.currentRoute}');

      // Pages autorisées selon le rôle (l'admin a accès à tout).
      String route = navVM.currentRoute;
      if (!_isAdmin) {
        final autorisees = _isProf
            ? [Routes.programme, Routes.mesCours, Routes.notesCours, Routes.messenger]
            : [Routes.programme, Routes.messenger];
        if (!autorisees.contains(route)) route = Routes.programme;
      }
      titrePage = _titrePage(route);

      switch (route) {
        case Routes.programme:
          // Admin : création/modification. Étudiant et prof : lecture seule.
          content = EdtView(
            readOnly: !_isAdmin,
            classeParDefautId: _classeEtudiantId,
          );
          break;
        case Routes.etudiants:
          // Réservé à l'administrateur (les autres rôles sont ramenés à l'emploi du temps)
          content = const EtudiantsView();
          break;
        case Routes.notesProfs:
          // Réservé à l'administrateur (les autres rôles sont ramenés à l'emploi du temps)
          content = const NotesProfsView();
          break;
        case Routes.messenger:
          // Tous les rôles : admin et professeur créent des groupes, l'étudiant les rejoint
          content = MessengerView(
            userEmail: widget.userEmail,
            userName: widget.userName,
            peutCreer: _isAdmin || _isProf,
          );
          break;
        case Routes.notesCours:
          content = NotesCoursView(
            userName: widget.userName,
            userEmail: widget.userEmail,
          );
          break;
        case Routes.mesCours:
          content = ProfMesCoursView(
            userName: widget.userName,
            userEmail: widget.userEmail,
            userPhoto: _photo,
          );
          break;
        case Routes.dashboard:
          content = const DashboardView();
          break;
        case Routes.cours:
        // SOLUTION SIMPLE : TOUJOURS ALLER VERS LISTE VIEW
          print(' Navigation vers CoursListView');
          content = const CoursListView();
          break;
        default:
          content = const DashboardView();
      }
    }

    // Le Messenger s'adapte seul (téléphone compris) : pas de largeur minimale forcée.
    final contenu = (!_needsInitialization && !_needsUpload && navVM.currentRoute == Routes.messenger)
        ? content
        : _ContenuAdaptatif(child: content);

    // Mise en page ADAPTATIVE :
    //  - grand écran  : barre latérale complète ;
    //  - écran moyen  : barre compacte (icônes seules, infobulles) ;
    //  - petit écran  : menu dans un tiroir (bouton ☰ en haut à gauche).
    return LayoutBuilder(
      builder: (context, contraintes) {
        final largeur = contraintes.maxWidth;

        Widget barre({required bool compact, bool dansDrawer = false}) {
          return SidebarWithYear(
            compact: compact,
            dansDrawer: dansDrawer,
            anneeEnCours: _anneeEnCours,
            userName: widget.userName,
            userId: widget.userId,
            userRole: widget.userRole,
            userPhoto: _photo,
            onEditPhoto: _modifierPhoto,
            onLogout: () => _showLogoutDialog(context),
            needsInitialization: _needsInitialization || _needsUpload,
          );
        }

        if (largeur >= _largeurGrand) {
          return Scaffold(
            body: Row(
              children: [
                barre(compact: false),
                Expanded(child: contenu),
              ],
            ),
          );
        }

        if (largeur >= _largeurMoyen) {
          return Scaffold(
            body: Row(
              children: [
                barre(compact: true),
                Expanded(child: contenu),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(titrePage),
            backgroundColor: const Color(0xFF4F8CA8),
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          drawer: Drawer(
            width: 300,
            backgroundColor: const Color(0xFF4F8CA8),
            child: barre(compact: false, dansDrawer: true),
          ),
          body: contenu,
        );
      },
    );
  }

  /// Titre de la page courante (barre du haut sur petit écran).
  String _titrePage(String route) {
    switch (route) {
      case Routes.cours:
        return 'Cours';
      case Routes.programme:
        return 'Emploi du temps';
      case Routes.etudiants:
        return 'Étudiants';
      case Routes.notesProfs:
        return 'Notes des profs';
      case Routes.messenger:
        return 'Messenger';
      case Routes.notesCours:
        return 'Notes de cours';
      case Routes.mesCours:
        return 'Mes cours';
      case Routes.dashboard:
        return 'Dashboard';
      default:
        return 'EduFlow';
    }
  }
}

/// Garantit une largeur minimale au contenu : en dessous, la page défile
/// horizontalement au lieu d'être écrasée (textes qui se chevauchent,
/// bandes de débordement jaune et noir).
class _ContenuAdaptatif extends StatelessWidget {
  final Widget child;

  static const double largeurMin = 860;

  const _ContenuAdaptatif({required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, contraintes) {
        if (contraintes.maxWidth >= largeurMin) return child;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: largeurMin,
            height: contraintes.hasBoundedHeight ? contraintes.maxHeight : null,
            child: child,
          ),
        );
      },
    );
  }
}

class SidebarWithYear extends StatelessWidget {
  final String? anneeEnCours;
  final String userName;
  final String userId;
  final String? userRole;
  final String? userPhoto;
  final VoidCallback onEditPhoto;
  final VoidCallback onLogout;
  final bool needsInitialization;

  /// true : barre étroite (icônes seules, infobulles) pour les écrans moyens.
  final bool compact;

  /// true : barre affichée dans le tiroir (petit écran) ; il se referme
  /// après chaque choix du menu.
  final bool dansDrawer;

  const SidebarWithYear({
    super.key,
    this.anneeEnCours,
    required this.userName,
    required this.userId,
    this.userRole,
    this.userPhoto,
    required this.onEditPhoto,
    required this.onLogout,
    this.needsInitialization = false,
    this.compact = false,
    this.dansDrawer = false,
  });

  String get _libelleRole {
    switch (userRole) {
      case 'admin':
        return 'Administrateur';
      case 'prof':
        return 'Professeur';
      case 'etudiant':
        return 'Étudiant';
      default:
        return 'Utilisateur';
    }
  }

  @override
  Widget build(BuildContext context) {
    final navVM = context.watch<NavigationViewModel>();
    final coursVM = context.watch<CoursViewModel>();

    return Container(
      width: dansDrawer ? null : (compact ? 84.0 : 280.0),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF4F8CA8),
            Color(0xFF629EB9),
            Color(0xFF76B0C8),
          ],
        ),
      ),
      child: SafeArea(
        // En-tête (profil) et pied (statut + déconnexion) sont FIXES ;
        // seul le MENU défile quand l'écran est trop court.
        child: LayoutBuilder(
          builder: (context, contraintes) {
            // En-tête (profil) et pied (statut + déconnexion) restent FIXES ;
            // seul le menu défile. Dernier recours : si l'écran est vraiment
            // trop court pour afficher en-tête + pied + un bout de menu,
            // toute la barre défile (sinon le menu serait inaccessible).
            final hauteur = contraintes.maxHeight;
            final hauteurFixe = compact ? 225.0 : 470.0; // en-tête + pied
            const hauteurMiniMenu = 120.0;
            final toutDefile = hauteur < hauteurFixe + hauteurMiniMenu;

            final entete = compact ? _enteteCompact(context) : _enteteComplet(context);
            final pied = compact ? _piedCompact(context, navVM) : _piedComplet(context, navVM);

            final separateur = Container(
              margin: EdgeInsets.symmetric(horizontal: compact ? 12 : 20),
              height: 1,
              color: Colors.white.withOpacity(0.1),
            );

            final menu = Padding(
              // Pas de marge à droite : l'onglet actif doit toucher le
              // bord de la barre pour « fusionner » avec la page.
              padding: EdgeInsets.only(left: compact ? 8 : 14),
              child: Column(
                children: _menuItems(context, navVM, coursVM),
              ),
            );

            if (toutDefile) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: contraintes.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        entete,
                        separateur,
                        SizedBox(height: compact ? 12 : 20),
                        menu,
                        const Spacer(),
                        pied,
                      ],
                    ),
                  ),
                ),
              );
            }

            return Column(
              children: [
                // ---- FIXE : profil ----
                entete,
                separateur,

                // ---- DÉFILANT : menu ----
                Expanded(
                  child: SingleChildScrollView(
                    // Marge haut/bas : laisse la place aux coins concaves de
                    // l'onglet actif (sinon ils sont coupés par le défilement).
                    padding: EdgeInsets.symmetric(vertical: compact ? 12 : 20),
                    child: menu,
                  ),
                ),

                // ---- FIXE : statut + déconnexion ----
                pied,
              ],
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- photo
  Widget _photoProfil(BuildContext context, {required double rayon}) {
    return Tooltip(
      message: 'Modifier ma photo',
      child: InkWell(
        onTap: () {
          // Petit écran : le tiroir se referme avant d'ouvrir la fenêtre de la photo
          if (dansDrawer) Navigator.of(context).maybePop();
          onEditPhoto();
        },
        customBorder: const CircleBorder(),
        child: Stack(
          children: [
            AvatarUtilisateur(
              photo: userPhoto,
              nom: userName,
              rayon: rayon,
              fond: Colors.white.withOpacity(0.25),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.all(compact ? 3 : 5),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.photo_camera,
                  size: compact ? 10 : 14,
                  color: const Color(0xFF4F8CA8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- en-têtes
  Widget _enteteComplet(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
      child: Column(
        children: [
          /// LOGO
          SizedBox(
            height: 64,
            child: Image.asset(
              "assets/images/logo.png",
              height: 52,
            ),
          ),

          const SizedBox(height: 10),

          const Text(
            "EduFlow",
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              letterSpacing: 1,
            ),
          ),

          const SizedBox(height: 14),

          /// PHOTO DE PROFIL (cliquer pour la modifier)
          _photoProfil(context, rayon: 36),

          const SizedBox(height: 10),

          Text(
            "$_libelleRole : $userName",
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withOpacity(0.85),
            ),
          ),

          const SizedBox(height: 4),

          Text(
            "ID: $userId",
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withOpacity(0.6),
            ),
          ),

          if (anneeEnCours != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                anneeEnCours!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],

          if (needsInitialization) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                "Configuration requise",
                style: TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _enteteCompact(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
      child: Column(
        children: [
          Image.asset("assets/images/logo.png", height: 34),
          const SizedBox(height: 14),
          _photoProfil(context, rayon: 22),
          if (needsInitialization) ...[
            const SizedBox(height: 10),
            const Tooltip(
              message: 'Configuration requise',
              child: Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 20),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- pieds
  Widget _piedComplet(BuildContext context, NavigationViewModel navVM) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Color(0xFF22C55E),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    needsInitialization ? "Configuration en cours..." : "System Online",
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _menuItem(
            context,
            "Déconnexion",
            Icons.logout_rounded,
            Routes.logout,
            navVM,
            true,
            isDanger: true,
            customOnTap: onLogout,
          ),
        ],
      ),
    );
  }

  Widget _piedCompact(BuildContext context, NavigationViewModel navVM) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 14),
      child: Column(
        children: [
          Tooltip(
            message: needsInitialization ? "Configuration en cours..." : "System Online",
            child: Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: Color(0xFF22C55E),
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _menuItem(
            context,
            "Déconnexion",
            Icons.logout_rounded,
            Routes.logout,
            navVM,
            true,
            isDanger: true,
            customOnTap: onLogout,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- menu
  /// Entrées du menu selon le rôle.
  /// - admin    : Cours, Emploi du temps, Étudiants, Notes des profs, Messenger, Dashboard
  /// - prof     : Emploi du temps, Mes cours, Notes de cours, Messenger
  /// - étudiant : Emploi du temps, Messenger
  List<Widget> _menuItems(
    BuildContext context,
    NavigationViewModel navVM,
    CoursViewModel coursVM,
  ) {
    final espace = SizedBox(height: compact ? 8 : 10);

    if (userRole == 'etudiant') {
      return [
        _menuItem(context, "Emploi du temps", Icons.calendar_month_rounded,
            Routes.programme, navVM, true),
        espace,
        _menuItem(context, "Messenger", Icons.forum_rounded, Routes.messenger,
            navVM, true,
            badge: context.watch<MessengerViewModel>().totalNonLus),
      ];
    }

    if (userRole == 'prof') {
      return [
        _menuItem(context, "Emploi du temps", Icons.calendar_month_rounded,
            Routes.programme, navVM, true),
        espace,
        _menuItem(context, "Mes cours", Icons.menu_book_rounded,
            Routes.mesCours, navVM, true),
        espace,
        _menuItem(context, "Notes de cours", Icons.edit_note_rounded,
            Routes.notesCours, navVM, true),
        espace,
        _menuItem(context, "Messenger", Icons.forum_rounded, Routes.messenger,
            navVM, true,
            badge: context.watch<MessengerViewModel>().totalNonLus),
      ];
    }

    // Administrateur
    return [
      _menuItem(context, "Cours", Icons.book_rounded, Routes.cours, navVM,
          !needsInitialization),
      espace,
      _menuItem(
        context,
        "Emploi du temps",
        Icons.calendar_month_rounded,
        Routes.programme,
        navVM,
        !needsInitialization && coursVM.cours.isNotEmpty,
      ),
      espace,
      _menuItem(context, "Étudiants", Icons.school_rounded, Routes.etudiants,
          navVM, !needsInitialization),
      espace,
      _menuItem(context, "Notes des profs", Icons.fact_check_rounded,
          Routes.notesProfs, navVM, !needsInitialization),
      espace,
      _menuItem(context, "Messenger", Icons.forum_rounded, Routes.messenger,
          navVM, !needsInitialization,
          badge: context.watch<MessengerViewModel>().totalNonLus),
      espace,
      _menuItem(context, "Dashboard", Icons.dashboard_rounded,
          Routes.dashboard, navVM, true),
    ];
  }

  /// Couleur de fond de la page affichée à droite de la barre : l'onglet actif
  /// prend cette couleur pour se « fondre » dans la page.
  Color _couleurPage(String route) {
    switch (route) {
      case Routes.cours:
        return const Color(0xFFF5F7FA);
      case Routes.messenger:
        return Colors.white;
      default:
        return const Color(0xFFF8FAFC);
    }
  }

  static const Color _bleuOnglet = Color(0xFF4F8CA8);

  Widget _menuItem(
    BuildContext context,
    String title,
    IconData icon,
    String route,
    NavigationViewModel navVM,
    bool enabled, {
    bool isDanger = false,
    VoidCallback? customOnTap,
    int badge = 0,
  }) {
    const hauteurItem = 52.0;
    final isActive = navVM.currentRoute == route;

    void action() {
      // Petit écran : le tiroir se referme après le choix
      if (dansDrawer) Navigator.of(context).maybePop();

      if (customOnTap != null) {
        customOnTap();
      } else {
        navVM.setCurrentRoute(route);
      }
    }

    final couleurOnglet = _couleurPage(route);
    final rayonGauche = hauteurItem / 2;

    // L'onglet apparaît / disparaît en douceur quand on change de page.
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: isActive ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final couleurContenu = isDanger
            ? Colors.red
            : !enabled
                ? Colors.white.withOpacity(0.4)
                : Color.lerp(Colors.white, _bleuOnglet, t)!;

        final contenu = compact
            // ----- Barre compacte : icône seule + infobulle -----
            ? Center(
                child: Badge(
                  isLabelVisible: badge > 0,
                  label: Text(badge > 99 ? '99+' : '$badge'),
                  child: Icon(icon, color: couleurContenu, size: 24),
                ),
              )
            // ----- Barre complète -----
            : Padding(
                padding: const EdgeInsets.only(left: 20, right: 16),
                child: Row(
                  children: [
                    Icon(icon, color: couleurContenu, size: 22),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: couleurContenu,
                          fontSize: 14,
                          fontWeight:
                              isActive ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (badge > 0)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              );

        final item = SizedBox(
          width: double.infinity,
          height: hauteurItem,
          child: Stack(
            clipBehavior: Clip.none, // les coins concaves dépassent en haut/bas
            children: [
              // Fond de l'onglet (couleur de la page + coins concaves)
              Positioned.fill(
                child: CustomPaint(
                  painter: _OngletPainter(
                    couleur: couleurOnglet,
                    progression: t,
                    rayonCoin: compact ? 12 : 18,
                  ),
                ),
              ),
              // Zone cliquable
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: enabled ? action : null,
                    customBorder: RoundedRectangleBorder(
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(rayonGauche),
                      ),
                    ),
                    hoverColor: Colors.white.withOpacity(isActive ? 0 : 0.10),
                    splashColor: Colors.white.withOpacity(0.12),
                    highlightColor: Colors.white.withOpacity(0.06),
                    child: contenu,
                  ),
                ),
              ),
            ],
          ),
        );

        return compact ? Tooltip(message: title, child: item) : item;
      },
    );
  }
}

// ======================================================================
// Onglet actif de la barre latérale
// ----------------------------------------------------------------------
// Forme : demi-cercle à gauche, collé au bord droit de la barre, avec deux
// coins concaves (en haut et en bas) qui le raccordent à la page.
// ======================================================================
class _OngletPainter extends CustomPainter {
  final Color couleur;

  /// 0 = invisible, 1 = onglet complet (sert à l'animation).
  final double progression;

  /// Rayon des coins concaves à droite.
  final double rayonCoin;

  const _OngletPainter({
    required this.couleur,
    required this.progression,
    required this.rayonCoin,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progression <= 0) return;

    final w = size.width;
    final h = size.height;
    final rg = h / 2; // rayon de l'arrondi gauche (forme « pilule »)
    final r = rayonCoin * progression;

    // Corps : pilule à gauche, bord droit droit
    final corps = Path()
      ..moveTo(rg, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(rg, h)
      ..arcToPoint(Offset(rg, 0), radius: Radius.circular(rg), clockwise: true)
      ..close();

    // Coin concave du haut
    final haut = Path()
      ..moveTo(w, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, -r), radius: Radius.circular(r), clockwise: false)
      ..close();

    // Coin concave du bas
    final bas = Path()
      ..moveTo(w, h)
      ..lineTo(w - r, h)
      ..arcToPoint(Offset(w, h + r), radius: Radius.circular(r), clockwise: true)
      ..close();

    // Union en un seul tracé : pas de couture ni de double opacité
    final forme = Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.union, corps, haut),
      bas,
    );

    canvas.drawPath(
      forme,
      Paint()
        ..color = couleur.withOpacity(progression.clamp(0.0, 1.0))
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_OngletPainter old) =>
      old.couleur != couleur ||
      old.progression != progression ||
      old.rayonCoin != rayonCoin;
}