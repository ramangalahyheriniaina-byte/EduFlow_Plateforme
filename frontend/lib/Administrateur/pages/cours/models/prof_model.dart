// ========== PROF MODEL ==========
//
// Fiche professeur (saisie par l'administrateur) :
//  - nom (de famille), prénom, téléphone
//  - email : sert de LIEN avec le compte du professeur (inscription) afin
//    qu'il retrouve automatiquement son planning et ses cours.
//
// Anciennes données : si le prénom est vide, `nom` contient l'ancien nom
// complet et l'affichage reste identique à avant.
class Prof {
  final int? idProf;
  final String nom; // nom de famille (colonne nom_prof)
  final String? prenom;
  final String? telephone;
  final String? email;
  final int nbAbs;

  Prof({
    this.idProf,
    required this.nom,
    this.prenom,
    this.telephone,
    this.email,
    this.nbAbs = 0,
  });

  /// Nom affiché partout dans l'application : « Prénom Nom ».
  String get nomProf {
    final p = (prenom ?? '').trim();
    return p.isEmpty ? nom : '$p $nom';
  }

  /// Initiales pour les pastilles (ex: « JR »).
  String get initiales {
    final p = (prenom ?? '').trim();
    final a = p.isNotEmpty ? p[0] : '';
    final b = nom.trim().isNotEmpty ? nom.trim()[0] : '';
    final res = '$a$b'.toUpperCase();
    return res.isEmpty ? '?' : res;
  }

  bool get aUnEmail => (email ?? '').trim().isNotEmpty;

  factory Prof.fromJson(Map<String, dynamic> json) {
    String? texte(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return Prof(
      idProf: json['id_prof'],
      nom: (json['nom_prof'] ?? '').toString(),
      prenom: texte(json['prenom_prof']),
      telephone: texte(json['telephone']),
      email: texte(json['email'])?.toLowerCase(),
      nbAbs: json['nb_abs'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (idProf != null) 'id_prof': idProf,
      'nom_prof': nom,
      'prenom_prof': prenom,
      'telephone': telephone,
      'email': email,
      'nb_abs': nbAbs,
    };
  }

  Prof copyWith({
    int? idProf,
    String? nom,
    String? prenom,
    String? telephone,
    String? email,
    int? nbAbs,
  }) {
    return Prof(
      idProf: idProf ?? this.idProf,
      nom: nom ?? this.nom,
      prenom: prenom ?? this.prenom,
      telephone: telephone ?? this.telephone,
      email: email ?? this.email,
      nbAbs: nbAbs ?? this.nbAbs,
    );
  }
}