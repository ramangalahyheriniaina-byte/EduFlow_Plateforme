// Modèles de la gestion des étudiants.
import '../../cours/models/classe_model.dart';

/// Étudiant inscrit (fiche saisie par l'administrateur).
class Etudiant {
  final int idEtudiant;
  final String nomComplet;
  final String? email;
  final String? filiere;
  final int? idClasse;
  final String? nomClasse;
  final String statut; // 'actif' | 'quitte'
  final DateTime? dateInscription;
  final DateTime? dateDepart;

  Etudiant({
    required this.idEtudiant,
    required this.nomComplet,
    this.email,
    this.filiere,
    this.idClasse,
    this.nomClasse,
    this.statut = 'actif',
    this.dateInscription,
    this.dateDepart,
  });

  bool get estActif => statut != 'quitte';
  bool get aUnEmail => (email ?? '').trim().isNotEmpty;

  factory Etudiant.fromJson(Map<String, dynamic> json) {
    String? texte(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    DateTime? date(dynamic v) {
      if (v == null) return null;
      final d = DateTime.tryParse(v.toString());
      return d == null ? null : DateTime(d.year, d.month, d.day);
    }

    return Etudiant(
      idEtudiant: json['id_etudiant'] as int,
      nomComplet: (json['nom_complet'] ?? '').toString(),
      email: texte(json['email']),
      filiere: texte(json['filiere']),
      idClasse: json['id_classe'] as int?,
      nomClasse: texte(json['nom_classe']),
      statut: (json['statut'] ?? 'actif').toString(),
      dateInscription: date(json['date_inscription']),
      dateDepart: date(json['date_depart']),
    );
  }
}

/// Une ligne de l'historique d'un étudiant.
class HistoriqueEtudiant {
  final DateTime? date;
  final String type; // inscription, changement_filiere, changement_classe, depart…
  final String? detail;

  HistoriqueEtudiant({this.date, required this.type, this.detail});

  factory HistoriqueEtudiant.fromJson(Map<String, dynamic> json) {
    return HistoriqueEtudiant(
      date: json['date_changement'] != null
          ? DateTime.tryParse(json['date_changement'].toString())
          : null,
      type: (json['type'] ?? '').toString(),
      detail: json['detail']?.toString(),
    );
  }
}

/// Étudiant lu dans le PDF (aperçu avant import).
class EtudiantAnalyse {
  final String nomComplet;
  final String filiere;
  final String niveau;
  final String email;

  EtudiantAnalyse({
    required this.nomComplet,
    this.filiere = '',
    this.niveau = '',
    this.email = '',
  });

  factory EtudiantAnalyse.fromJson(Map<String, dynamic> json) {
    return EtudiantAnalyse(
      nomComplet: (json['nom_complet'] ?? '').toString(),
      filiere: (json['filiere'] ?? '').toString(),
      niveau: (json['niveau'] ?? '').toString(),
      email: (json['email'] ?? '').toString().toLowerCase(),
    );
  }

  Map<String, dynamic> toJson() => {
        'nom_complet': nomComplet,
        'email': email.isEmpty ? null : email,
        'filiere': filiere.isEmpty ? null : filiere,
        'niveau': niveau.isEmpty ? null : niveau,
      };
}

/// Résultat de la lecture d'un PDF.
class AnalyseEtudiants {
  final String mode; // 'tableau' | 'texte' | 'ia'
  final List<EtudiantAnalyse> etudiants;

  AnalyseEtudiants({required this.mode, required this.etudiants});
}

/// Bilan d'un import.
class ResultatImport {
  final int crees;
  final int misAJour;
  final int inchanges;
  final int ignores;
  final List<String> avertissements;

  ResultatImport({
    required this.crees,
    required this.misAJour,
    required this.inchanges,
    required this.ignores,
    required this.avertissements,
  });

  factory ResultatImport.fromJson(Map<String, dynamic> json) {
    return ResultatImport(
      crees: (json['crees'] as num?)?.toInt() ?? 0,
      misAJour: (json['mis_a_jour'] as num?)?.toInt() ?? 0,
      inchanges: (json['inchanges'] as num?)?.toInt() ?? 0,
      ignores: (json['ignores'] as num?)?.toInt() ?? 0,
      avertissements: (json['avertissements'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

/// Clé d'un niveau : « Licence 2 », « L2 », « DEUXIÈME ANNÉE (LICENCE 2) » -> « l2 ».
/// Même règle que le serveur : sert à prévoir, dans l'aperçu, la classe de chaque étudiant.
String? cleClasse(String? texte) {
  var brut = (texte ?? '').toLowerCase().trim();
  if (brut.isEmpty) return null;

  const accents = {
    'à': 'a', 'â': 'a', 'ä': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i',
    'ô': 'o', 'ö': 'o',
    'ù': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c',
  };
  brut = brut.split('').map((c) => accents[c] ?? c).join();

  final m = RegExp(r'\b(licence|master|l|m)\s*-?\s*([0-9])\b').firstMatch(brut);
  if (m != null) {
    return (m.group(1) == 'master' || m.group(1) == 'm' ? 'm' : 'l') + m.group(2)!;
  }

  final nettoye = brut.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return nettoye.isEmpty ? null : nettoye;
}

/// Classe qui correspond au niveau écrit dans le PDF (null si aucune).
Classe? trouverClassePourNiveau(List<Classe> classes, String niveau) {
  final cle = cleClasse(niveau);
  if (cle == null) return null;
  for (final c in classes) {
    if (cleClasse(c.nomClasse) == cle) return c;
  }
  return null;
}