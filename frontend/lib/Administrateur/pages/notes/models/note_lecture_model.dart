// Données de la vue ADMINISTRATEUR des notes (lecture seule).
//
// L'administrateur ne reçoit que « ce qui a été fait » : le champ « à prévoir »
// du professeur n'existe pas dans ces modèles (le serveur ne l'envoie jamais).

/// Une note « ce qui a été fait », avec sa matière et sa classe.
class NoteLecture {
  final int idNote;
  final int idCours;
  final DateTime dateNote;
  final String fait;
  final String? matiere;
  final String? classe;

  NoteLecture({
    required this.idNote,
    required this.idCours,
    required this.dateNote,
    required this.fait,
    this.matiere,
    this.classe,
  });

  /// « Maths — L1 » (ou seulement la matière si la classe est inconnue)
  String get libelleCours {
    final m = (matiere ?? '').trim().isEmpty ? 'Matière' : matiere!;
    final c = (classe ?? '').trim();
    return c.isEmpty ? m : '$m — $c';
  }

  factory NoteLecture.fromJson(Map<String, dynamic> json) {
    final date = DateTime.parse(json['date_note'].toString());
    return NoteLecture(
      idNote: json['id_note'] as int,
      idCours: json['id_cours'] as int,
      dateNote: DateTime(date.year, date.month, date.day),
      fait: (json['fait'] ?? '').toString(),
      matiere: json['matiere']?.toString(),
      classe: json['classe']?.toString(),
    );
  }
}

/// Résumé des notes d'un professeur (pour la liste de l'administrateur).
class ResumeNotesProf {
  final int idProf;
  final int nbNotes;
  final DateTime? derniereNote;

  ResumeNotesProf({
    required this.idProf,
    required this.nbNotes,
    this.derniereNote,
  });

  factory ResumeNotesProf.fromJson(Map<String, dynamic> json) {
    DateTime? derniere;
    if (json['derniere_note'] != null) {
      final d = DateTime.tryParse(json['derniere_note'].toString());
      if (d != null) derniere = DateTime(d.year, d.month, d.day);
    }
    return ResumeNotesProf(
      idProf: json['id_prof'] as int,
      nbNotes: (json['nb_notes'] as num?)?.toInt() ?? 0,
      derniereNote: derniere,
    );
  }
}