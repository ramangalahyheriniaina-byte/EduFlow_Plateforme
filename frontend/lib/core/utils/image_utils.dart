// Préparation des photos de profil : recadrage carré + compression JPEG.
//
// Une photo de téléphone peut peser plusieurs Mo : on la recadre au centre en
// carré 256 x 256 et on l'encode en JPEG (quelques dizaines de Ko). Elle est
// ainsi rapide à envoyer, à stocker et à afficher.
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Retourne la photo en JPEG carré [taille] x [taille], ou null si l'image
/// est illisible (format non supporté, fichier corrompu).
Uint8List? photoCarreeJpeg(
  Uint8List octets, {
  int taille = 256,
  int qualite = 85,
}) {
  try {
    final decodee = img.decodeImage(octets);
    if (decodee == null) return null;

    // Tient compte de l'orientation EXIF (photos prises en mode portrait)
    final orientee = img.bakeOrientation(decodee);
    final carree = img.copyResizeCropSquare(
      orientee,
      size: taille,
      interpolation: img.Interpolation.average,
    );

    return Uint8List.fromList(img.encodeJpg(carree, quality: qualite));
  } catch (e) {
    print('photoCarreeJpeg: $e');
    return null;
  }
}