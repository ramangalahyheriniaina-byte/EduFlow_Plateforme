// Page « Messenger » : liste des discussions + conversation + infos.
//
//  - grand écran : 3 colonnes (liste | conversation | infos) ;
//  - écran moyen : 2 colonnes, les infos s'ouvrent dans une feuille ;
//  - téléphone   : une seule colonne à la fois (liste, puis conversation).
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/messenger_models.dart';
import '../view_model/messenger_view_model.dart';
import '../widgets/chat_panel.dart';
import '../widgets/conversation_list.dart';
import '../widgets/groupe_dialogs.dart';
import '../widgets/infos_panel.dart';
import '../widgets/messenger_style.dart';

class MessengerView extends StatefulWidget {
  final String userEmail;
  final String userName;

  /// Administrateur et professeur créent des discussions ; l'étudiant les rejoint
  /// (le serveur le vérifie aussi). La gestion d'un groupe revient à son créateur.
  final bool peutCreer;

  const MessengerView({
    super.key,
    required this.userEmail,
    required this.userName,
    this.peutCreer = false,
  });

  @override
  State<MessengerView> createState() => _MessengerViewState();
}

class _MessengerViewState extends State<MessengerView> {
  static const double _largeurTrois = 1180;
  static const double _largeurDeux = 820;

  late final MessengerViewModel _vm;
  bool _infosOuvert = false;

  @override
  void initState() {
    super.initState();
    _vm = context.read<MessengerViewModel>();
    // Déjà démarré par le menu ; sans effet dans ce cas.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _vm.demarrer(email: widget.userEmail, nom: widget.userName);
      _vm.chargerListe(silencieux: true);
    });
  }

  @override
  void dispose() {
    // On arrête de relire la conversation quand on quitte la page
    // (après le rendu, pour ne pas notifier pendant la destruction de l'arbre).
    final vm = _vm;
    WidgetsBinding.instance.addPostFrameCallback((_) => vm.fermer());
    super.dispose();
  }

  // ---------------------------------------------------------------- actions
  Future<void> _choisir(int id) async {
    setState(() => _infosOuvert = false);
    await _vm.ouvrir(id);
  }

  Future<void> _nouveauGroupe() async {
    final cree = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const GroupeDialog(),
    );
    if (cree == true && mounted) {
      MsgStyle.succes(context, 'Groupe créé');
    }
  }

  Future<void> _nouveauDirect() async {
    await showDialog<bool>(context: context, builder: (_) => const DirectDialog());
  }

  Future<void> _modifierMembres(Conversation conv) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => GroupeDialog(existant: conv),
    );
    if (ok == true && mounted) MsgStyle.succes(context, 'Membres mis à jour');
  }

  Future<void> _modifierInfos(Conversation conv) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => ModifierInfosDialog(conversation: conv),
    );
    if (ok == true && mounted) MsgStyle.succes(context, 'Groupe modifié');
  }

  Future<void> _supprimer(Conversation conv) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(conv.estGroupe ? 'Supprimer ce groupe ?' : 'Supprimer cette discussion ?'),
        content: Text(
          'Tous les messages de « ${conv.nom} » seront effacés pour tous les membres. '
          'Cette action est définitive.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: MsgStyle.danger),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;

    try {
      await _vm.supprimerConversation(conv.id);
      if (!mounted) return;
      setState(() => _infosOuvert = false);
      MsgStyle.succes(context, 'Supprimé');
    } catch (e) {
      if (mounted) MsgStyle.erreur(context, '$e');
    }
  }

  PanneauInfos _panneauInfos(Conversation conv, {VoidCallback? fermer}) {
    return PanneauInfos(
      estAdmin: conv.estAdminGroupe,
      onFermer: fermer ?? () => setState(() => _infosOuvert = false),
      onModifierMembres: () => _modifierMembres(conv),
      onModifierInfos: () => _modifierInfos(conv),
      onSupprimer: () => _supprimer(conv),
    );
  }

  /// Écran moyen / téléphone : les infos s'ouvrent en feuille depuis le bas.
  void _ouvrirInfosFeuille() {
    final conv = _vm.ouverte;
    if (conv == null) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.88,
        child: _panneauInfos(conv, fermer: () => Navigator.pop(ctx)),
      ),
    );
  }

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MessengerViewModel>();

    return Material(
      color: MsgStyle.fond,
      child: LayoutBuilder(
        builder: (context, c) {
          final largeur = c.maxWidth;

          final liste = PanneauConversations(
            idOuverte: vm.idOuverte,
            peutCreer: widget.peutCreer,
            onChoisir: _choisir,
            onNouveauGroupe: _nouveauGroupe,
            onNouveauDirect: _nouveauDirect,
          );

          // ---------- Téléphone : une colonne à la fois
          if (largeur < _largeurDeux) {
            if (vm.idOuverte == null) return liste;
            return PanneauChat(
              key: ValueKey('chat-${vm.idOuverte}'),
              estAdmin: vm.ouverte?.estAdminGroupe ?? false,
              onRetour: vm.fermer,
              onInfos: _ouvrirInfosFeuille,
            );
          }

          // ---------- Tablette / ordinateur
          final troisColonnes = largeur >= _largeurTrois;
          final conv = vm.ouverte;

          return Row(
            children: [
              SizedBox(width: largeur >= 1000 ? 370 : 320, child: liste),
              const VerticalDivider(width: 1, thickness: 1, color: MsgStyle.bordure),
              Expanded(
                child: vm.idOuverte == null
                    ? const _AccueilVide()
                    : PanneauChat(
                        key: ValueKey('chat-${vm.idOuverte}'),
                        estAdmin: conv?.estAdminGroupe ?? false,
                        infosOuvert: troisColonnes && _infosOuvert,
                        onInfos: () {
                          if (troisColonnes) {
                            setState(() => _infosOuvert = !_infosOuvert);
                          } else {
                            _ouvrirInfosFeuille();
                          }
                        },
                      ),
              ),
              if (troisColonnes && _infosOuvert && conv != null) ...[
                const VerticalDivider(width: 1, thickness: 1, color: MsgStyle.bordure),
                SizedBox(width: 340, child: _panneauInfos(conv)),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Colonne de droite quand aucune discussion n'est ouverte.
class _AccueilVide extends StatelessWidget {
  const _AccueilVide();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: MsgStyle.fond,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: const BoxDecoration(
              gradient: MsgStyle.degrade,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: Color(0x334F8CA8), blurRadius: 24, offset: Offset(0, 10)),
              ],
            ),
            child: const Icon(Icons.forum_rounded, color: Colors.white, size: 50),
          ),
          const SizedBox(height: 22),
          const Text(
            'Vos messages',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: MsgStyle.texte),
          ),
          const SizedBox(height: 8),
          const SizedBox(
            width: 340,
            child: Text(
              'Choisissez une discussion à gauche, ou créez un groupe pour écrire à toute une classe en quelques secondes.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.45, color: MsgStyle.gris),
            ),
          ),
        ],
      ),
    );
  }
}