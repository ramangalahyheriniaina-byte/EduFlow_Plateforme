// lib/Administrateur/pages/Cours/view/cours_list_view.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../view_models/cours_view_model.dart';
import '../models/classe_model.dart';
import '../models/matiere_model.dart';
import '../models/prof_model.dart';
import '../services/compte_prof_service.dart';
import '../../../../auth/services/profil_service.dart';
import '../../../../core/widgets/avatar_utilisateur.dart';

class CoursListView extends StatefulWidget {
  const CoursListView({Key? key}) : super(key: key);

  @override
  State<CoursListView> createState() => _CoursListViewState();
}

class _CoursListViewState extends State<CoursListView> {
  final Map<int, bool> _expandedClasses = {};

  // Photos de profil des professeurs (clé : email), chargées une fois
  Map<String, String> _photosProfs = {};
  String _signaturePhotos = '';

  /// Charge les photos des comptes professeur correspondant aux emails des
  /// fiches (relancé seulement quand la liste des emails change).
  void _chargerPhotosProfs(CoursViewModel viewModel) {
    final emails = viewModel.profs
        .map((p) => (p.email ?? '').trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList()
      ..sort();
    final signature = emails.join(',');
    if (signature == _signaturePhotos) return;
    _signaturePhotos = signature;
    if (emails.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final photos = await ProfilService().photosParEmail(emails);
        if (mounted) setState(() => _photosProfs = photos);
      } catch (e) {
        print('Photos des professeurs non chargées: $e');
      }
    });
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CoursViewModel>().loadInitialData();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CoursViewModel>(
      builder: (context, viewModel, _) {
        if (viewModel.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        _chargerPhotosProfs(viewModel);

        return Scaffold(
          backgroundColor: const Color(0xFFF5F7FA),

          /// APPBAR FIXE
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 1,
            toolbarHeight: 90,
            titleSpacing: 24,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tableau de Bord de Répartition des Matières',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1F36),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  viewModel.anneeScolaire?.displayName ?? "2026-2027",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF4A5568),
                  ),
                ),
                Text(
                  '${viewModel.totalClasses} classes • ${viewModel.totalMatieres} matières',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF718096),
                  ),
                ),
              ],
            ),
          ),

          /// BODY SCROLLABLE
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [

                  /// STATS ROW
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 1,
                        child: _buildStatsCard(viewModel),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 2,
                        child: _buildProfessorsSection(context, viewModel),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 1,
                        child: _buildProfsCountCard(viewModel),
                      ),
                    ],
                  ),

                  const SizedBox(height: 32),

                  /// PROGRAMMES
                  LayoutBuilder(
                    builder: (context, constraints) {
                      return Wrap(
                        spacing: 20,
                        runSpacing: 20,
                        children: viewModel.classes.map((classe) {
                          return SizedBox(
                            width: (constraints.maxWidth - 20) / 2,
                            child: _buildProgramCard(
                              context,
                              classe,
                              viewModel,
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),

                  const SizedBox(height: 40),

                  /// FOOTER
                  Center(
                    child: Text(
                      '© Copyright ${viewModel.anneeScolaire?.displayName ?? "2026-2027"} • EduFlow Platform version 2.0.1 • All rights reserved • Contact Support',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFFA0AEC0),
                        letterSpacing: 0.3,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// STATS CARD
  Widget _buildStatsCard(CoursViewModel viewModel) {
    final totalMatieres = viewModel.totalMatieres;
    final avecProf = viewModel.matieresAvecProf;
    final sansProf = viewModel.matieresSansProf;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Color(0xFFE2E8F0), width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatRing(
            number: '$avecProf',
            label: 'Avec prof',
            icon: Icons.person,
            progress: totalMatieres > 0 ? avecProf / totalMatieres : 0,
            ringColor: Color(0xFF48BB78),
            backgroundColor: Color(0xFFF0FFF4),
          ),
          const SizedBox(width: 8),
          _buildStatRing(
            number: '$sansProf',
            label: 'Sans prof',
            icon: Icons.more_horiz,
            progress: totalMatieres > 0 ? sansProf / totalMatieres : 0,
            ringColor: Color(0xFFED8936),
            backgroundColor: Color(0xFFFFF7E5),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRing({
    required String number,
    required String label,
    required IconData icon,
    required double progress,
    required Color ringColor,
    required Color backgroundColor,
  }) {
    return Expanded(
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 80,
                height: 80,
                child: CircularProgressIndicator(
                  value: 1.0,
                  strokeWidth: 3,
                  backgroundColor: Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.transparent),
                ),
              ),
              SizedBox(
                width: 80,
                height: 80,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 3,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                ),
              ),
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(
                    icon,
                    color: ringColor,
                    size: 24,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            number,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2D3748),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFF718096),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// PROFESSORS SECTION
  Widget _buildProfessorsSection(BuildContext context, CoursViewModel viewModel) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Color(0xFFE2E8F0), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.people_outline,
                      color: Color(0xFF4A5568),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Professeurs',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2D3748),
                      ),
                    ),
                  ],
                ),
                _buildAddProfButton(context, viewModel),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),

          // Table Header
          Container(
            color: Color(0xFFF7FAFC),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Row(
                    children: [
                      Text(
                        'Nom du Professeur',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4A5568),
                        ),
                      ),
                      const SizedBox(width: 4),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            // Logique de tri à implémenter
                          },
                          child: Icon(Icons.unfold_more, size: 14, color: Color(0xFFA0AEC0)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Row(
                    children: [
                      Text(
                        'Statut des Cours',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4A5568),
                        ),
                      ),
                      const SizedBox(width: 4),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            // Logique de tri à implémenter
                          },
                          child: Icon(Icons.unfold_more, size: 14, color: Color(0xFFA0AEC0)),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 70,
                  child: Text(
                    'Actions',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4A5568),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),

          // Professor Rows
          if (viewModel.profs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.person_off, size: 48, color: Color(0xFFCBD5E0)),
                    const SizedBox(height: 12),
                    Text(
                      'Aucun professeur',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF718096),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...viewModel.profs.map((prof) => _buildProfessorRow(prof, viewModel, context)),
        ],
      ),
    );
  }

  /// Photo du professeur (compte lié par l'email), ou null s'il n'en a pas.
  Widget? _photoProf(Prof prof) {
    final email = (prof.email ?? '').trim().toLowerCase();
    final octets = AvatarUtilisateur.decoderPhoto(_photosProfs[email]);
    if (octets == null) return null;
    return Image.memory(octets, fit: BoxFit.cover, width: 36, height: 36);
  }

  Widget _buildProfessorRow(Prof prof, CoursViewModel viewModel, BuildContext context) {
    final nbCours = viewModel.cours
        .where((c) => c.idProf == prof.idProf)
        .length;

    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFFEDF2F7), width: 1),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Color(0xFFEDF2F7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _photoProf(prof) ?? Center(
                      child: Text(
                        prof.initiales,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4A5568),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          prof.nomProf,
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF2D3748),
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        prof.aUnEmail
                            ? Text(
                                [
                                  prof.email!,
                                  if ((prof.telephone ?? '').isNotEmpty)
                                    prof.telephone!,
                                ].join('  •  '),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF718096),
                                ),
                                overflow: TextOverflow.ellipsis,
                              )
                            : const Text(
                                'Email manquant : à compléter pour lier le compte',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFDD6B20),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 1,
              child: Text(
                nbCours == 0
                    ? 'Aucun cours'
                    : '$nbCours cours affecté${nbCours > 1 ? "s" : ""}',
                style: TextStyle(
                  fontSize: 13,
                  color: nbCours > 0 ? Color(0xFF2D3748) : Color(0xFFA0AEC0),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            SizedBox(
              width: 70,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Color(0xFFE2E8F0), width: 1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: IconButton(
                        icon: Icon(
                          Icons.edit_outlined,
                          color: Color(0xFF718096),
                          size: 16,
                        ),
                        onPressed: () => _showProfDialog(
                          context,
                          viewModel,
                          prof: prof,
                        ),
                        padding: EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Color(0xFFE2E8F0), width: 1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: IconButton(
                        icon: Icon(
                          Icons.delete_outline,
                          color: Color(0xFFF56565),
                          size: 16,
                        ),
                        onPressed: () => _showSupprimerProfDialog(
                          context,
                          prof,
                          viewModel,
                        ),
                        padding: EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddProfButton(BuildContext context, CoursViewModel viewModel) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _showAjouterProfDialog(context, viewModel),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Color(0xFF2D7A8F),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Text(
                'Ajouter un Prof',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.add,
                color: Colors.white,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// PROFS COUNT CARD
  Widget _buildProfsCountCard(CoursViewModel viewModel) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Color(0xFFE2E8F0), width: 1),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${viewModel.profs.length}',
            style: TextStyle(
              fontSize: 56,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2D3748),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Profs',
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFF718096),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// PROGRAM CARD - Avec effet de curseur
  Widget _buildProgramCard(
      BuildContext context,
      Classe classe,
      CoursViewModel viewModel) {
    _expandedClasses.putIfAbsent(classe.idClasse!, () => false);
    final totalHeures = viewModel.getTotalHeuresClasse(classe);
    final nbMatieres = classe.matieres?.length ?? 0;

    final matieresAvecProf = classe.matieres?.where((m) =>
    viewModel.getCoursForMatiere(m.idMatiere!) != null
    ).length ?? 0;
    final progress = nbMatieres > 0 ? matieresAvecProf / nbMatieres : 0.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _expandedClasses[classe.idClasse!] = !_expandedClasses[classe.idClasse!]!;
          });
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Color(0xFFE2E8F0), width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Programme ${classe.nomClasse}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2D3748),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor: Color(0xFFEDF2F7),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Color(0xFF2C3E50),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '$nbMatieres matières • $totalHeures heures totales',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF718096),
                      ),
                    ),
                    const SizedBox(height: 8),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Text(
                        'Full list',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF2D7A8F),
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.underline,
                          decorationColor: Color(0xFF2D7A8F).withOpacity(0.3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (_expandedClasses[classe.idClasse!]! && (classe.matieres?.isNotEmpty ?? false))
                Container(
                  color: Color(0xFFF7FAFC),
                  child: Column(
                    children: [
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      ...classe.matieres!.map((matiere) =>
                          _buildMatiereCard(matiere, viewModel, context)
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// MATIERE CARD - Avec effet de curseur sur les éléments interactifs
  Widget _buildMatiereCard(
      Matiere matiere,
      CoursViewModel viewModel,
      BuildContext context) {
    final cours = viewModel.getCoursForMatiere(matiere.idMatiere!);
    final hasProf = cours != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFFEEEEEE), width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  matiere.nomMatiere,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF333333),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${matiere.heureTotale}h',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF777777),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: hasProf ? Color(0xFFE3F2F5) : Color(0xFFFEF5E7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              hasProf
                  ? viewModel.getProfById(cours.idProf)?.nomProf ?? "Prof"
                  : "Sans prof",
              style: TextStyle(
                fontSize: 10,
                color: hasProf ? Color(0xFF2D7A8F) : Color(0xFFB8860B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: IconButton(
              icon: Icon(
                Icons.person_add,
                color: hasProf ? Color(0xFF2D7A8F) : Color(0xFF2D7A8F),
                size: 18,
              ),
              onPressed: () {
                _showAffecterProfDialog(context, matiere, viewModel);
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ),
        ],
      ),
    );
  }

  /// DIALOGUES
  void _showAjouterProfDialog(BuildContext context, CoursViewModel viewModel) {
    _showProfDialog(context, viewModel);
  }

  /// Formulaire d'ajout (prof == null) ou de modification d'un professeur.
  void _showProfDialog(
    BuildContext context,
    CoursViewModel viewModel, {
    Prof? prof,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProfFormDialog(viewModel: viewModel, prof: prof),
    );
  }

  void _showSupprimerProfDialog(
      BuildContext context,
      Prof prof,
      CoursViewModel viewModel,
      ) {
    final nbCours = viewModel.cours.where((c) => c.idProf == prof.idProf).length;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Supprimer ce professeur ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Êtes-vous sûr de vouloir supprimer ${prof.nomProf} ?'),
            if (nbCours > 0) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning, color: Color(0xFFF59E0B), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$nbCours affectation${nbCours > 1 ? "s" : ""} sera${nbCours > 1 ? "ont" : ""} supprimée${nbCours > 1 ? "s" : ""}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              await viewModel.supprimerProf(prof.idProf!);
              if (context.mounted) Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  void _showAffecterProfDialog(
      BuildContext context,
      Matiere matiere,
      CoursViewModel viewModel,
      ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Affecter un prof'),
            const SizedBox(height: 4),
            Text(
              matiere.nomMatiere,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.normal,
                color: Color(0xFF2D7A8F),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 350,
          child: viewModel.profs.isEmpty
              ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_off, size: 48, color: Color(0xFF9CA3AF)),
              const SizedBox(height: 16),
              const Text(
                'Aucun professeur disponible',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Veuillez d\'abord ajouter des professeurs.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _showAjouterProfDialog(context, viewModel);
                },
                icon: const Icon(Icons.person_add),
                label: const Text('Ajouter un prof'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2D7A8F),
                ),
              ),
            ],
          )
              : ListView.builder(
            shrinkWrap: true,
            itemCount: viewModel.profs.length,
            itemBuilder: (context, index) {
              final prof = viewModel.profs[index];
              final nbCours = viewModel.cours
                  .where((c) => c.idProf == prof.idProf)
                  .length;
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFF2D7A8F).withOpacity(0.1),
                  child: Text(
                    prof.nomProf[0].toUpperCase(),
                    style: const TextStyle(
                      color: Color(0xFF2D7A8F),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(prof.nomProf),
                subtitle: Text('$nbCours cours déjà affecté${nbCours > 1 ? "s" : ""}'),
                onTap: () async {
                  await viewModel.affecterProfAMatiere(
                    idMatiere: matiere.idMatiere!,
                    idProf: prof.idProf!,
                  );
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${prof.nomProf} affecté à ${matiere.nomMatiere}',
                        ),
                        backgroundColor: const Color(0xFF10B981),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
  }
}


/// Formulaire professeur : nom, prénom, téléphone, email.
/// Une recherche permet de retrouver le compte déjà inscrit du professeur
/// et de remplir automatiquement son nom et son email.
class _ProfFormDialog extends StatefulWidget {
  final CoursViewModel viewModel;
  final Prof? prof;

  const _ProfFormDialog({required this.viewModel, this.prof});

  @override
  State<_ProfFormDialog> createState() => _ProfFormDialogState();
}

class _ProfFormDialogState extends State<_ProfFormDialog> {
  static const _couleur = Color(0xFF2D7A8F);

  final _nomCtrl = TextEditingController();
  final _prenomCtrl = TextEditingController();
  final _telCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _rechercheCtrl = TextEditingController();

  final CompteProfService _comptes = CompteProfService();

  Timer? _debounce;
  int _numeroRecherche = 0;
  List<CompteUtilisateur> _resultats = [];
  bool _rechercheEnCours = false;
  String? _erreurRecherche;
  bool _compteTrouve = false;

  bool _enregistrement = false;
  String? _erreur;

  bool get _modification => widget.prof != null;

  @override
  void initState() {
    super.initState();
    final p = widget.prof;
    if (p != null) {
      _nomCtrl.text = p.nom;
      _prenomCtrl.text = p.prenom ?? '';
      _telCtrl.text = p.telephone ?? '';
      _emailCtrl.text = p.email ?? '';
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _nomCtrl.dispose();
    _prenomCtrl.dispose();
    _telCtrl.dispose();
    _emailCtrl.dispose();
    _rechercheCtrl.dispose();
    super.dispose();
  }

  // ========== RECHERCHE DE COMPTE ==========
  void _onRechercheChange(String texte) {
    _debounce?.cancel();

    if (texte.trim().length < 2) {
      setState(() {
        _resultats = [];
        _erreurRecherche = null;
        _rechercheEnCours = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () => _rechercher(texte));
  }

  Future<void> _rechercher(String texte) async {
    final numero = ++_numeroRecherche;
    setState(() {
      _rechercheEnCours = true;
      _erreurRecherche = null;
    });

    try {
      final trouves = await _comptes.rechercherProfs(texte);
      // On ignore une réponse arrivée après une recherche plus récente
      if (!mounted || numero != _numeroRecherche) return;
      setState(() {
        _resultats = trouves;
        _rechercheEnCours = false;
      });
    } catch (e) {
      if (!mounted || numero != _numeroRecherche) return;
      setState(() {
        _resultats = [];
        _rechercheEnCours = false;
        _erreurRecherche = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  /// Remplit le formulaire avec le compte choisi.
  /// Le nom complet du compte est séparé en nom / prénom (à vérifier par l'admin).
  void _choisirCompte(CompteUtilisateur compte) {
    final mots =
        compte.nomComplet.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();

    String nom = compte.nomComplet.trim();
    String prenom = '';

    if (mots.length > 1) {
      final premier = mots.first;
      final premierEnMajuscules =
          premier.length > 1 && premier == premier.toUpperCase();

      if (premierEnMajuscules) {
        // « RAKOTO Jean » : le nom est écrit en premier
        nom = premier;
        prenom = mots.sublist(1).join(' ');
      } else {
        // « Jean Rakoto » : le nom est le dernier mot
        nom = mots.last;
        prenom = mots.sublist(0, mots.length - 1).join(' ');
      }
    }

    setState(() {
      _nomCtrl.text = nom;
      _prenomCtrl.text = prenom;
      _emailCtrl.text = compte.email;
      _compteTrouve = true;
      _resultats = [];
      _rechercheCtrl.clear();
      _erreur = null;
    });
  }

  // ========== ENREGISTREMENT ==========
  String? _valider() {
    final nom = _nomCtrl.text.trim();
    final prenom = _prenomCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final tel = _telCtrl.text.trim();

    if (nom.isEmpty) return 'Le nom est obligatoire';
    if (prenom.isEmpty) return 'Le prénom est obligatoire';
    if (email.isEmpty) {
      return 'L\'email est obligatoire : il relie le professeur à son compte';
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Adresse email invalide';
    }
    if (tel.isNotEmpty && !RegExp(r'^[0-9+()\-.\s]{6,30}$').hasMatch(tel)) {
      return 'Numéro de téléphone invalide';
    }
    return null;
  }

  Future<void> _enregistrer() async {
    final probleme = _valider();
    if (probleme != null) {
      setState(() => _erreur = probleme);
      return;
    }

    setState(() {
      _enregistrement = true;
      _erreur = null;
    });

    final nom = _nomCtrl.text.trim();
    final prenom = _prenomCtrl.text.trim();
    final tel = _telCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();

    final String? erreur;
    if (_modification) {
      erreur = await widget.viewModel.modifierProf(
        Prof(
          idProf: widget.prof!.idProf,
          nom: nom,
          prenom: prenom,
          telephone: tel.isEmpty ? null : tel,
          email: email,
          nbAbs: widget.prof!.nbAbs,
        ),
      );
    } else {
      erreur = await widget.viewModel.ajouterProf(
        nom: nom,
        prenom: prenom,
        telephone: tel.isEmpty ? null : tel,
        email: email,
      );
    }

    if (!mounted) return;

    if (erreur != null) {
      setState(() {
        _enregistrement = false;
        _erreur = erreur;
      });
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _modification
              ? 'Professeur modifié : $prenom $nom'
              : 'Professeur ajouté : $prenom $nom',
        ),
        backgroundColor: _couleur,
      ),
    );
  }

  // ========== UI ==========
  InputDecoration _champ(String label, IconData icone, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
      prefixIcon: Icon(icone),
      isDense: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.person_add, color: _couleur),
          const SizedBox(width: 12),
          Text(_modification ? 'Modifier le professeur' : 'Ajouter un professeur'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ----- Recherche du compte -----
              TextField(
                controller: _rechercheCtrl,
                enabled: !_enregistrement,
                onChanged: _onRechercheChange,
                decoration: _champ(
                  'Rechercher un compte professeur',
                  Icons.search,
                  hint: 'Tapez un nom ou un email (2 lettres minimum)',
                ).copyWith(
                  suffixIcon: _rechercheEnCours
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
              ),
              if (_erreurRecherche != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _erreurRecherche!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
              if (_resultats.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: _resultats
                        .map(
                          (c) => ListTile(
                            dense: true,
                            leading: AvatarUtilisateur(
                              photo: c.photo,
                              nom: c.nomComplet,
                              rayon: 18,
                              fond: _couleur,
                            ),
                            title: Text(c.nomComplet),
                            subtitle: Text(c.email),
                            onTap: () => _choisirCompte(c),
                          ),
                        )
                        .toList(),
                  ),
                )
              else if (!_rechercheEnCours &&
                  _rechercheCtrl.text.trim().length >= 2 &&
                  _erreurRecherche == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Aucun compte professeur trouvé. Si le professeur ne s\'est '
                    'pas encore inscrit, saisissez son email ci-dessous : le lien '
                    'se fera automatiquement à son inscription.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF718096)),
                  ),
                ),
              if (_compteTrouve)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: const [
                      Icon(Icons.check_circle, color: Colors.green, size: 16),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Compte trouvé : vérifiez le nom et le prénom.',
                          style: TextStyle(fontSize: 12, color: Colors.green),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              const Divider(height: 1),
              const SizedBox(height: 18),

              // ----- Fiche professeur -----
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nomCtrl,
                      enabled: !_enregistrement,
                      textCapitalization: TextCapitalization.words,
                      decoration: _champ('Nom *', Icons.person),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _prenomCtrl,
                      enabled: !_enregistrement,
                      textCapitalization: TextCapitalization.words,
                      decoration: _champ('Prénom *', Icons.person_outline),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _telCtrl,
                enabled: !_enregistrement,
                keyboardType: TextInputType.phone,
                decoration: _champ(
                  'Téléphone',
                  Icons.phone,
                  hint: 'Ex: 034 12 345 67',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailCtrl,
                enabled: !_enregistrement,
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) {
                  if (_compteTrouve) setState(() => _compteTrouve = false);
                },
                decoration: _champ('Email *', Icons.email_outlined),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'L\'email relie cette fiche au compte du professeur : '
                  'il retrouvera ainsi son planning et ses cours.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF718096)),
                ),
              ),
              if (_erreur != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _erreur!,
                    style: const TextStyle(color: Colors.red, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _enregistrement ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          onPressed: _enregistrement ? null : _enregistrer,
          style: ElevatedButton.styleFrom(backgroundColor: _couleur),
          child: _enregistrement
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(_modification ? 'Enregistrer' : 'Ajouter'),
        ),
      ],
    );
  }
}