// Page « Étudiants » : réservée à l'administrateur.
//
//  - liste des étudiants (recherche, filtre par classe et par statut) ;
//  - import de la liste depuis un PDF (aperçu avant import) ;
//  - ajout manuel (inscription tardive) ;
//  - modification (changement de filière ou de classe), départ / réintégration,
//    historique des changements, suppression.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../cours/models/classe_model.dart';
import '../../cours/view_models/cours_view_model.dart';
import '../models/etudiant_model.dart';
import '../view_model/etudiants_view_model.dart';
import 'etudiant_form_dialog.dart';
import 'historique_etudiant_dialog.dart';
import 'import_etudiants_dialog.dart';

class EtudiantsView extends StatefulWidget {
  const EtudiantsView({super.key});

  @override
  State<EtudiantsView> createState() => _EtudiantsViewState();
}

class _EtudiantsViewState extends State<EtudiantsView> {
  static const _bleu = Color(0xFF629EB9);
  static const _rose = Color(0xFFEC4899);
  static const _vert = Color(0xFF10B981);
  static const _orange = Color(0xFFF59E0B);
  static const _rouge = Color(0xFFEF4444);
  static const _texte = Color(0xFF1E293B);
  static const _gris = Color(0xFF64748B);

  final EtudiantsViewModel _vm = EtudiantsViewModel();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _vm.charger();
    });
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  String _deux(int n) => n.toString().padLeft(2, '0');

  String _dateTexte(DateTime d) => '${_deux(d.day)}/${_deux(d.month)}/${d.year}';

  void _message(String texte, {bool erreur = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texte),
        backgroundColor: erreur ? Colors.red : _vert,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ========== ACTIONS ==========
  void _ajouter(List<Classe> classes) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => EtudiantFormDialog(viewModel: _vm, classes: classes),
    );
  }

  void _modifier(Etudiant etudiant, List<Classe> classes) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => EtudiantFormDialog(viewModel: _vm, classes: classes, etudiant: etudiant),
    );
  }

  void _importer(List<Classe> classes) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ImportEtudiantsDialog(viewModel: _vm, classes: classes),
    );
  }

  void _historique(Etudiant etudiant) {
    showDialog(
      context: context,
      builder: (_) => HistoriqueEtudiantDialog(viewModel: _vm, etudiant: etudiant),
    );
  }

  Future<void> _changerStatut(Etudiant etudiant) async {
    final quitter = etudiant.estActif;

    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(quitter ? 'Marquer comme parti ?' : 'Réintégrer l\'étudiant ?'),
        content: Text(
          quitter
              ? '${etudiant.nomComplet} sera marqué(e) comme parti(e). '
                  'Sa fiche et son historique sont conservés.'
              : '${etudiant.nomComplet} redeviendra actif(ve).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(quitter ? 'Marquer parti' : 'Réintégrer'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;

    final erreur = await _vm.changerStatut(etudiant, quitter ? 'quitte' : 'actif');
    if (!mounted) return;
    _message(
      erreur ?? (quitter ? 'Étudiant marqué comme parti' : 'Étudiant réintégré'),
      erreur: erreur != null,
    );
  }

  Future<void> _supprimer(Etudiant etudiant) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer définitivement ?'),
        content: Text(
          'La fiche de ${etudiant.nomComplet} et son historique seront effacés. '
          'Pour un étudiant qui a quitté, préférez « Marquer comme parti ».',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;

    final erreur = await _vm.supprimer(etudiant);
    if (!mounted) return;
    _message(erreur ?? 'Fiche supprimée', erreur: erreur != null);
  }

  // ========== BUILD ==========
  @override
  Widget build(BuildContext context) {
    final classes = context.watch<CoursViewModel>().classes;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ListenableBuilder(
            listenable: _vm,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildEntete(classes),
                const SizedBox(height: 16),
                _buildStats(),
                const SizedBox(height: 16),
                _buildFiltres(classes),
                const SizedBox(height: 16),
                Expanded(child: _buildListe(classes)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ========== EN-TÊTE ==========
  Widget _buildEntete(List<Classe> classes) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Étudiants',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: _texte),
            ),
            SizedBox(height: 4),
            Text(
              'Importez la liste (PDF) et suivez les changements en cours d\'année',
              style: TextStyle(fontSize: 14, color: _gris),
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: () => _importer(classes),
              icon: const Icon(Icons.upload_file),
              label: const Text('Importer un PDF'),
            ),
            ElevatedButton.icon(
              onPressed: () => _ajouter(classes),
              icon: const Icon(Icons.person_add),
              label: const Text('Ajouter un étudiant'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _rose,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStats() {
    Widget puce(String texte, Color couleur) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: couleur.withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            texte,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: couleur),
          ),
        );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        puce('${_vm.nbActifs} actif(s)', _vert),
        puce('${_vm.nbPartis} parti(s)', _rouge),
        if (_vm.nbSansClasse > 0) puce('${_vm.nbSansClasse} sans classe', _orange),
        if (_vm.nbSansEmail > 0) puce('${_vm.nbSansEmail} sans email', _orange),
      ],
    );
  }

  // ========== FILTRES ==========
  Widget _buildFiltres(List<Classe> classes) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 300,
          child: TextField(
            onChanged: _vm.rechercher,
            decoration: const InputDecoration(
              hintText: 'Rechercher (nom, email, filière)',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
            ),
          ),
        ),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<int?>(
            value: classes.any((c) => c.idClasse == _vm.filtreClasse) ? _vm.filtreClasse : null,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              prefixIcon: Icon(Icons.class_outlined),
            ),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('Toutes les classes')),
              ...classes.map(
                (c) => DropdownMenuItem<int?>(value: c.idClasse, child: Text(c.nomClasse)),
              ),
            ],
            onChanged: _vm.filtrerClasse,
          ),
        ),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'actif', label: Text('Actifs')),
            ButtonSegment(value: 'quitte', label: Text('Partis')),
            ButtonSegment(value: 'tous', label: Text('Tous')),
          ],
          selected: {_vm.filtreStatut},
          onSelectionChanged: (s) => _vm.filtrerStatut(s.first),
        ),
      ],
    );
  }

  // ========== LISTE ==========
  Widget _buildListe(List<Classe> classes) {
    if (_vm.chargement && _vm.tous.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_vm.erreur != null && _vm.tous.isEmpty) {
      return Center(child: Text(_vm.erreur!, style: const TextStyle(color: Colors.red)));
    }

    final liste = _vm.etudiants;

    if (liste.isEmpty) {
      return Container(
        width: double.infinity,
        decoration: _carte(),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.school_outlined, size: 44, color: Color(0xFFCBD5E1)),
                const SizedBox(height: 12),
                Text(
                  _vm.tous.isEmpty
                      ? 'Aucun étudiant pour le moment : importez un PDF ou ajoutez-en un.'
                      : 'Aucun étudiant ne correspond à votre recherche.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF94A3B8)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: _carte(),
      child: ListView.separated(
        itemCount: liste.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) => _buildLigne(liste[i], classes),
      ),
    );
  }

  Widget _buildLigne(Etudiant e, List<Classe> classes) {
    final actif = e.estActif;
    final initiale = e.nomComplet.trim().isEmpty ? '?' : e.nomComplet.trim()[0].toUpperCase();

    final infos = <String>[
      if ((e.filiere ?? '').isNotEmpty) e.filiere!,
      if (!actif && e.dateDepart != null) 'Parti le ${_dateTexte(e.dateDepart!)}',
      if (actif && e.dateInscription != null) 'Inscrit le ${_dateTexte(e.dateInscription!)}',
    ];

    return Opacity(
      opacity: actif ? 1 : 0.65,
      child: ListTile(
        onTap: () => _modifier(e, classes),
        leading: CircleAvatar(
          backgroundColor: actif ? _bleu : _gris,
          child: Text(
            initiale,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                e.nomComplet,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, color: _texte),
              ),
            ),
            const SizedBox(width: 8),
            if (e.nomClasse != null)
              _badge(e.nomClasse!, _bleu)
            else
              _badge('Sans classe', _orange),
            if (!actif) ...[
              const SizedBox(width: 6),
              _badge('Parti', _rouge),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              e.aUnEmail ? e.email! : 'Email manquant',
              style: TextStyle(fontSize: 12, color: e.aUnEmail ? _gris : _orange),
            ),
            if (infos.isNotEmpty)
              Text(infos.join(' · '), style: const TextStyle(fontSize: 12, color: _gris)),
          ],
        ),
        trailing: Wrap(
          children: [
            IconButton(
              tooltip: 'Historique',
              onPressed: () => _historique(e),
              icon: const Icon(Icons.history, size: 20, color: _gris),
            ),
            IconButton(
              tooltip: 'Modifier',
              onPressed: () => _modifier(e, classes),
              icon: const Icon(Icons.edit, size: 20, color: _bleu),
            ),
            IconButton(
              tooltip: actif ? 'Marquer comme parti' : 'Réintégrer',
              onPressed: () => _changerStatut(e),
              icon: Icon(
                actif ? Icons.logout : Icons.login,
                size: 20,
                color: actif ? _orange : _vert,
              ),
            ),
            IconButton(
              tooltip: 'Supprimer',
              onPressed: () => _supprimer(e),
              icon: const Icon(Icons.delete_outline, size: 20, color: _rouge),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String texte, Color couleur) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: couleur.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        texte,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: couleur),
      ),
    );
  }

  BoxDecoration _carte() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10),
        ],
      );
}