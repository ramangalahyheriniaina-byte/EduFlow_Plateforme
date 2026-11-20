// Import de la liste des étudiants depuis un PDF.
//
// 1. L'administrateur choisit le PDF (nom complet, filière, niveau/classe, email).
// 2. La liste lue s'affiche en APERÇU : rien n'est enregistré à ce stade.
//    Il peut décocher des lignes.
// 3. « Importer » : les étudiants déjà connus (même email) sont mis à jour,
//    les autres sont ajoutés. Personne n'est supprimé ni marqué « parti ».
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../cours/models/classe_model.dart';
import '../models/etudiant_model.dart';
import '../view_model/etudiants_view_model.dart';

enum _Phase { choix, analyse, apercu, envoi, resultat }

class ImportEtudiantsDialog extends StatefulWidget {
  final EtudiantsViewModel viewModel;
  final List<Classe> classes;

  const ImportEtudiantsDialog({
    super.key,
    required this.viewModel,
    required this.classes,
  });

  @override
  State<ImportEtudiantsDialog> createState() => _ImportEtudiantsDialogState();
}

class _LigneApercu {
  final EtudiantAnalyse etudiant;
  final Classe? classe;
  final Etudiant? existant;
  bool selectionne = true;

  _LigneApercu(this.etudiant, this.classe, this.existant);

  bool get nouveau => existant == null;

  bool get modifie {
    final e = existant;
    if (e == null) return false;
    if (etudiant.nomComplet.trim() != e.nomComplet) return true;
    if (etudiant.filiere.isNotEmpty && etudiant.filiere != (e.filiere ?? '')) return true;
    if (classe != null && classe!.idClasse != e.idClasse) return true;
    return false;
  }
}

class _ImportEtudiantsDialogState extends State<ImportEtudiantsDialog> {
  static const _couleur = Color(0xFF2D7A8F);
  static const _vert = Color(0xFF10B981);
  static const _orange = Color(0xFFF59E0B);
  static const _bleu = Color(0xFF629EB9);
  static const _gris = Color(0xFF64748B);

  _Phase _phase = _Phase.choix;
  String? _erreur;
  String _mode = '';
  List<_LigneApercu> _lignes = [];
  ResultatImport? _resultat;

  // ---------- Étape 1 : choix et lecture du PDF ----------
  Future<void> _choisirPdf() async {
    setState(() => _erreur = null);

    try {
      final resultat = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );
      final octets = resultat?.files.single.bytes;
      if (octets == null) return; // annulé
      if (octets.isEmpty) {
        setState(() => _erreur = 'Le fichier PDF est vide');
        return;
      }

      setState(() => _phase = _Phase.analyse);

      final analyse = await widget.viewModel.service.analyserPdf(octets);
      if (!mounted) return;

      if (analyse.etudiants.isEmpty) {
        setState(() {
          _phase = _Phase.choix;
          _erreur = 'Aucun étudiant n\'a été trouvé dans ce PDF.';
        });
        return;
      }

      _preparerApercu(analyse);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.choix;
        _erreur = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _preparerApercu(AnalyseEtudiants analyse) {
    final existants = widget.viewModel.tous;

    String cle(String nom) =>
        (nom.toLowerCase().split(RegExp(r'\s+'))..sort()).join(' ').trim();

    final lignes = analyse.etudiants.map((e) {
      Etudiant? existant;
      if (e.email.isNotEmpty) {
        for (final x in existants) {
          if ((x.email ?? '').toLowerCase() == e.email) {
            existant = x;
            break;
          }
        }
      } else {
        for (final x in existants) {
          if (!x.aUnEmail && cle(x.nomComplet) == cle(e.nomComplet)) {
            existant = x;
            break;
          }
        }
      }
      return _LigneApercu(e, trouverClassePourNiveau(widget.classes, e.niveau), existant);
    }).toList();

    setState(() {
      _mode = analyse.mode;
      _lignes = lignes;
      _phase = _Phase.apercu;
    });
  }

  // ---------- Étape 2 : import ----------
  Future<void> _importer() async {
    final choisis = _lignes.where((l) => l.selectionne).map((l) => l.etudiant).toList();
    if (choisis.isEmpty) return;

    setState(() {
      _phase = _Phase.envoi;
      _erreur = null;
    });

    try {
      final resultat = await widget.viewModel.service.importer(choisis);
      await widget.viewModel.charger();
      if (!mounted) return;
      setState(() {
        _resultat = resultat;
        _phase = _Phase.resultat;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.apercu;
        _erreur = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ---------- Interface ----------
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.upload_file, color: _couleur),
          SizedBox(width: 12),
          Text('Importer la liste des étudiants'),
        ],
      ),
      content: SizedBox(width: 620, child: _contenu()),
      actions: _actions(),
    );
  }

  Widget _contenu() {
    switch (_phase) {
      case _Phase.choix:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choisissez le PDF qui contient la liste : nom complet, filière, '
              'niveau ou classe, et email.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Vous verrez un aperçu avant que quoi que ce soit soit enregistré.',
              style: TextStyle(fontSize: 12, color: _gris),
            ),
            const SizedBox(height: 18),
            Center(
              child: OutlinedButton.icon(
                onPressed: _choisirPdf,
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Choisir un PDF'),
              ),
            ),
            if (_erreur != null) _texteErreur(),
          ],
        );

      case _Phase.analyse:
        return const SizedBox(
          height: 160,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Lecture du PDF en cours…'),
                SizedBox(height: 4),
                Text(
                  'Cela peut prendre une minute si l\'IA est nécessaire.',
                  style: TextStyle(fontSize: 12, color: _gris),
                ),
              ],
            ),
          ),
        );

      case _Phase.apercu:
        return _apercu();

      case _Phase.envoi:
        return const SizedBox(
          height: 140,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Import en cours…'),
              ],
            ),
          ),
        );

      case _Phase.resultat:
        return _bilan();
    }
  }

  Widget _texteErreur() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Text(_erreur!, style: const TextStyle(color: Colors.red, fontSize: 13)),
    );
  }

  // ----- Aperçu -----
  Widget _apercu() {
    final choisies = _lignes.where((l) => l.selectionne).toList();
    final nouveaux = choisies.where((l) => l.nouveau).length;
    final misAJour = choisies.where((l) => !l.nouveau && l.modifie).length;
    final dejaInscrits = choisies.where((l) => !l.nouveau && !l.modifie).length;
    final sansEmail = choisies.where((l) => l.etudiant.email.isEmpty).length;
    final classeInconnue = choisies
        .where((l) => l.etudiant.niveau.isNotEmpty && l.classe == null)
        .length;

    final lecture = _mode == 'tableau'
        ? 'lecture directe du tableau'
        : (_mode == 'ia' ? 'analyse par l\'IA' : 'lecture directe du texte');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_lignes.length} étudiant(s) lu(s) — $lecture',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _puce('$nouveaux nouveau(x)', _vert),
            _puce('$misAJour mise(s) à jour', _bleu),
            _puce('$dejaInscrits déjà inscrit(s)', _gris),
            if (sansEmail > 0) _puce('$sansEmail sans email', _orange),
            if (classeInconnue > 0) _puce('$classeInconnue classe inconnue', Colors.red),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Décochez les lignes à ne pas importer. Les étudiants sans classe '
          'reconnue seront importés sans classe : vous pourrez la choisir ensuite.',
          style: TextStyle(fontSize: 12, color: _gris),
        ),
        const SizedBox(height: 10),
        Container(
          height: 320,
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: ListView.separated(
            itemCount: _lignes.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) => _ligneApercu(_lignes[i]),
          ),
        ),
        if (_erreur != null) _texteErreur(),
      ],
    );
  }

  Widget _puce(String texte, Color couleur) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: couleur.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texte,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: couleur),
      ),
    );
  }

  Widget _ligneApercu(_LigneApercu l) {
    final e = l.etudiant;

    final etiquette = l.nouveau ? 'Nouveau' : (l.modifie ? 'Mise à jour' : 'Déjà inscrit');
    final couleur = l.nouveau ? _vert : (l.modifie ? _bleu : _gris);

    final morceaux = <String>[
      if (e.filiere.isNotEmpty) e.filiere,
      if (e.niveau.isNotEmpty) '${e.niveau} → ${l.classe?.nomClasse ?? 'classe inconnue'}',
    ];

    return CheckboxListTile(
      dense: true,
      value: l.selectionne,
      onChanged: (v) => setState(() => l.selectionne = v ?? true),
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(e.nomComplet, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (morceaux.isNotEmpty)
            Text(
              morceaux.join(' · '),
              style: TextStyle(
                fontSize: 12,
                color: (e.niveau.isNotEmpty && l.classe == null) ? Colors.red : _gris,
              ),
            ),
          Text(
            e.email.isEmpty ? 'Email manquant' : e.email,
            style: TextStyle(fontSize: 12, color: e.email.isEmpty ? _orange : _gris),
          ),
        ],
      ),
      secondary: _puce(etiquette, couleur),
    );
  }

  // ----- Bilan -----
  Widget _bilan() {
    final r = _resultat!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(Icons.check_circle, color: _vert),
            SizedBox(width: 8),
            Text('Import terminé', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _puce('${r.crees} ajouté(s)', _vert),
            _puce('${r.misAJour} mis à jour', _bleu),
            _puce('${r.inchanges} inchangé(s)', _gris),
            if (r.ignores > 0) _puce('${r.ignores} ignoré(s)', _orange),
          ],
        ),
        if (r.avertissements.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('À vérifier :', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 180),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: r.avertissements
                    .map(
                      (a) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $a', style: const TextStyle(fontSize: 13, color: _orange)),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _actions() {
    switch (_phase) {
      case _Phase.choix:
        return [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        ];
      case _Phase.analyse:
      case _Phase.envoi:
        return const [];
      case _Phase.apercu:
        final nb = _lignes.where((l) => l.selectionne).length;
        return [
          TextButton(
            onPressed: () => setState(() {
              _phase = _Phase.choix;
              _lignes = [];
            }),
            child: const Text('Changer de PDF'),
          ),
          ElevatedButton(
            onPressed: nb == 0 ? null : _importer,
            style: ElevatedButton.styleFrom(backgroundColor: _couleur),
            child: Text('Importer $nb étudiant${nb > 1 ? 's' : ''}'),
          ),
        ];
      case _Phase.resultat:
        return [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(backgroundColor: _couleur),
            child: const Text('Fermer'),
          ),
        ];
    }
  }
}