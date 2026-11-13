// Pastille ronde d'un utilisateur : sa photo si elle existe, sinon ses initiales.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

class AvatarUtilisateur extends StatelessWidget {
  /// Photo au format « data URL » (data:image/jpeg;base64,...) ou null.
  final String? photo;
  final String nom;
  final double rayon;
  final Color? fond;
  final Color couleurTexte;

  const AvatarUtilisateur({
    super.key,
    this.photo,
    required this.nom,
    this.rayon = 24,
    this.fond,
    this.couleurTexte = Colors.white,
  });

  /// Décode une photo « data URL » en octets (null si absente ou invalide).
  static Uint8List? decoderPhoto(String? photo) {
    if (photo == null || photo.isEmpty) return null;
    try {
      final virgule = photo.indexOf(',');
      final base64Pur = virgule == -1 ? photo : photo.substring(virgule + 1);
      return base64Decode(base64Pur);
    } catch (_) {
      return null;
    }
  }

  /// Initiales d'un nom (ex: « Jean Rakoto » -> « JR »).
  static String initiales(String nom) {
    final mots = nom.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
    if (mots.isEmpty) return '?';
    if (mots.length == 1) return mots.first[0].toUpperCase();
    return (mots.first[0] + mots.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final octets = decoderPhoto(photo);

    return CircleAvatar(
      radius: rayon,
      backgroundColor: fond ?? const Color(0xFF2D7A8F),
      backgroundImage: octets != null ? MemoryImage(octets) : null,
      child: octets == null
          ? Text(
              initiales(nom),
              style: TextStyle(
                color: couleurTexte,
                fontSize: rayon * 0.7,
                fontWeight: FontWeight.w600,
              ),
            )
          : null,
    );
  }
}