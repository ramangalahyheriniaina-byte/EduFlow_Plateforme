// Page « Notes des profs » : réservée à l'administrateur, en LECTURE SEULE.
//
// À gauche, la liste des professeurs (avec leur photo si leur compte en a une) ;
// un clic sur un professeur affiche ses notes « ce qui a été fait ».
// L'administrateur ne voit jamais « à prévoir » et ne peut rien modifier :
// ces règles sont aussi appliquées par le serveur.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../auth/services/profil_service.dart';
import '../../../../core/widgets/avatar_utilisateur.dart';
import '../../cours/models/prof_model.dart';
import '../../cours/view_models/cours_view_model.dart';
import '../models/note_lecture_model.dart';
import '../view_model/notes_profs_view_model.dart';

class NotesProfsView extends StatefulWidget {
  const NotesProfsView({super.key});

  @override
  State<NotesProfsView> createState() => _NotesProfsViewState();
}

class _NotesProfsViewState extends State<NotesProfsView> {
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

  final NotesProfsViewModel _vm = NotesProfsViewModel();

  Prof? _profChoisi;
  int? _filtreCours; // null : tous les cours
  String _recherche = '';

  // Photos de profil des professeurs (clé : email)
  Map<String, String> _photos = {};
  String _signaturePhotos = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _vm.chargerResume();
    });
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  // ========== OUTILS ==========
  String _deuxChiffres(int n) => n.toString().padLeft(2, '0');

  String _dateTexte(DateTime d) =>
      '${_deuxChiffres(d.day)}/${_deuxChiffres(d.month)}/${d.year}';

  String _jourEtDate(DateTime d) => '${_jours[d.weekday - 1]} ${_dateTexte(d)}';

  String _sansAccents(String texte) {
    const accents = {
      'à': 'a', 'â': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i',
      'ô': 'o', 'ö': 'o',
      'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c',
    };
    final buffer = StringBuffer();
    for (final c in texte.toLowerCase().split('')) {
      buffer.write(accents[c] ?? c);
    }
    return buffer.toString();
  }

  void _chargerPhotos(CoursViewModel coursVM) {
    final emails = coursVM.profs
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
        if (mounted) setState(() => _photos = photos);
      } catch (e) {
        print('Photos des professeurs non chargées: $e');
      }
    });
  }

  String? _photoDe(Prof prof) => _photos[(prof.email ?? '').trim().toLowerCase()];

  void _choisirProf(Prof prof) {
    if (prof.idProf == null) return;
    setState(() {
      _profChoisi = prof;
      _filtreCours = null;
    });
    _vm.chargerNotes(prof.idProf!);
  }

  void _retourListe() {
    setState(() => _profChoisi = null);
    _vm.oublierProf();
  }

  // ========== BUILD ==========
  @override
  Widget build(BuildContext context) {
    final coursVM = context.watch<CoursViewModel>();
    _chargerPhotos(coursVM);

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
                _buildHeader(),
                const SizedBox(height: 20),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, contraintes) {
                      final large = contraintes.maxWidth >= 900;

                      if (large) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 360, child: _buildListeProfs(coursVM)),
                            const SizedBox(width: 20),
                            Expanded(child: _buildDetail(large: true)),
                          ],
                        );
                      }

                      // Écran étroit : la liste, puis le détail du professeur choisi
                      return _profChoisi == null
                          ? _buildListeProfs(coursVM)
                          : _buildDetail(large: false);
                    },
                  ),
                ),
              ],
            ),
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
          'Notes des professeurs',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: _texte),
        ),
        SizedBox(height: 4),
        Text(
          'Ce que chaque professeur a fait pendant ses cours (lecture seule)',
          style: TextStyle(fontSize: 14, color: _gris),
        ),
      ],
    );
  }

  // ========== LISTE DES PROFESSEURS ==========
  Widget _buildListeProfs(CoursViewModel coursVM) {
    final recherche = _sansAccents(_recherche.trim());

    final profs = coursVM.profs
        .where((p) => p.idProf != null)
        .where((p) => recherche.isEmpty || _sansAccents(p.nomProf).contains(recherche))
        .toList()
      ..sort((a, b) => _sansAccents(a.nomProf).compareTo(_sansAccents(b.nomProf)));

    return Container(
      decoration: _carte(),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              onChanged: (v) => setState(() => _recherche = v),
              decoration: const InputDecoration(
                hintText: 'Rechercher un professeur',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          if (_vm.chargementResume) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: profs.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Aucun professeur',
                        style: TextStyle(color: Color(0xFF94A3B8)),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: profs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) => _buildLigneProf(profs[i]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildLigneProf(Prof prof) {
    final resume = _vm.resume[prof.idProf];
    final nb = resume?.nbNotes ?? 0;
    final choisi = _profChoisi?.idProf == prof.idProf;

    String sousTitre;
    if (nb == 0) {
      sousTitre = 'Aucune note';
    } else {
      final derniere = resume?.derniereNote;
      sousTitre = '$nb note${nb > 1 ? 's' : ''}'
          '${derniere != null ? ' · dernière le ${_dateTexte(derniere)}' : ''}';
    }

    return Material(
      color: choisi ? _bleu.withOpacity(0.10) : Colors.transparent,
      child: ListTile(
        onTap: () => _choisirProf(prof),
        leading: AvatarUtilisateur(
          photo: _photoDe(prof),
          nom: prof.nomProf,
          rayon: 22,
          fond: _bleu,
        ),
        title: Text(
          prof.nomProf,
          style: const TextStyle(fontWeight: FontWeight.w600, color: _texte),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sousTitre, style: TextStyle(fontSize: 12, color: nb == 0 ? _gris : _vert)),
            if (!prof.aUnEmail)
              const Text(
                'Compte non lié (email manquant)',
                style: TextStyle(fontSize: 11, color: _orange),
              ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right, color: _gris),
      ),
    );
  }

  // ========== DÉTAIL D'UN PROFESSEUR ==========
  Widget _buildDetail({required bool large}) {
    final prof = _profChoisi;

    if (prof == null) {
      return Container(
        width: double.infinity,
        decoration: _carte(),
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.touch_app, size: 44, color: Color(0xFFCBD5E1)),
                SizedBox(height: 12),
                Text(
                  'Choisissez un professeur dans la liste pour voir ses notes',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Cours présents dans les notes (pour le filtre)
    final Map<int, String> cours = {};
    for (final n in _vm.notes) {
      cours[n.idCours] = n.libelleCours;
    }
    final notes = _filtreCours == null
        ? _vm.notes
        : _vm.notes.where((n) => n.idCours == _filtreCours).toList();

    return Container(
      width: double.infinity,
      decoration: _carte(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête du professeur
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                if (!large)
                  IconButton(
                    tooltip: 'Retour à la liste',
                    onPressed: _retourListe,
                    icon: const Icon(Icons.arrow_back),
                  ),
                AvatarUtilisateur(
                  photo: _photoDe(prof),
                  nom: prof.nomProf,
                  rayon: 28,
                  fond: _bleu,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prof.nomProf,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: _texte,
                        ),
                      ),
                      if (prof.aUnEmail)
                        Text(prof.email!, style: const TextStyle(fontSize: 13, color: _gris)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _gris.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline, size: 14, color: _gris),
                      SizedBox(width: 4),
                      Text('Lecture seule', style: TextStyle(fontSize: 12, color: _gris)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Filtre par cours
          if (cours.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              child: DropdownButtonFormField<int?>(
                value: _filtreCours,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Cours',
                  border: OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: Icon(Icons.filter_list),
                ),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Tous les cours')),
                  ...cours.entries.map(
                    (e) => DropdownMenuItem<int?>(
                      value: e.key,
                      child: Text(e.value, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _filtreCours = v),
              ),
            ),

          // Notes
          Expanded(child: _buildNotes(notes)),
        ],
      ),
    );
  }

  Widget _buildNotes(List<NoteLecture> notes) {
    if (_vm.chargementNotes) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_vm.erreur != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_vm.erreur!, style: const TextStyle(color: Colors.red)),
        ),
      );
    }

    if (notes.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.note_alt_outlined, size: 40, color: Color(0xFFCBD5E1)),
              SizedBox(height: 8),
              Text(
                'Ce professeur n\'a pas encore écrit de note',
                style: TextStyle(color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(18),
      itemCount: notes.length,
      itemBuilder: (context, i) => _buildCarteNote(notes[i]),
    );
  }

  Widget _buildCarteNote(NoteLecture note) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: _rose.withOpacity(0.8), width: 4)),
      ),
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
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _bleu.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    note.libelleCours,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _bleu,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle_outline, size: 18, color: _vert),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ce qui a été fait',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _vert,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(note.fait, style: const TextStyle(color: _texte)),
                  ],
                ),
              ),
            ],
          ),
        ],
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