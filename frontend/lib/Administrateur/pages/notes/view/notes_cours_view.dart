// Page « Notes de cours » : réservée au professeur.
//
// Le professeur choisit un de ses cours puis note :
//  - ce qu'il a fait (aujourd'hui ou à une autre date),
//  - ce qui est prévu ensuite (prochain sujet, notions à préparer).
// Il retrouve l'historique de ses notes et le prochain sujet prévu.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../cours/models/cours_model.dart';
import '../../cours/view_models/cours_view_model.dart';
import '../../prof/prof_identite.dart';
import '../models/note_cours_model.dart';
import '../view_model/notes_view_model.dart';

class NotesCoursView extends StatefulWidget {
  final String userName;
  final String userEmail;

  const NotesCoursView({
    super.key,
    required this.userName,
    this.userEmail = '',
  });

  @override
  State<NotesCoursView> createState() => _NotesCoursViewState();
}

class _NotesCoursViewState extends State<NotesCoursView> {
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
  static const _orange = Color(0xFFF59E0B);
  static const _texte = Color(0xFF1E293B);
  static const _gris = Color(0xFF64748B);

  final NotesViewModel _vm = NotesViewModel();
  final TextEditingController _faitCtrl = TextEditingController();
  final TextEditingController _aVenirCtrl = TextEditingController();

  Cours? _coursChoisi;
  late DateTime _date;
  bool _selectionEnCours = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _date = DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _vm.dispose();
    _faitCtrl.dispose();
    _aVenirCtrl.dispose();
    super.dispose();
  }

  // ========== OUTILS ==========
  String _deuxChiffres(int n) => n.toString().padLeft(2, '0');

  String _dateTexte(DateTime d) =>
      '${_deuxChiffres(d.day)}/${_deuxChiffres(d.month)}/${d.year}';

  String _jourEtDate(DateTime d) => '${_jours[d.weekday - 1]} ${_dateTexte(d)}';

  bool _estAujourdhui(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  String _formatHeures(double heures) {
    final totalMin = (heures * 60).round();
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    if (m == 0) return '${h}h';
    return '${h}h${_deuxChiffres(m)}';
  }

  String _nomClasse(Cours c, CoursViewModel coursVM) {
    final direct = c.classe?.nomClasse ?? c.matiere?.classe?.nomClasse;
    if (direct != null && direct.isNotEmpty) return direct;

    final idClasse = c.matiere?.idClasse;
    for (final classe in coursVM.classes) {
      if (classe.idClasse == idClasse) return classe.nomClasse;
    }
    return '';
  }

  String _libelleCours(Cours c, CoursViewModel coursVM) {
    final matiere = c.matiere?.nomMatiere ?? 'Matière';
    final classe = _nomClasse(c, coursVM);
    return classe.isEmpty ? matiere : '$matiere — $classe';
  }

  // ========== CHOIX DU COURS / DE LA DATE ==========
  Future<void> _choisirCours(Cours cours) async {
    if (cours.idCours == null) return;

    setState(() {
      _coursChoisi = cours;
      _selectionEnCours = true;
    });

    await _vm.charger(cours.idCours!);
    if (!mounted) return;

    setState(() => _selectionEnCours = false);
    _remplirFormulaire();
  }

  /// Remplit le formulaire avec la note existante de la date choisie (si elle existe).
  void _remplirFormulaire() {
    final note = _vm.noteDu(_date);
    _faitCtrl.text = note?.fait ?? '';
    _aVenirCtrl.text = note?.aVenir ?? '';
    setState(() {});
  }

  Future<void> _choisirDate() async {
    final choisie = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (choisie == null || !mounted) return;

    _date = DateTime(choisie.year, choisie.month, choisie.day);
    _remplirFormulaire();
  }

  void _aujourdhui() {
    final now = DateTime.now();
    _date = DateTime(now.year, now.month, now.day);
    _remplirFormulaire();
  }

  void _modifierNote(NoteCours note) {
    _date = note.dateNote;
    _remplirFormulaire();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Note du ${_dateTexte(note.dateNote)} chargée : modifiez-la ci-dessus'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ========== ENREGISTREMENT / SUPPRESSION ==========
  Future<void> _enregistrer() async {
    final cours = _coursChoisi;
    if (cours?.idCours == null) return;

    final fait = _faitCtrl.text.trim();
    final aVenir = _aVenirCtrl.text.trim();

    if (fait.isEmpty && aVenir.isEmpty) {
      _afficher('Écrivez ce qui a été fait et/ou ce qui est prévu', erreur: true);
      return;
    }

    final erreur = await _vm.enregistrer(
      idCours: cours!.idCours!,
      date: _date,
      fait: fait.isEmpty ? null : fait,
      aVenir: aVenir.isEmpty ? null : aVenir,
    );

    if (!mounted) return;
    _afficher(
      erreur ?? 'Note du ${_dateTexte(_date)} enregistrée',
      erreur: erreur != null,
    );
  }

  Future<void> _supprimer(NoteCours note) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette note ?'),
        content: Text('Note du ${_dateTexte(note.dateNote)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirme != true || !mounted) return;

    final erreur = await _vm.supprimer(note);
    if (!mounted) return;

    if (erreur == null && _vm.noteDu(_date) == null) {
      _faitCtrl.clear();
      _aVenirCtrl.clear();
    }
    _afficher(erreur ?? 'Note supprimée', erreur: erreur != null);
  }

  void _afficher(String message, {bool erreur = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: erreur ? Colors.red : _vert,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ========== BUILD ==========
  @override
  Widget build(BuildContext context) {
    final coursVM = context.watch<CoursViewModel>();

    final mesCours = coursVM.cours
        .where((c) =>
            c.idCours != null &&
            profCorrespondAuCompte(
              c.prof,
              email: widget.userEmail,
              nom: widget.userName,
            ))
        .toList()
      ..sort((a, b) => _libelleCours(a, coursVM).compareTo(_libelleCours(b, coursVM)));

    // Premier cours choisi automatiquement
    if (_coursChoisi == null && mesCours.isNotEmpty && !_selectionEnCours) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _coursChoisi == null) _choisirCours(mesCours.first);
      });
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              if (mesCours.isEmpty)
                _buildAucunCours()
              else
                ListenableBuilder(
                  listenable: _vm,
                  builder: (context, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSelecteurCours(mesCours, coursVM),
                      const SizedBox(height: 20),
                      if (_vm.erreur != null) _buildErreur(_vm.erreur!),
                      if (_vm.prochainSujet != null) ...[
                        _buildProchainSujet(_vm.prochainSujet!),
                        const SizedBox(height: 20),
                      ],
                      _buildFormulaire(),
                      const SizedBox(height: 28),
                      _buildHistorique(),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ========== EN-TÊTE ==========
  Widget _buildHeader() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Notes de cours',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: _texte),
        ),
        SizedBox(height: 4),
        Text(
          'Notez ce que vous avez fait et préparez la suite',
          style: TextStyle(fontSize: 14, color: _gris),
        ),
      ],
    );
  }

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
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _texte),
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

  Widget _buildErreur(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message, style: const TextStyle(color: Colors.red)),
    );
  }

  // ========== CHOIX DU COURS ==========
  Widget _buildSelecteurCours(List<Cours> mesCours, CoursViewModel coursVM) {
    final cours = _coursChoisi;
    final total = cours?.matiere?.heureTotale ?? 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _carte(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mon cours',
            style: TextStyle(fontWeight: FontWeight.w600, color: _texte),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            value: mesCours.any((c) => c.idCours == cours?.idCours) ? cours?.idCours : null,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
              prefixIcon: Icon(Icons.menu_book),
            ),
            items: mesCours
                .map(
                  (c) => DropdownMenuItem<int>(
                    value: c.idCours,
                    child: Text(_libelleCours(c, coursVM), overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (id) {
              if (id == null) return;
              _choisirCours(mesCours.firstWhere((c) => c.idCours == id));
            },
          ),
          if (cours != null && total > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (cours.progression / 100).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: const Color(0xFFE2E8F0),
                valueColor: const AlwaysStoppedAnimation<Color>(_vert),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_formatHeures(cours.cumul)} effectuées sur ${total}h '
              '(${cours.progression.toStringAsFixed(0)} %)',
              style: const TextStyle(fontSize: 12, color: _gris),
            ),
          ],
        ],
      ),
    );
  }

  // ========== PROCHAIN SUJET ==========
  Widget _buildProchainSujet(NoteCours note) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _orange.withOpacity(0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _orange.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb, color: _orange),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Prochain sujet prévu (note du ${_dateTexte(note.dateNote)})',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: _texte),
                ),
                const SizedBox(height: 6),
                Text(note.aVenir ?? '', style: const TextStyle(color: _texte)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== FORMULAIRE ==========
  Widget _buildFormulaire() {
    final existante = _vm.noteDu(_date);
    final occupe = _vm.enregistrement || _vm.chargement;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _carte(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.edit_note, color: _rose),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _estAujourdhui(_date) ? 'Ma note d\'aujourd\'hui' : 'Ma note du ${_jourEtDate(_date)}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _texte,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: occupe ? null : _choisirDate,
                icon: const Icon(Icons.event, size: 18),
                label: Text(_jourEtDate(_date)),
              ),
              if (!_estAujourdhui(_date))
                TextButton(
                  onPressed: occupe ? null : _aujourdhui,
                  child: const Text('Aujourd\'hui'),
                ),
              if (existante != null)
                const Text(
                  'Une note existe déjà à cette date : elle sera remplacée',
                  style: TextStyle(fontSize: 12, color: _gris),
                ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _faitCtrl,
            enabled: !occupe,
            minLines: 4,
            maxLines: 10,
            maxLength: 5000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Ce que j\'ai fait',
              hintText: 'Chapitres traités, exercices, TP, difficultés rencontrées…',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
              prefixIcon: Padding(
                padding: EdgeInsets.only(bottom: 70),
                child: Icon(Icons.check_circle_outline, color: _vert),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _aVenirCtrl,
            enabled: !occupe,
            minLines: 3,
            maxLines: 8,
            maxLength: 5000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'À prévoir (prochaine séance, à apprendre)',
              hintText: 'Prochain sujet, notions à préparer, matériel à apporter…',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
              prefixIcon: Padding(
                padding: EdgeInsets.only(bottom: 50),
                child: Icon(Icons.lightbulb_outline, color: _orange),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: occupe ? null : _enregistrer,
                icon: _vm.enregistrement
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save),
                label: const Text('Enregistrer la note'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _rose,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                ),
              ),
              if (existante != null) ...[
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: occupe ? null : () => _supprimer(existante),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  label: const Text('Supprimer', style: TextStyle(color: Colors.red)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ========== HISTORIQUE ==========
  Widget _buildHistorique() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.history, color: _rose, size: 24),
            SizedBox(width: 12),
            Text(
              'Mes notes précédentes',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _texte),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_vm.chargement)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_vm.notes.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: _carte(),
            child: const Column(
              children: [
                Icon(Icons.note_alt_outlined, size: 36, color: Color(0xFFCBD5E1)),
                SizedBox(height: 8),
                Text(
                  'Aucune note pour ce cours pour le moment',
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
              ],
            ),
          )
        else
          ..._vm.notes.map(_buildCarteNote),
      ],
    );
  }

  Widget _buildCarteNote(NoteCours note) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _carte(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note, size: 18, color: _bleu),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _jourEtDate(note.dateNote),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: _texte,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Modifier',
                onPressed: () => _modifierNote(note),
                icon: const Icon(Icons.edit, size: 18, color: _bleu),
              ),
              IconButton(
                tooltip: 'Supprimer',
                onPressed: () => _supprimer(note),
                icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
              ),
            ],
          ),
          if (note.aDuFait) ...[
            const SizedBox(height: 6),
            _ligneNote(Icons.check_circle_outline, _vert, 'Fait', note.fait!),
          ],
          if (note.aDuAVenir) ...[
            const SizedBox(height: 10),
            _ligneNote(Icons.lightbulb_outline, _orange, 'À prévoir', note.aVenir!),
          ],
        ],
      ),
    );
  }

  Widget _ligneNote(IconData icone, Color couleur, String titre, String texte) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, size: 18, color: couleur),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titre,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: couleur),
              ),
              const SizedBox(height: 2),
              Text(texte, style: const TextStyle(color: _texte)),
            ],
          ),
        ),
      ],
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