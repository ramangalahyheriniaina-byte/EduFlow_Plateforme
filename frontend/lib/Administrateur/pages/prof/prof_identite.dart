// Reconnaissance du professeur connecté parmi les fiches professeur.
//
// Utilisé par « Mes cours » et « Notes de cours » : la même règle partout.
import '../cours/models/prof_model.dart';

/// Nom normalisé : minuscules, sans accents, mots triés
/// (« Jean Rakoto » = « rakoto jean »).
String cleNomProf(String nom) {
  const accents = {
    'à': 'a', 'â': 'a', 'ä': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i',
    'ô': 'o', 'ö': 'o',
    'ù': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c',
  };
  final buffer = StringBuffer();
  for (final c in nom.toLowerCase().split('')) {
    buffer.write(accents[c] ?? c);
  }
  final mots = buffer
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .split(' ')
      .where((m) => m.isNotEmpty)
      .toList()
    ..sort();
  return mots.join(' ');
}

/// Cette fiche professeur est-elle celle du compte connecté ?
/// - fiche avec email : l'email doit être celui du compte (fiable)
/// - ancienne fiche sans email : rapprochement par le nom (secours)
bool profCorrespondAuCompte(
  Prof? prof, {
  required String email,
  required String nom,
}) {
  if (prof == null) return false;

  final emailProf = (prof.email ?? '').trim().toLowerCase();
  final monEmail = email.trim().toLowerCase();

  if (emailProf.isNotEmpty) {
    return monEmail.isNotEmpty && emailProf == monEmail;
  }

  return cleNomProf(prof.nomProf) == cleNomProf(nom);
}