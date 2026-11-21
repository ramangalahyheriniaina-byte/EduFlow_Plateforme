// Avatars : une personne (photo ou initiales colorées) ou un groupe (emoji sur dégradé).
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/avatar_utilisateur.dart';
import '../models/messenger_models.dart';
import '../view_model/messenger_view_model.dart';
import 'messenger_style.dart';

class AvatarPersonneMsg extends StatelessWidget {
  final String? email;
  final String nom;
  final double taille;

  const AvatarPersonneMsg({
    super.key,
    required this.email,
    required this.nom,
    this.taille = 40,
  });

  @override
  Widget build(BuildContext context) {
    final photo = context.select<MessengerViewModel, String?>((vm) => vm.photoDe(email));
    return AvatarUtilisateur(
      photo: photo,
      nom: nom,
      rayon: taille / 2,
      fond: MsgStyle.couleurPersonne(nom),
    );
  }
}

class AvatarConversation extends StatelessWidget {
  final Conversation conversation;
  final double taille;

  const AvatarConversation({
    super.key,
    required this.conversation,
    this.taille = 52,
  });

  @override
  Widget build(BuildContext context) {
    if (conversation.estDirect) {
      return AvatarPersonneMsg(
        email: conversation.interlocuteurEmail,
        nom: conversation.nom,
        taille: taille,
      );
    }

    return AvatarGroupe(
      emoji: conversation.emoji,
      couleur: conversation.couleur,
      taille: taille,
    );
  }
}

/// Pastille d'un groupe : dégradé de sa couleur + son emoji (ou une icône de groupe).
class AvatarGroupe extends StatelessWidget {
  final String? emoji;
  final String? couleur;
  final double taille;

  const AvatarGroupe({
    super.key,
    this.emoji,
    this.couleur,
    this.taille = 52,
  });

  @override
  Widget build(BuildContext context) {
    final base = MsgStyle.depuisHex(couleur);
    final aEmoji = emoji != null && emoji!.trim().isNotEmpty;

    return Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [MsgStyle.eclaircir(base, 0.08), MsgStyle.assombrir(base, 0.06)],
        ),
      ),
      child: aEmoji
          ? Text(emoji!, style: TextStyle(fontSize: taille * 0.46))
          : Icon(Icons.groups_rounded, color: Colors.white, size: taille * 0.54),
    );
  }
}
