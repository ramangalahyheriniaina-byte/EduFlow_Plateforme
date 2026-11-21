// Panneau « Infos » : photo du groupe, règles automatiques, membres et actions.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/messenger_models.dart';
import '../view_model/messenger_view_model.dart';
import 'messenger_avatars.dart';
import 'messenger_style.dart';

class PanneauInfos extends StatefulWidget {
  final bool estAdmin;
  final VoidCallback onFermer;
  final VoidCallback onModifierMembres;
  final VoidCallback onModifierInfos;
  final VoidCallback onSupprimer;

  const PanneauInfos({
    super.key,
    required this.estAdmin,
    required this.onFermer,
    required this.onModifierMembres,
    required this.onModifierInfos,
    required this.onSupprimer,
  });

  @override
  State<PanneauInfos> createState() => _PanneauInfosState();
}

class _PanneauInfosState extends State<PanneauInfos> {
  final TextEditingController _recherche = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Les membres d'un groupe par classe évoluent : on relit le détail à l'ouverture
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MessengerViewModel>().rafraichirDetail();
    });
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MessengerViewModel>();
    final conv = vm.ouverte;

    return Container(
      color: MsgStyle.carte,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Infos',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: MsgStyle.texte),
                  ),
                ),
                IconButton(
                  tooltip: 'Fermer',
                  onPressed: widget.onFermer,
                  icon: const Icon(Icons.close_rounded, color: MsgStyle.gris),
                ),
              ],
            ),
          ),
          Expanded(
            child: conv == null
                ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
                : _contenu(vm, conv),
          ),
        ],
      ),
    );
  }

  Widget _contenu(MessengerViewModel vm, Conversation conv) {
    final q = MsgStyle.sansAccents(_recherche.text.trim());
    final membres = conv.membres
        .where((m) => q.isEmpty || MsgStyle.sansAccents(m.nom).contains(q))
        .toList();

    final admins = membres.where((m) => m.role == 'admin').toList();
    final profs = membres.where((m) => m.role == 'prof').toList();
    final etudiants = membres.where((m) => m.role == 'etudiant').toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        const SizedBox(height: 8),
        Center(child: AvatarConversation(conversation: conv, taille: 88)),
        const SizedBox(height: 14),
        Text(
          conv.nom,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: MsgStyle.texte),
        ),
        const SizedBox(height: 4),
        Text(
          conv.estDirect
              ? MsgStyle.libelleRole(conv.interlocuteurRole)
              : 'Groupe · ${conv.nbMembres} membres',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: MsgStyle.gris),
        ),
        if ((conv.description ?? '').isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            conv.description!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13.5, height: 1.4, color: MsgStyle.texte),
          ),
        ],
        if (conv.estGroupe && widget.estAdmin) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _Action(
                  icone: Icons.group_add_rounded,
                  texte: 'Membres',
                  onTap: widget.onModifierMembres,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Action(
                  icone: Icons.edit_rounded,
                  texte: 'Modifier',
                  onTap: widget.onModifierInfos,
                ),
              ),
            ],
          ),
        ],
        if (conv.automatique) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: MsgStyle.bleuPale,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 16, color: MsgStyle.bleu),
                    SizedBox(width: 6),
                    Text(
                      'Mis à jour automatiquement',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: MsgStyle.bleu,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Quand un étudiant ou un professeur rejoint ou quitte ces classes, le groupe suit.',
                  style: TextStyle(fontSize: 12.5, height: 1.35, color: MsgStyle.gris),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in conv.sources)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          s.libelle ?? '',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: MsgStyle.texte,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (conv.estGroupe) ...[
          const SizedBox(height: 20),
          if (conv.membres.length > 10)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: _recherche,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Chercher un membre',
                  hintStyle: const TextStyle(color: MsgStyle.grisClair, fontSize: 13.5),
                  prefixIcon: const Icon(Icons.search_rounded, size: 20, color: MsgStyle.grisClair),
                  filled: true,
                  fillColor: MsgStyle.fond,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          _groupe('Administration', admins, vm),
          _groupe('Professeurs', profs, vm),
          _groupe('Étudiants', etudiants, vm),
          if (widget.estAdmin) ...[
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: widget.onSupprimer,
              style: OutlinedButton.styleFrom(
                foregroundColor: MsgStyle.danger,
                side: const BorderSide(color: Color(0xFFFECACA)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('Supprimer le groupe'),
            ),
          ],
        ] else ...[
          const SizedBox(height: 20),
          for (final m in conv.membres) _ligneMembre(m, vm),
          if (widget.estAdmin) ...[
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: widget.onSupprimer,
              style: OutlinedButton.styleFrom(
                foregroundColor: MsgStyle.danger,
                side: const BorderSide(color: Color(0xFFFECACA)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('Supprimer la discussion'),
            ),
          ],
        ],
      ],
    );
  }

  Widget _groupe(String titre, List<MembreGroupe> membres, MessengerViewModel vm) {
    if (membres.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Text(
            '${titre.toUpperCase()} · ${membres.length}',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: MsgStyle.grisClair,
            ),
          ),
        ),
        for (final m in membres) _ligneMembre(m, vm),
      ],
    );
  }

  Widget _ligneMembre(MembreGroupe m, MessengerViewModel vm) {
    final moi = vm.estMoi(m.email);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          AvatarPersonneMsg(email: m.email, nom: m.nom, taille: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  moi ? '${m.nom} (vous)' : m.nom,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: MsgStyle.texte,
                  ),
                ),
                Text(
                  m.email,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: MsgStyle.grisClair),
                ),
              ],
            ),
          ),
          if (m.origine == 'auto')
            const Tooltip(
              message: 'Ajouté automatiquement via une classe',
              child: Icon(Icons.auto_awesome_rounded, size: 15, color: MsgStyle.bleuClair),
            ),
          const SizedBox(width: 6),
          PastilleRole(role: m.role, compact: true),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icone;
  final String texte;
  final VoidCallback onTap;

  const _Action({required this.icone, required this.texte, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: MsgStyle.fond,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icone, color: MsgStyle.bleu, size: 22),
            const SizedBox(height: 4),
            Text(
              texte,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: MsgStyle.bleu,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
