// Couleurs, rôles et formats de dates communs à tout le Messenger.
import 'package:flutter/material.dart';

class MsgStyle {
  MsgStyle._();

  // Palette alignée sur le reste d'EduFlow
  static const Color bleu = Color(0xFF4F8CA8);
  static const Color bleuClair = Color(0xFF629EB9);
  static const Color bleuPale = Color(0xFFE8F2F7);
  static const Color fond = Color(0xFFF1F5F9);
  static const Color carte = Colors.white;
  static const Color texte = Color(0xFF1E293B);
  static const Color gris = Color(0xFF64748B);
  static const Color grisClair = Color(0xFF94A3B8);
  static const Color bordure = Color(0xFFE2E8F0);
  static const Color danger = Color(0xFFEF4444);
  static const Color orange = Color(0xFFF59E0B);

  static const LinearGradient degrade = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [bleu, bleuClair],
  );

  /// Couleurs proposées pour un groupe (format « #RRGGBB » attendu par le serveur).
  static const List<String> couleursGroupe = [
    '#629EB9',
    '#8B5CF6',
    '#EC4899',
    '#10B981',
    '#F59E0B',
    '#EF4444',
    '#0EA5E9',
    '#64748B',
  ];

  static const List<String> emojisGroupe = [
    '🎓', '📚', '🧪', '💬', '📢', '🏫', '⭐', '🎯', '🧑‍🏫', '💻', '📝', '🌍',
  ];

  static const List<String> reactionsRapides = ['❤️', '👍', '😂', '😮', '😢', '🙏'];

  static const List<String> emojisClavier = [
    '😀', '😂', '😊', '😍', '🥰', '😎', '🤔', '😅', '😢', '😭', '😡', '🙏',
    '👍', '👏', '🙌', '💪', '🎉', '🔥', '❤️', '💯', '✅', '❌', '📚', '✏️',
  ];

  /// « #RRGGBB » -> Color (couleur par défaut si absente ou invalide).
  static Color depuisHex(String? hex, {Color defaut = bleuClair}) {
    if (hex == null) return defaut;
    final propre = hex.replaceFirst('#', '');
    if (propre.length != 6) return defaut;
    final valeur = int.tryParse(propre, radix: 16);
    return valeur == null ? defaut : Color(0xFF000000 | valeur);
  }

  static Color eclaircir(Color c, [double quantite = 0.12]) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness + quantite).clamp(0.0, 1.0)).toColor();
  }

  static Color assombrir(Color c, [double quantite = 0.08]) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness - quantite).clamp(0.0, 1.0)).toColor();
  }

  /// Couleur d'avatar stable pour une personne (même nom = même couleur partout).
  static Color couleurPersonne(String nom) {
    const palette = [
      Color(0xFF629EB9),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFF0EA5E9),
      Color(0xFFEF4444),
      Color(0xFF14B8A6),
    ];
    var total = 0;
    for (final unite in nom.toLowerCase().codeUnits) {
      total = (total * 31 + unite) & 0x7fffffff;
    }
    return palette[total % palette.length];
  }

  // ------------------------------------------------------------------ rôles
  static String libelleRole(String? role) {
    switch (role) {
      case 'admin':
        return 'Admin';
      case 'prof':
        return 'Professeur';
      case 'etudiant':
        return 'Étudiant';
      default:
        return '';
    }
  }

  static Color couleurRole(String? role) {
    switch (role) {
      case 'admin':
        return const Color(0xFF8B5CF6);
      case 'prof':
        return const Color(0xFF0EA5E9);
      case 'etudiant':
        return const Color(0xFF10B981);
      default:
        return gris;
    }
  }

  static IconData iconeRole(String? role) {
    switch (role) {
      case 'admin':
        return Icons.shield_rounded;
      case 'prof':
        return Icons.cast_for_education_rounded;
      case 'etudiant':
        return Icons.school_rounded;
      default:
        return Icons.person_rounded;
    }
  }

  // ------------------------------------------------------------------ dates
  static const _jours = [
    'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche',
  ];
  static const _mois = [
    'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août',
    'septembre', 'octobre', 'novembre', 'décembre',
  ];

  static String _2(int n) => n.toString().padLeft(2, '0');

  static String heure(DateTime d) => '${_2(d.hour)}:${_2(d.minute)}';

  static bool memeJour(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Heure du jour, « Hier », nom du jour dans la semaine, sinon date courte.
  static String dateListe(DateTime? d) {
    if (d == null) return '';
    final maintenant = DateTime.now();
    if (memeJour(d, maintenant)) return heure(d);
    if (memeJour(d, maintenant.subtract(const Duration(days: 1)))) return 'Hier';
    if (maintenant.difference(d).inDays < 7) {
      final jour = _jours[d.weekday - 1];
      return '${jour[0].toUpperCase()}${jour.substring(1, 3)}.';
    }
    return '${_2(d.day)}/${_2(d.month)}/${_2(d.year % 100)}';
  }

  /// Séparateur de jour dans une conversation.
  static String separateurJour(DateTime d) {
    final maintenant = DateTime.now();
    if (memeJour(d, maintenant)) return 'Aujourd’hui';
    if (memeJour(d, maintenant.subtract(const Duration(days: 1)))) return 'Hier';
    final base = '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
    final texte = d.year == maintenant.year ? base : '$base ${d.year}';
    return '${texte[0].toUpperCase()}${texte.substring(1)}';
  }

  static String dateComplete(DateTime d) =>
      '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]} ${d.year} à ${heure(d)}';

  // ------------------------------------------------------------------ divers
  static String sansAccents(String texte) {
    const accents = {
      'à': 'a', 'â': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i',
      'ô': 'o', 'ö': 'o',
      'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c',
    };
    final sortie = StringBuffer();
    for (final c in texte.toLowerCase().split('')) {
      sortie.write(accents[c] ?? c);
    }
    return sortie.toString();
  }

  /// Message d'erreur discret (bandeau en bas d'écran).
  static void erreur(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }

  static void succes(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }
}

/// Petite étiquette de rôle (Admin / Professeur / Étudiant).
class PastilleRole extends StatelessWidget {
  final String? role;
  final bool compact;

  const PastilleRole({super.key, required this.role, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final couleur = MsgStyle.couleurRole(role);
    final texte = MsgStyle.libelleRole(role);
    if (texte.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 1 : 2),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texte,
        style: TextStyle(
          color: couleur,
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
