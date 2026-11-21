// Colonne de gauche : titre, recherche, filtres et liste des conversations.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/messenger_models.dart';
import '../view_model/messenger_view_model.dart';
import 'messenger_avatars.dart';
import 'messenger_style.dart';

class PanneauConversations extends StatefulWidget {
  final int? idOuverte;
  final bool peutCreer;
  final ValueChanged<int> onChoisir;
  final VoidCallback onNouveauGroupe;
  final VoidCallback onNouveauDirect;

  const PanneauConversations({
    super.key,
    required this.idOuverte,
    required this.peutCreer,
    required this.onChoisir,
    required this.onNouveauGroupe,
    required this.onNouveauDirect,
  });

  @override
  State<PanneauConversations> createState() => _PanneauConversationsState();
}

enum _Filtre { tous, groupes, directs, nonLus }

class _PanneauConversationsState extends State<PanneauConversations> {
  final TextEditingController _recherche = TextEditingController();
  _Filtre _filtre = _Filtre.tous;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  List<Conversation> _filtrer(List<Conversation> toutes) {
    final q = MsgStyle.sansAccents(_recherche.text.trim());
    return toutes.where((c) {
      switch (_filtre) {
        case _Filtre.groupes:
          if (!c.estGroupe) return false;
          break;
        case _Filtre.directs:
          if (!c.estDirect) return false;
          break;
        case _Filtre.nonLus:
          if (c.nonLus == 0) return false;
          break;
        case _Filtre.tous:
          break;
      }
      if (q.isEmpty) return true;
      final texte = MsgStyle.sansAccents('${c.nom} ${c.dernierMessage?.contenu ?? ''}');
      return texte.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MessengerViewModel>();
    final liste = _filtrer(vm.conversations);

    return Container(
      color: MsgStyle.carte,
      child: Column(
        children: [
          _entete(),
          _barreRecherche(),
          _filtres(vm),
          const SizedBox(height: 6),
          Expanded(child: _corps(vm, liste)),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ haut
  Widget _entete() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 14, 10),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Messages',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: MsgStyle.texte,
                letterSpacing: -0.4,
              ),
            ),
          ),
          if (widget.peutCreer)
            PopupMenuButton<String>(
              tooltip: 'Nouvelle discussion',
              offset: const Offset(0, 46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              onSelected: (v) {
                if (v == 'groupe') widget.onNouveauGroupe();
                if (v == 'direct') widget.onNouveauDirect();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'groupe',
                  child: _ItemMenu(
                    icone: Icons.group_add_rounded,
                    titre: 'Nouveau groupe',
                    sousTitre: 'Par classe, niveau ou personne',
                  ),
                ),
                PopupMenuItem(
                  value: 'direct',
                  child: _ItemMenu(
                    icone: Icons.person_add_alt_1_rounded,
                    titre: 'Message direct',
                    sousTitre: 'Écrire à une seule personne',
                  ),
                ),
              ],
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  gradient: MsgStyle.degrade,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Color(0x334F8CA8), blurRadius: 10, offset: Offset(0, 4)),
                  ],
                ),
                child: const Icon(Icons.add_comment_rounded, color: Colors.white, size: 21),
              ),
            ),
        ],
      ),
    );
  }

  Widget _barreRecherche() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: TextField(
        controller: _recherche,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Rechercher une discussion',
          hintStyle: const TextStyle(color: MsgStyle.grisClair, fontSize: 14),
          prefixIcon: const Icon(Icons.search_rounded, color: MsgStyle.grisClair, size: 21),
          suffixIcon: _recherche.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: MsgStyle.grisClair,
                  onPressed: () => setState(_recherche.clear),
                ),
          filled: true,
          fillColor: MsgStyle.fond,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _filtres(MessengerViewModel vm) {
    final nonLus = vm.conversations.where((c) => c.nonLus > 0).length;

    Widget puce(String texte, _Filtre valeur, {int? compteur}) {
      final actif = _filtre == valeur;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _filtre = valeur),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: actif ? MsgStyle.bleuPale : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: actif ? MsgStyle.bleuClair : MsgStyle.bordure),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  texte,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: actif ? FontWeight.w700 : FontWeight.w500,
                    color: actif ? MsgStyle.bleu : MsgStyle.gris,
                  ),
                ),
                if (compteur != null && compteur > 0) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$compteur',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: MsgStyle.bleu,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          puce('Tous', _Filtre.tous),
          puce('Groupes', _Filtre.groupes),
          puce('Directs', _Filtre.directs),
          puce('Non lus', _Filtre.nonLus, compteur: nonLus),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ corps
  Widget _corps(MessengerViewModel vm, List<Conversation> liste) {
    if (!vm.listeChargee && vm.chargementListe) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 3,
          valueColor: AlwaysStoppedAnimation<Color>(MsgStyle.bleuClair),
        ),
      );
    }

    if (!vm.listeChargee && vm.erreurListe != null) {
      return _Message(
        icone: Icons.cloud_off_rounded,
        titre: 'Connexion impossible',
        texte: vm.erreurListe!,
        action: TextButton.icon(
          onPressed: () => vm.chargerListe(),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Réessayer'),
        ),
      );
    }

    if (vm.conversations.isEmpty) {
      return _Message(
        icone: Icons.forum_rounded,
        titre: 'Aucune discussion',
        texte: widget.peutCreer
            ? 'Créez un groupe en choisissant simplement une classe : les étudiants et les professeurs sont ajoutés automatiquement.'
            : 'Vous n’avez pas encore de discussion.',
        action: widget.peutCreer
            ? FilledButton.icon(
                onPressed: widget.onNouveauGroupe,
                style: FilledButton.styleFrom(backgroundColor: MsgStyle.bleu),
                icon: const Icon(Icons.group_add_rounded, size: 19),
                label: const Text('Créer un groupe'),
              )
            : null,
      );
    }

    if (liste.isEmpty) {
      return const _Message(
        icone: Icons.search_off_rounded,
        titre: 'Aucun résultat',
        texte: 'Essayez un autre mot ou un autre filtre.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      itemCount: liste.length,
      itemBuilder: (context, i) {
        final c = liste[i];
        return _TuileConversation(
          conversation: c,
          selectionnee: c.id == widget.idOuverte,
          onTap: () => widget.onChoisir(c.id),
        );
      },
    );
  }
}

// ======================================================================
class _TuileConversation extends StatelessWidget {
  final Conversation conversation;
  final bool selectionnee;
  final VoidCallback onTap;

  const _TuileConversation({
    required this.conversation,
    required this.selectionnee,
    required this.onTap,
  });

  String _apercu(MessengerViewModel vm) {
    final d = conversation.dernierMessage;
    if (d == null) return 'Aucun message pour l’instant';
    if (d.systeme) return d.contenu;
    if (d.supprime) return 'Message supprimé';

    if (vm.estMoi(d.auteurEmail)) return 'Vous : ${d.contenu}';
    if (conversation.estGroupe && (d.auteurNom ?? '').isNotEmpty) {
      return '${d.auteurNom!.split(' ').first} : ${d.contenu}';
    }
    return d.contenu;
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<MessengerViewModel>();
    final nonLu = conversation.nonLus > 0;
    final d = conversation.dernierMessage;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selectionnee ? MsgStyle.bleuPale : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                AvatarConversation(conversation: conversation, taille: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              conversation.nom,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: nonLu ? FontWeight.w800 : FontWeight.w600,
                                color: MsgStyle.texte,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            MsgStyle.dateListe(d?.date ?? conversation.derniereActivite),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: nonLu ? FontWeight.w700 : FontWeight.w500,
                              color: nonLu ? MsgStyle.bleu : MsgStyle.grisClair,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _apercu(vm),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontStyle: (d == null || d.systeme || d.supprime)
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                                fontWeight: nonLu ? FontWeight.w600 : FontWeight.w400,
                                color: nonLu ? MsgStyle.texte : MsgStyle.gris,
                              ),
                            ),
                          ),
                          if (nonLu) ...[
                            const SizedBox(width: 8),
                            Container(
                              constraints: const BoxConstraints(minWidth: 20),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                gradient: MsgStyle.degrade,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                conversation.nonLus > 99 ? '99+' : '${conversation.nonLus}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemMenu extends StatelessWidget {
  final IconData icone;
  final String titre;
  final String sousTitre;

  const _ItemMenu({required this.icone, required this.titre, required this.sousTitre});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: MsgStyle.bleuPale,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icone, color: MsgStyle.bleu, size: 20),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titre, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            Text(sousTitre, style: const TextStyle(color: MsgStyle.gris, fontSize: 12)),
          ],
        ),
      ],
    );
  }
}

/// État vide / erreur centré, avec icône, texte et action facultative.
class _Message extends StatelessWidget {
  final IconData icone;
  final String titre;
  final String texte;
  final Widget? action;

  const _Message({required this.icone, required this.titre, required this.texte, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(color: MsgStyle.bleuPale, shape: BoxShape.circle),
              child: Icon(icone, color: MsgStyle.bleuClair, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              titre,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: MsgStyle.texte,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              texte,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, height: 1.4, color: MsgStyle.gris),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
