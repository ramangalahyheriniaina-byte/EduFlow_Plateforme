// Colonne de droite : la conversation ouverte (style réseau social / Messenger).
//
//  - bulles arrondies, mes messages à droite en dégradé bleu, les autres à gauche ;
//  - messages consécutifs d'une même personne regroupés (un seul avatar, un seul nom) ;
//  - séparateurs de jour, messages système (« Marie a rejoint le groupe ») ;
//  - réponses citées, réactions emoji, modification / suppression ;
//  - Entrée envoie, Maj+Entrée va à la ligne.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/messenger_models.dart';
import '../view_model/messenger_view_model.dart';
import 'messenger_avatars.dart';
import 'messenger_style.dart';

class PanneauChat extends StatefulWidget {
  /// Affiché sur petit écran : flèche pour revenir à la liste.
  final VoidCallback? onRetour;
  final VoidCallback onInfos;
  final bool infosOuvert;

  /// L'administrateur peut supprimer les messages des autres.
  final bool estAdmin;

  const PanneauChat({
    super.key,
    this.onRetour,
    required this.onInfos,
    this.infosOuvert = false,
    this.estAdmin = false,
  });

  @override
  State<PanneauChat> createState() => _PanneauChatState();
}

class _PanneauChatState extends State<PanneauChat> {
  final ScrollController _defilement = ScrollController();
  final TextEditingController _saisie = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _defilement.addListener(_surDefilement);
  }

  @override
  void dispose() {
    _defilement.removeListener(_surDefilement);
    _defilement.dispose();
    _saisie.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// La liste est inversée : « extentAfter » = ce qu'il reste vers les vieux messages.
  void _surDefilement() {
    if (!_defilement.hasClients) return;
    if (_defilement.position.extentAfter < 300) {
      context.read<MessengerViewModel>().chargerPlus();
    }
  }

  void _versLeBas() {
    if (!_defilement.hasClients) return;
    _defilement.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  // ---------------------------------------------------------------- actions
  Future<void> _envoyer() async {
    final vm = context.read<MessengerViewModel>();
    final texte = _saisie.text.trim();
    if (texte.isEmpty || vm.envoiEnCours) return;

    _saisie.clear();
    final erreur = await vm.envoyer(texte);
    if (!mounted) return;

    if (erreur != null) {
      _saisie.text = texte; // on ne perd jamais ce qui a été écrit
      _saisie.selection = TextSelection.collapsed(offset: texte.length);
      MsgStyle.erreur(context, erreur);
      return;
    }
    _focus.requestFocus();
    _versLeBas();
  }

  void _commencerEdition(MessageChat m) {
    context.read<MessengerViewModel>().editer(m);
    _saisie.text = m.contenu;
    _saisie.selection = TextSelection.collapsed(offset: m.contenu.length);
    _focus.requestFocus();
  }

  void _annulerBandeau() {
    final vm = context.read<MessengerViewModel>();
    if (vm.enEdition != null) _saisie.clear();
    vm.editer(null);
    vm.repondreA(null);
  }

  Future<void> _reagir(MessageChat m, String emoji) async {
    final erreur = await context.read<MessengerViewModel>().reagir(m, emoji);
    if (mounted && erreur != null) MsgStyle.erreur(context, erreur);
  }

  Future<void> _supprimer(MessageChat m) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Supprimer ce message ?'),
        content: const Text('Il sera remplacé par « Message supprimé » pour tout le monde.'),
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

    final erreur = await context.read<MessengerViewModel>().supprimerMessage(m);
    if (mounted && erreur != null) MsgStyle.erreur(context, erreur);
  }

  void _insererEmoji(String emoji) {
    final v = _saisie.value;
    final debut = v.selection.start >= 0 ? v.selection.start : v.text.length;
    final fin = v.selection.end >= 0 ? v.selection.end : v.text.length;
    final texte = v.text.replaceRange(debut, fin, emoji);
    _saisie.value = TextEditingValue(
      text: texte,
      selection: TextSelection.collapsed(offset: debut + emoji.length),
    );
    _focus.requestFocus();
  }

  // ------------------------------------------------------------ regroupement
  bool _memeGroupe(MessageChat? a, MessageChat? b) {
    if (a == null || b == null) return false;
    if (a.systeme || b.systeme) return false;
    if (a.auteurEmail != b.auteurEmail) return false;
    if (a.date == null || b.date == null) return false;
    if (!MsgStyle.memeJour(a.date!, b.date!)) return false;
    return b.date!.difference(a.date!).inMinutes.abs() < 5;
  }

  List<_Ligne> _lignes(List<MessageChat> messages) {
    final lignes = <_Ligne>[];
    DateTime? jourPrecedent;

    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      final d = m.date;

      if (d != null && (jourPrecedent == null || !MsgStyle.memeJour(jourPrecedent, d))) {
        lignes.add(_Ligne.separateur(d));
        jourPrecedent = d;
      }

      if (m.systeme) {
        lignes.add(_Ligne.systeme(m));
        continue;
      }

      final precedent = i > 0 ? messages[i - 1] : null;
      final suivant = i < messages.length - 1 ? messages[i + 1] : null;
      lignes.add(_Ligne.message(
        m,
        premier: !_memeGroupe(precedent, m),
        dernier: !_memeGroupe(m, suivant),
      ));
    }
    return lignes;
  }

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MessengerViewModel>();

    return Container(
      color: MsgStyle.fond,
      child: Column(
        children: [
          _entete(vm),
          Expanded(child: _zoneMessages(vm)),
          _bandeau(vm),
          _composeur(vm),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- en-tête
  Widget _entete(MessengerViewModel vm) {
    final conv = vm.ouverte;

    String sousTitre = '';
    if (conv != null) {
      sousTitre = conv.estDirect
          ? MsgStyle.libelleRole(conv.interlocuteurRole)
          : '${conv.nbMembres} membre${conv.nbMembres > 1 ? 's' : ''}';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
      decoration: const BoxDecoration(
        color: MsgStyle.carte,
        border: Border(bottom: BorderSide(color: MsgStyle.bordure)),
      ),
      child: Row(
        children: [
          if (widget.onRetour != null)
            IconButton(
              tooltip: 'Retour',
              onPressed: widget.onRetour,
              icon: const Icon(Icons.arrow_back_rounded, color: MsgStyle.texte),
            )
          else
            const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: conv == null ? null : widget.onInfos,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                child: Row(
                  children: [
                    if (conv != null)
                      AvatarConversation(conversation: conv, taille: 44)
                    else
                      const SizedBox(width: 44, height: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            conv?.nom ?? 'Chargement…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: MsgStyle.texte,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  sousTitre,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: MsgStyle.gris),
                                ),
                              ),
                              if (conv != null && conv.automatique) ...[
                                const SizedBox(width: 8),
                                const Icon(Icons.auto_awesome_rounded,
                                    size: 13, color: MsgStyle.bleuClair),
                                const SizedBox(width: 3),
                                const Flexible(
                                  child: Text(
                                    'Mis à jour automatiquement',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: MsgStyle.bleuClair,
                                      fontWeight: FontWeight.w600,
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
          IconButton(
            tooltip: widget.infosOuvert ? 'Masquer les infos' : 'Infos de la discussion',
            onPressed: vm.ouverte == null ? null : widget.onInfos,
            icon: Icon(
              widget.infosOuvert ? Icons.info_rounded : Icons.info_outline_rounded,
              color: widget.infosOuvert ? MsgStyle.bleu : MsgStyle.gris,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- messages
  Widget _zoneMessages(MessengerViewModel vm) {
    if (vm.messages.isEmpty) {
      if (vm.chargementMessages) {
        return const Center(
          child: CircularProgressIndicator(
            strokeWidth: 3,
            valueColor: AlwaysStoppedAnimation<Color>(MsgStyle.bleuClair),
          ),
        );
      }
      if (vm.erreurMessages != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, size: 40, color: MsgStyle.grisClair),
                const SizedBox(height: 10),
                Text(
                  vm.erreurMessages!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: MsgStyle.gris),
                ),
                TextButton.icon(
                  onPressed: () => vm.chargerMessages(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Réessayer'),
                ),
              ],
            ),
          ),
        );
      }
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('👋', style: TextStyle(fontSize: 54)),
            SizedBox(height: 10),
            Text(
              'Dites bonjour !',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: MsgStyle.texte),
            ),
            SizedBox(height: 4),
            Text(
              'Écrivez le premier message de la discussion.',
              style: TextStyle(color: MsgStyle.gris),
            ),
          ],
        ),
      );
    }

    final lignes = _lignes(vm.messages);
    final estGroupe = vm.ouverte?.estGroupe ?? false;
    final plus = vm.ilEnReste ? 1 : 0;

    return ListView.builder(
      controller: _defilement,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      itemCount: lignes.length + plus,
      itemBuilder: (context, i) {
        // La liste est inversée : l'index 0 est le message le plus récent.
        if (i >= lignes.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: vm.chargementPlus
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : TextButton(
                      onPressed: () => vm.chargerPlus(),
                      child: const Text('Voir les messages précédents'),
                    ),
            ),
          );
        }

        final ligne = lignes[lignes.length - 1 - i];
        switch (ligne.type) {
          case _TypeLigne.separateur:
            return _SeparateurJour(jour: ligne.jour!);
          case _TypeLigne.systeme:
            return _MessageSysteme(texte: ligne.message!.contenu);
          case _TypeLigne.message:
            final m = ligne.message!;
            return _LigneMessage(
              key: ValueKey(m.id),
              message: m,
              moi: vm.estMoi(m.auteurEmail),
              afficherNom: estGroupe && ligne.premier,
              afficherAvatar: estGroupe && ligne.dernier,
              reserverAvatar: estGroupe,
              premier: ligne.premier,
              dernier: ligne.dernier,
              peutSupprimer: vm.estMoi(m.auteurEmail) || widget.estAdmin,
              onReagir: (emoji) => _reagir(m, emoji),
              onRepondre: () {
                vm.repondreA(m);
                _focus.requestFocus();
              },
              onEditer: () => _commencerEdition(m),
              onSupprimer: () => _supprimer(m),
            );
        }
      },
    );
  }

  // ----------------------------------------------------------------- bandeau
  Widget _bandeau(MessengerViewModel vm) {
    final edition = vm.enEdition;
    final reponse = vm.enReponseA;
    if (edition == null && reponse == null) return const SizedBox.shrink();

    final titre = edition != null
        ? 'Modifier le message'
        : 'Répondre à ${vm.estMoi(reponse!.auteurEmail) ? 'vous-même' : (reponse.auteurNom ?? '')}';
    final extrait = (edition ?? reponse!).contenu;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: const BoxDecoration(
        color: MsgStyle.carte,
        border: Border(top: BorderSide(color: MsgStyle.bordure)),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 36,
            decoration: BoxDecoration(
              color: MsgStyle.bleuClair,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            edition != null ? Icons.edit_rounded : Icons.reply_rounded,
            size: 18,
            color: MsgStyle.bleu,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: MsgStyle.bleu,
                  ),
                ),
                Text(
                  extrait,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: MsgStyle.gris),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Annuler',
            onPressed: _annulerBandeau,
            icon: const Icon(Icons.close_rounded, size: 20, color: MsgStyle.gris),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- composeur
  Widget _composeur(MessengerViewModel vm) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: MsgStyle.carte,
        border: (vm.enEdition == null && vm.enReponseA == null)
            ? const Border(top: BorderSide(color: MsgStyle.bordure))
            : null,
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: MsgStyle.fond,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: PopupMenuButton<String>(
                        tooltip: 'Emojis',
                        offset: const Offset(0, -230),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        onSelected: _insererEmoji,
                        itemBuilder: (_) => [
                          PopupMenuItem<String>(
                            enabled: false,
                            padding: EdgeInsets.zero,
                            child: _GrilleEmojis(),
                          ),
                        ],
                        icon: const Icon(Icons.emoji_emotions_outlined, color: MsgStyle.gris),
                      ),
                    ),
                    Expanded(
                      child: Focus(
                        onKeyEvent: (node, event) {
                          if (event is KeyDownEvent &&
                              event.logicalKey == LogicalKeyboardKey.enter &&
                              !HardwareKeyboard.instance.isShiftPressed) {
                            _envoyer();
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: TextField(
                          controller: _saisie,
                          focusNode: _focus,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: 4000,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          style: const TextStyle(fontSize: 14.5, height: 1.3),
                          decoration: const InputDecoration(
                            hintText: 'Écrire un message…',
                            hintStyle: TextStyle(color: MsgStyle.grisClair),
                            border: InputBorder.none,
                            counterText: '',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 13, horizontal: 4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _saisie,
              builder: (context, valeur, _) {
                final actif = valeur.text.trim().isNotEmpty && !vm.envoiEnCours;
                return GestureDetector(
                  onTap: actif ? _envoyer : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: actif ? MsgStyle.degrade : null,
                      color: actif ? null : MsgStyle.bordure,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      vm.enEdition != null ? Icons.check_rounded : Icons.send_rounded,
                      color: actif ? Colors.white : MsgStyle.grisClair,
                      size: 21,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ======================================================================
// Lignes de la liste
// ======================================================================
enum _TypeLigne { separateur, systeme, message }

class _Ligne {
  final _TypeLigne type;
  final DateTime? jour;
  final MessageChat? message;
  final bool premier;
  final bool dernier;

  const _Ligne._(this.type, {this.jour, this.message, this.premier = true, this.dernier = true});

  factory _Ligne.separateur(DateTime jour) => _Ligne._(_TypeLigne.separateur, jour: jour);

  factory _Ligne.systeme(MessageChat m) => _Ligne._(_TypeLigne.systeme, message: m);

  factory _Ligne.message(MessageChat m, {required bool premier, required bool dernier}) =>
      _Ligne._(_TypeLigne.message, message: m, premier: premier, dernier: dernier);
}

class _SeparateurJour extends StatelessWidget {
  final DateTime jour;

  const _SeparateurJour({required this.jour});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: MsgStyle.bordure),
          ),
          child: Text(
            MsgStyle.separateurJour(jour),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: MsgStyle.gris,
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageSysteme extends StatelessWidget {
  final String texte;

  const _MessageSysteme({required this.texte});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
      child: Center(
        child: Text(
          texte,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontStyle: FontStyle.italic,
            color: MsgStyle.gris,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

class _GrilleEmojis extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: SizedBox(
        width: 252,
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            for (final e in MsgStyle.emojisClavier)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.pop(context, e),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(child: Text(e, style: const TextStyle(fontSize: 22))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ======================================================================
// Une bulle de message
// ======================================================================
class _LigneMessage extends StatefulWidget {
  final MessageChat message;
  final bool moi;
  final bool afficherNom;
  final bool afficherAvatar;
  final bool reserverAvatar;
  final bool premier;
  final bool dernier;
  final bool peutSupprimer;
  final ValueChanged<String> onReagir;
  final VoidCallback onRepondre;
  final VoidCallback onEditer;
  final VoidCallback onSupprimer;

  const _LigneMessage({
    super.key,
    required this.message,
    required this.moi,
    required this.afficherNom,
    required this.afficherAvatar,
    required this.reserverAvatar,
    required this.premier,
    required this.dernier,
    required this.peutSupprimer,
    required this.onReagir,
    required this.onRepondre,
    required this.onEditer,
    required this.onSupprimer,
  });

  @override
  State<_LigneMessage> createState() => _LigneMessageState();
}

class _LigneMessageState extends State<_LigneMessage> {
  bool _survol = false;

  MessageChat get _m => widget.message;

  BorderRadius _rayons() {
    const grand = Radius.circular(20);
    const petit = Radius.circular(6);
    if (widget.moi) {
      return BorderRadius.only(
        topLeft: grand,
        bottomLeft: grand,
        topRight: widget.premier ? grand : petit,
        bottomRight: widget.dernier ? grand : petit,
      );
    }
    return BorderRadius.only(
      topRight: grand,
      bottomRight: grand,
      topLeft: widget.premier ? grand : petit,
      bottomLeft: widget.dernier ? grand : petit,
    );
  }

  // Menu appui long (téléphone / tablette)
  void _ouvrirMenu() {
    if (_m.supprime) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: MsgStyle.bordure,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final e in MsgStyle.reactionsRapides)
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        Navigator.pop(ctx);
                        widget.onReagir(e);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(e, style: const TextStyle(fontSize: 28)),
                      ),
                    ),
                ],
              ),
              const Divider(height: 22),
              ListTile(
                leading: const Icon(Icons.reply_rounded),
                title: const Text('Répondre'),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onRepondre();
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copier'),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: _m.contenu));
                },
              ),
              if (widget.moi)
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: const Text('Modifier'),
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.onEditer();
                  },
                ),
              if (widget.peutSupprimer)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: MsgStyle.danger),
                  title: const Text('Supprimer', style: TextStyle(color: MsgStyle.danger)),
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.onSupprimer();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Petite barre qui apparaît au survol (ordinateur)
  Widget _barreOutils() {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 120),
      opacity: _survol ? 1 : 0,
      child: IgnorePointer(
        ignoring: !_survol,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopupMenuButton<String>(
              tooltip: 'Réagir',
              padding: EdgeInsets.zero,
              iconSize: 19,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              onSelected: widget.onReagir,
              itemBuilder: (_) => [
                PopupMenuItem<String>(
                  enabled: false,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final e in MsgStyle.reactionsRapides)
                        Builder(
                          builder: (ctx) => InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => Navigator.pop(ctx, e),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(e, style: const TextStyle(fontSize: 24)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              icon: const Icon(Icons.add_reaction_outlined, color: MsgStyle.grisClair),
            ),
            IconButton(
              tooltip: 'Répondre',
              visualDensity: VisualDensity.compact,
              iconSize: 19,
              onPressed: widget.onRepondre,
              icon: const Icon(Icons.reply_rounded, color: MsgStyle.grisClair),
            ),
            PopupMenuButton<String>(
              tooltip: 'Plus',
              padding: EdgeInsets.zero,
              iconSize: 19,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              onSelected: (v) {
                if (v == 'copier') Clipboard.setData(ClipboardData(text: _m.contenu));
                if (v == 'modifier') widget.onEditer();
                if (v == 'supprimer') widget.onSupprimer();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'copier',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.copy_rounded, size: 19),
                    title: Text('Copier'),
                  ),
                ),
                if (widget.moi)
                  const PopupMenuItem(
                    value: 'modifier',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_rounded, size: 19),
                      title: Text('Modifier'),
                    ),
                  ),
                if (widget.peutSupprimer)
                  const PopupMenuItem(
                    value: 'supprimer',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline_rounded,
                          size: 19, color: MsgStyle.danger),
                      title: Text('Supprimer', style: TextStyle(color: MsgStyle.danger)),
                    ),
                  ),
              ],
              icon: const Icon(Icons.more_horiz_rounded, color: MsgStyle.grisClair),
            ),
          ],
        ),
      ),
    );
  }

  Widget _citation() {
    final c = _m.reponseA!;
    final claire = widget.moi;
    // Barre colorée à gauche : on évite « border + borderRadius » (non uniforme = erreur Flutter)
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: claire ? Colors.white.withValues(alpha: 0.18) : MsgStyle.fond,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 3, color: claire ? Colors.white : MsgStyle.bleuClair),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          c.auteurNom ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: claire ? Colors.white : MsgStyle.bleu,
                          ),
                        ),
                        Text(
                          c.supprime ? 'Message supprimé' : c.extrait,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontStyle: c.supprime ? FontStyle.italic : FontStyle.normal,
                            color: claire ? Colors.white.withValues(alpha: 0.9) : MsgStyle.gris,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bulle() {
    if (_m.supprime) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: _rayons(),
          border: Border.all(color: MsgStyle.bordure),
        ),
        child: const Text(
          'Message supprimé',
          style: TextStyle(fontStyle: FontStyle.italic, color: MsgStyle.grisClair, fontSize: 13.5),
        ),
      );
    }

    final contenu = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_m.reponseA != null) _citation(),
        Text(
          _m.contenu,
          style: TextStyle(
            fontSize: 14.5,
            height: 1.35,
            color: widget.moi ? Colors.white : MsgStyle.texte,
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        gradient: widget.moi ? MsgStyle.degrade : null,
        color: widget.moi ? null : Colors.white,
        borderRadius: _rayons(),
        border: widget.moi ? null : Border.all(color: MsgStyle.bordure),
        boxShadow: const [
          BoxShadow(color: Color(0x0F0F172A), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: contenu,
    );
  }

  Widget _reactions() {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final r in _m.reactions)
            Tooltip(
              message: r.noms.join(', '),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => widget.onReagir(r.emoji),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: r.moi ? MsgStyle.bleuPale : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: r.moi ? MsgStyle.bleuClair : MsgStyle.bordure),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(r.emoji, style: const TextStyle(fontSize: 14)),
                      if (r.nombre > 1) ...[
                        const SizedBox(width: 4),
                        Text(
                          '${r.nombre}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: r.moi ? MsgStyle.bleu : MsgStyle.gris,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final largeur = MediaQuery.of(context).size.width;
    final ordinateur = largeur >= 700;
    final nom = _m.auteurNom ?? '';

    final colonne = Column(
      crossAxisAlignment: widget.moi ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (widget.afficherNom && !widget.moi)
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    nom,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: MsgStyle.gris,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PastilleRole(role: _m.auteurRole, compact: true),
              ],
            ),
          ),
        GestureDetector(
          onLongPress: ordinateur ? null : _ouvrirMenu,
          child: Tooltip(
            message: _m.date == null ? '' : MsgStyle.dateComplete(_m.date!),
            waitDuration: const Duration(milliseconds: 900),
            child: _bulle(),
          ),
        ),
        if (_m.reactions.isNotEmpty && !_m.supprime) _reactions(),
        if (widget.dernier && _m.date != null)
          Padding(
            padding: const EdgeInsets.only(top: 3, left: 6, right: 6),
            child: Text(
              '${MsgStyle.heure(_m.date!)}${_m.modifie && !_m.supprime ? ' · modifié' : ''}',
              style: const TextStyle(fontSize: 11, color: MsgStyle.grisClair),
            ),
          ),
      ],
    );

    final barre = (ordinateur && !_m.supprime) ? _barreOutils() : const SizedBox.shrink();

    return MouseRegion(
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: Padding(
        padding: EdgeInsets.only(top: widget.premier ? 8 : 2, bottom: widget.dernier ? 4 : 0),
        child: LayoutBuilder(
          builder: (context, contraintes) {
            final maxBulle = math.min(540.0, contraintes.maxWidth * 0.74);
            final bulle = ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxBulle),
              child: colonne,
            );

            if (widget.moi) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [barre, bulle],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (widget.reserverAvatar)
                  SizedBox(
                    width: 38,
                    child: widget.afficherAvatar
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: AvatarPersonneMsg(
                              email: _m.auteurEmail,
                              nom: nom,
                              taille: 30,
                            ),
                          )
                        : null,
                  ),
                bulle,
                barre,
              ],
            );
          },
        ),
      ),
    );
  }
}
