// Fenêtre d'ajout / de modification d'un étudiant.
//
// Ajout manuel : inscription tardive, étudiant absent du PDF…
// Modification : changement de filière ou de classe, départ, réintégration…
// Chaque changement est conservé dans l'historique de l'étudiant.
import 'package:flutter/material.dart';

import '../../cours/models/classe_model.dart';
import '../models/etudiant_model.dart';
import '../view_model/etudiants_view_model.dart';

class EtudiantFormDialog extends StatefulWidget {
  final EtudiantsViewModel viewModel;
  final List<Classe> classes;
  final Etudiant? etudiant; // null : ajout

  const EtudiantFormDialog({
    super.key,
    required this.viewModel,
    required this.classes,
    this.etudiant,
  });

  @override
  State<EtudiantFormDialog> createState() => _EtudiantFormDialogState();
}

class _EtudiantFormDialogState extends State<EtudiantFormDialog> {
  static const _couleur = Color(0xFF2D7A8F);

  final _nomCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _filiereCtrl = TextEditingController();

  int? _idClasse;
  String _statut = 'actif';
  bool _enregistrement = false;
  String? _erreur;

  bool get _modification => widget.etudiant != null;

  @override
  void initState() {
    super.initState();
    final e = widget.etudiant;
    if (e != null) {
      _nomCtrl.text = e.nomComplet;
      _emailCtrl.text = e.email ?? '';
      _filiereCtrl.text = e.filiere ?? '';
      _idClasse = e.idClasse;
      _statut = e.statut;
    }
  }

  @override
  void dispose() {
    _nomCtrl.dispose();
    _emailCtrl.dispose();
    _filiereCtrl.dispose();
    super.dispose();
  }

  String? _valider() {
    final nom = _nomCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    if (nom.length < 2) return 'Le nom complet est obligatoire';
    if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Adresse email invalide';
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
    final email = _emailCtrl.text.trim().toLowerCase();
    final filiere = _filiereCtrl.text.trim();

    final String? erreur;
    if (_modification) {
      erreur = await widget.viewModel.modifier(
        widget.etudiant!,
        nomComplet: nom,
        email: email.isEmpty ? null : email,
        filiere: filiere.isEmpty ? null : filiere,
        idClasse: _idClasse,
        statut: _statut,
      );
    } else {
      erreur = await widget.viewModel.creer(
        nomComplet: nom,
        email: email.isEmpty ? null : email,
        filiere: filiere.isEmpty ? null : filiere,
        idClasse: _idClasse,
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
        content: Text(_modification ? 'Étudiant modifié : $nom' : 'Étudiant ajouté : $nom'),
        backgroundColor: _couleur,
      ),
    );
  }

  InputDecoration _champ(String label, IconData icone) {
    return InputDecoration(
      labelText: label,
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
          const Icon(Icons.school, color: _couleur),
          const SizedBox(width: 12),
          Text(_modification ? 'Modifier l\'étudiant' : 'Ajouter un étudiant'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_modification)
                const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: Text(
                    'Pour un étudiant inscrit en cours d\'année ou absent du PDF.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF718096)),
                  ),
                ),
              TextField(
                controller: _nomCtrl,
                enabled: !_enregistrement,
                textCapitalization: TextCapitalization.words,
                decoration: _champ('Nom complet *', Icons.person),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailCtrl,
                enabled: !_enregistrement,
                keyboardType: TextInputType.emailAddress,
                decoration: _champ('Email', Icons.email_outlined),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  'L\'email relie l\'étudiant à son compte : il retrouve ainsi '
                  'l\'emploi du temps de sa classe.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF718096)),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _filiereCtrl,
                enabled: !_enregistrement,
                textCapitalization: TextCapitalization.sentences,
                decoration: _champ('Filière', Icons.account_tree_outlined),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                value: widget.classes.any((c) => c.idClasse == _idClasse) ? _idClasse : null,
                isExpanded: true,
                decoration: _champ('Classe / niveau', Icons.class_outlined),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Aucune classe')),
                  ...widget.classes.map(
                    (c) => DropdownMenuItem<int?>(value: c.idClasse, child: Text(c.nomClasse)),
                  ),
                ],
                onChanged: _enregistrement ? null : (v) => setState(() => _idClasse = v),
              ),
              if (_modification) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _statut,
                  isExpanded: true,
                  decoration: _champ('Statut', Icons.flag_outlined),
                  items: const [
                    DropdownMenuItem(value: 'actif', child: Text('Actif')),
                    DropdownMenuItem(value: 'quitte', child: Text('Parti (a quitté)')),
                  ],
                  onChanged: _enregistrement
                      ? null
                      : (v) => setState(() => _statut = v ?? 'actif'),
                ),
              ],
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
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(_modification ? 'Enregistrer' : 'Ajouter'),
        ),
      ],
    );
  }
}