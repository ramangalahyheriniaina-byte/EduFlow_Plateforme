// Note d'un professeur pour un cours à une date :
//  - fait   : ce qui a été fait pendant la séance
//  - aVenir : ce qui est prévu ensuite (prochain sujet, à préparer)
class NoteCours {
  final int? idNote;
  final int idCours;
  final DateTime dateNote;
  final String? fait;
  final String? aVenir;
  final DateTime? misAJourLe;

  NoteCours({
    this.idNote,
    required this.idCours,
    required this.dateNote,
    this.fait,
    this.aVenir,
    this.misAJourLe,
  });

  /// Date au format attendu par l'API (AAAA-MM-JJ).
  String get dateIso =>
      '${dateNote.year.toString().padLeft(4, '0')}-'
      '${dateNote.month.toString().padLeft(2, '0')}-'
      '${dateNote.day.toString().padLeft(2, '0')}';

  bool get aDuFait => (fait ?? '').trim().isNotEmpty;
  bool get aDuAVenir => (aVenir ?? '').trim().isNotEmpty;

  factory NoteCours.fromJson(Map<String, dynamic> json) {
    String? texte(dynamic v) {
      final s = v?.toString();
      return (s == null || s.trim().isEmpty) ? null : s;
    }

    final date = DateTime.parse(json['date_note'].toString());

    return NoteCours(
      idNote: json['id_note'] as int?,
      idCours: json['id_cours'] as int,
      dateNote: DateTime(date.year, date.month, date.day),
      fait: texte(json['fait']),
      aVenir: texte(json['a_venir']),
      misAJourLe: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id_cours': idCours,
      'date_note': dateIso,
      'fait': fait,
      'a_venir': aVenir,
    };
  }
}