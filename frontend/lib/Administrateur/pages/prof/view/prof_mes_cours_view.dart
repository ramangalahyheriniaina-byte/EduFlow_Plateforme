// Page « Mes cours » : réservée au professeur (consultation seule).
//
// Affiche, pour le professeur connecté :
//  - les séances qu'il donne pendant la semaine (jour, date, heure, matière,
//    classe, durée, statut),
//  - la liste de ses cours (matière, classe, heures effectuées / total).
//
// Le professeur connecté est relié à sa fiche par son EMAIL : l'administrateur
// enregistre le professeur avec l'email de son compte, et le professeur
// retrouve automatiquement ses cours et son planning.
// (Anciennes fiches sans email : rapprochement par le nom, en secours.)
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/status_enum.dart';
import '../../../../core/widgets/avatar_utilisateur.dart';
import '../../cours/models/cours_model.dart';
import '../../cours/models/prof_model.dart';
import '../../edt/Model/edtModel.dart';
import '../../edt/view_model/edt_view_model.dart';

class ProfMesCoursView extends StatefulWidget {
  final String userName;
  final String userEmail;
  final String? userPhoto; // photo de profil du professeur (data URL)

  const ProfMesCoursView({
    super.key,
    required this.userName,
    this.userEmail = '',
    this.userPhoto,
  });

  @override
  State<ProfMesCoursView> createState() => _ProfMesCoursViewState();
}

class _ProfMesCoursViewState extends State<ProfMesCoursView> {
  static const _jours = [
    'Lundi',
    'Mardi',
    'Mercredi',
    'Jeudi',
    'Vendredi',
    'Samedi',
    'Dimanche',
  ];

  static const _bleu = Color(0xFF629EB9);
  static const _rose = Color(0xFFEC4899);
  static const _vert = Color(0xFF10B981);
  static const _texte = Color(0xFF1E293B);
  static const _gris = Color(0xFF64748B);

  late DateTime _lundi;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final aujourdhui = DateTime(now.year, now.month, now.day);
    _lundi = aujourdhui.subtract(Duration(days: aujourdhui.weekday - 1));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<EdtViewModel>().loadInitialData();
      }
    });
  }

  // ========== OUTILS ==========

  /// Nom normalisé : minuscules, sans accents, mots triés.
  String _cleNom(String nom) {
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
  bool _estMoi(Prof? prof) {
    if (prof == null) return false;

    final emailProf = (prof.email ?? '').trim().toLowerCase();
    final monEmail = widget.userEmail.trim().toLowerCase();

    if (emailProf.isNotEmpty) {
      return monEmail.isNotEmpty && emailProf == monEmail;
    }

    return _cleNom(prof.nomProf) == _cleNom(widget.userName);
  }

  String _deuxChiffres(int n) => n.toString().padLeft(2, '0');

  String _dateCourte(DateTime d) =>
      '${_deuxChiffres(d.day)}/${_deuxChiffres(d.month)}/${d.year}';

  DateTime _jourSeul(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Durée d'une séance en heures (ex: 08:00 -> 10:30 = 2.5).
  double _dureeHeures(Edt s) {
    double minutes(String h) {
      final p = h.split(':');
      if (p.length < 2) return 0;
      return (int.tryParse(p[0]) ?? 0) * 60.0 + (int.tryParse(p[1]) ?? 0);
    }

    final d = (minutes(s.heureFin) - minutes(s.heureDebut)) / 60.0;
    return d < 0 ? 0 : d;
  }

  String _formatDuree(double heures) {
    final totalMin = (heures * 60).round();
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    if (m == 0) return '${h}h';
    return '${h}h${_deuxChiffres(m)}';
  }

  String _nomClasse(Cours? c, EdtViewModel vm) {
    if (c == null) return '';
    final direct = c.classe?.nomClasse ?? c.matiere?.classe?.nomClasse;
    if (direct != null && direct.isNotEmpty) return direct;

    final idClasse = c.matiere?.idClasse;
    for (final classe in vm.classes) {
      if (classe.idClasse == idClasse) return classe.nomClasse;
    }
    return '';
  }

  Color _couleurStatut(StatutSeance statut) {
    switch (statut) {
      case StatutSeance.annule:
        return const Color(0xFFEF4444);
      case StatutSeance.enCours:
        return const Color(0xFFF59E0B);
      case StatutSeance.termine:
        return _bleu;
      case StatutSeance.prevu:
        return _vert;
    }
  }

  // ========== BUILD ==========

  @override
  Widget build(BuildContext context) {
    final edtVM = context.watch<EdtViewModel>();

    // Cours attribués à ce professeur (sans doublon)
    final Map<int, Cours> coursParId = {};
    for (final c in edtVM.cours) {
      if (c.idCours != null) coursParId[c.idCours!] = c;
    }
    final mesCours =
        coursParId.values.where((c) => _estMoi(c.prof)).toList()
          ..sort((a, b) => (a.matiere?.nomMatiere ?? '')
              .compareTo(b.matiere?.nomMatiere ?? ''));
    final mesIds = mesCours.map((c) => c.idCours).toSet();

    // Mes séances de la semaine affichée
    final dimanche = _lundi.add(const Duration(days: 6));
    final seancesSemaine = edtVM.seances.where((s) {
      if (!mesIds.contains(s.idCours)) return false;
      final d = _jourSeul(s.dateSeance);
      return !d.isBefore(_lundi) && !d.isAfter(dimanche);
    }).toList()
      ..sort((a, b) {
        final cmp = a.dateSeance.compareTo(b.dateSeance);
        return cmp != 0 ? cmp : a.heureDebut.compareTo(b.heureDebut);
      });

    final seancesActives =
        seancesSemaine.where((s) => s.statut != StatutSeance.annule);
    final heuresSemaine =
        seancesActives.fold<double>(0, (total, s) => total + _dureeHeures(s));

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: edtVM.isLoading && edtVM.cours.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 24),
                    if (mesCours.isEmpty)
                      _buildAucunCours()
                    else ...[
                      _buildStats(
                        nbSeances: seancesActives.length,
                        heures: heuresSemaine,
                        nbCours: mesCours.length,
                      ),
                      const SizedBox(height: 28),
                      _buildSemaine(seancesSemaine, coursParId, edtVM),
                      const SizedBox(height: 32),
                      _buildMesMatieres(mesCours, edtVM),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  // ========== EN-TÊTE ==========
  Widget _buildHeader() {
    return Row(
      children: [
        AvatarUtilisateur(
          photo: widget.userPhoto,
          nom: widget.userName,
          rayon: 30,
          fond: _bleu,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Mes cours',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: _texte,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Bonjour ${widget.userName} — voici vos cours et votre planning',
                style: const TextStyle(fontSize: 14, color: _gris),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ========== AUCUN COURS ==========
  Widget _buildAucunCours() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: _carte(),
      child: Column(
        children: [
          const Icon(Icons.info_outline, size: 40, color: _bleu),
          const SizedBox(height: 12),
          const Text(
            'Aucun cours ne vous est attribué pour le moment',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: _texte,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'L\'administrateur doit enregistrer une fiche professeur avec '
            'votre email${widget.userEmail.isEmpty ? '' : ' (${widget.userEmail})'} '
            'puis vous attribuer des cours.',
            style: const TextStyle(fontSize: 13, color: _gris),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ========== STATISTIQUES ==========
  Widget _buildStats({
    required int nbSeances,
    required double heures,
    required int nbCours,
  }) {
    return Row(
      children: [
        Expanded(
          child: _statCard(
            Icons.event_available,
            'Séances cette semaine',
            '$nbSeances',
            _rose,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _statCard(
            Icons.schedule,
            'Heures cette semaine',
            _formatDuree(heures),
            _bleu,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _statCard(
            Icons.menu_book,
            'Matières enseignées',
            '$nbCours',
            _vert,
          ),
        ),
      ],
    );
  }

  Widget _statCard(IconData icone, String libelle, String valeur, Color c) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _carte(),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icone, color: c, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  libelle,
                  style: const TextStyle(fontSize: 12, color: _gris),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  valeur,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: _texte,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== SÉANCES DE LA SEMAINE ==========
  Widget _buildSemaine(
    List<Edt> seances,
    Map<int, Cours> coursParId,
    EdtViewModel edtVM,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.calendar_month, color: _rose, size: 24),
                SizedBox(width: 12),
                Text(
                  'Mes séances de la semaine',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: _texte,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Semaine précédente',
                  onPressed: () => setState(() {
                    _lundi = _lundi.subtract(const Duration(days: 7));
                  }),
                  icon: const Icon(Icons.chevron_left),
                  color: _bleu,
                ),
                Text(
                  'Semaine du ${_deuxChiffres(_lundi.day)}/${_deuxChiffres(_lundi.month)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                IconButton(
                  tooltip: 'Semaine suivante',
                  onPressed: () => setState(() {
                    _lundi = _lundi.add(const Duration(days: 7));
                  }),
                  icon: const Icon(Icons.chevron_right),
                  color: _bleu,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (seances.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: _carte(),
            child: const Column(
              children: [
                Icon(Icons.event_busy, size: 36, color: Color(0xFFCBD5E1)),
                SizedBox(height: 8),
                Text(
                  'Aucune séance pour vous cette semaine',
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
              ],
            ),
          )
        else
          ...seances.map((s) => _buildLigneSeance(s, coursParId, edtVM)),
      ],
    );
  }

  Widget _buildLigneSeance(
    Edt s,
    Map<int, Cours> coursParId,
    EdtViewModel edtVM,
  ) {
    final cours = coursParId[s.idCours] ?? s.cours;
    final matiere = cours?.matiere?.nomMatiere ?? 'Matière';
    final classe = _nomClasse(cours, edtVM);
    final couleur = _couleurStatut(s.statut);
    final jour = _jours[s.dateSeance.weekday - 1];
    final annulee = s.statut == StatutSeance.annule;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _carte().copyWith(
        border: Border(left: BorderSide(color: couleur, width: 4)),
      ),
      child: Row(
        children: [
          // Jour + date
          SizedBox(
            width: 120,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  jour,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: _texte,
                  ),
                ),
                Text(
                  _dateCourte(s.dateSeance),
                  style: const TextStyle(fontSize: 12, color: _gris),
                ),
              ],
            ),
          ),
          // Heures
          SizedBox(
            width: 150,
            child: Row(
              children: [
                const Icon(Icons.access_time, size: 16, color: _gris),
                const SizedBox(width: 6),
                Text(
                  '${s.heureDebut} - ${s.heureFin}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _texte,
                  ),
                ),
              ],
            ),
          ),
          // Matière + classe
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  matiere,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: _texte,
                    decoration: annulee ? TextDecoration.lineThrough : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (classe.isNotEmpty)
                  Text(
                    'Classe : $classe',
                    style: const TextStyle(fontSize: 12, color: _gris),
                  ),
              ],
            ),
          ),
          // Durée
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text(
              _formatDuree(_dureeHeures(s)),
              style: const TextStyle(color: _gris, fontWeight: FontWeight.w600),
            ),
          ),
          // Statut
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: couleur.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              s.statut.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: couleur,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== MES MATIÈRES ==========
  Widget _buildMesMatieres(List<Cours> mesCours, EdtViewModel edtVM) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.menu_book, color: _rose, size: 24),
            SizedBox(width: 12),
            Text(
              'Mes matières',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: _texte,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...mesCours.map((c) {
          final total = c.matiere?.heureTotale ?? 0;
          final classe = _nomClasse(c, edtVM);
          final progression = (c.progression / 100).clamp(0.0, 1.0);

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: _carte(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.matiere?.nomMatiere ?? 'Matière',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: _texte,
                        ),
                      ),
                    ),
                    if (classe.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _bleu.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          classe,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _bleu,
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Text(
                      c.statut.label,
                      style: const TextStyle(fontSize: 12, color: _gris),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progression,
                    minHeight: 8,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation<Color>(_vert),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_formatDuree(c.cumul)} effectuées sur ${total}h '
                  '(${c.progression.toStringAsFixed(0)} %)',
                  style: const TextStyle(fontSize: 12, color: _gris),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  BoxDecoration _carte() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
          ),
        ],
      );
}