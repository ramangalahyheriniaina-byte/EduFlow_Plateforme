/// Matière extraite du PDF par l'IA, rattachée à un niveau.
class MatiereIA {
  final String niveau;
  final String nomMatiere;
  final int heureTotale;

  const MatiereIA({
    required this.niveau,
    required this.nomMatiere,
    required this.heureTotale,
  });

  factory MatiereIA.fromJson(Map<String, dynamic> json) {
    final heures = json['total_hours'] ?? json['heure_totale'] ?? 0;

    return MatiereIA(
      niveau: (json['niveau'] ?? '').toString().trim(),
      nomMatiere: (json['nom_matiere'] ?? '').toString().trim(),
      heureTotale: heures is num
          ? heures.round()
          : int.tryParse(heures.toString()) ?? 0,
    );
  }
}
