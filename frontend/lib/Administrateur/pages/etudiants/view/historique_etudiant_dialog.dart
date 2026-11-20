// Historique des changements d'un étudiant (inscription, filière, classe, départ…).
import 'package:flutter/material.dart';

import '../models/etudiant_model.dart';
import '../view_model/etudiants_view_model.dart';

class HistoriqueEtudiantDialog extends StatelessWidget {
  final EtudiantsViewModel viewModel;
  final Etudiant etudiant;

  const HistoriqueEtudiantDialog({
    super.key,
    required this.viewModel,
    required this.etudiant,
  });

  String _deux(int n) => n.toString().padLeft(2, '0');

  String _dateTexte(DateTime? d) {
    if (d == null) return '';
    return '${_deux(d.day)}/${_deux(d.month)}/${d.year} ${_deux(d.hour)}:${_deux(d.minute)}';
  }

  (IconData, Color, String) _style(String type) {
    switch (type) {
      case 'inscription':
        return (Icons.how_to_reg, const Color(0xFF10B981), 'Inscription');
      case 'changement_filiere':
        return (Icons.account_tree, const Color(0xFF629EB9), 'Changement de filière');
      case 'changement_classe':
        return (Icons.swap_horiz, const Color(0xFF629EB9), 'Changement de classe');
      case 'depart':
        return (Icons.logout, const Color(0xFFEF4444), 'Départ');
      case 'reintegration':
        return (Icons.login, const Color(0xFF10B981), 'Réintégration');
      default:
        return (Icons.edit, const Color(0xFF64748B), 'Modification');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.history, color: Color(0xFF2D7A8F)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Historique — ${etudiant.nomComplet}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        height: 360,
        child: FutureBuilder<List<HistoriqueEtudiant>>(
          future: viewModel.service.historique(etudiant.idEtudiant),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  snapshot.error.toString().replaceFirst('Exception: ', ''),
                  style: const TextStyle(color: Colors.red),
                ),
              );
            }

            final lignes = snapshot.data ?? [];
            if (lignes.isEmpty) {
              return const Center(
                child: Text('Aucun changement enregistré', style: TextStyle(color: Color(0xFF94A3B8))),
              );
            }

            return ListView.separated(
              itemCount: lignes.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final l = lignes[i];
                final (icone, couleur, titre) = _style(l.type);
                return ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: couleur.withOpacity(0.12),
                    child: Icon(icone, size: 16, color: couleur),
                  ),
                  title: Text(titre, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(l.detail ?? ''),
                  trailing: Text(
                    _dateTexte(l.date),
                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }
}