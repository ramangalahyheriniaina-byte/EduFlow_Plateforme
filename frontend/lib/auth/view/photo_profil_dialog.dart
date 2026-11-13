// Fenêtre « Ma photo de profil » : importer une image, prendre une photo avec
// la caméra, enregistrer ou supprimer. Disponible pour tous les rôles.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/utils/image_utils.dart';
import '../../core/widgets/avatar_utilisateur.dart';
import '../services/profil_service.dart';
import 'camera_capture_dialog.dart';

/// Résultat renvoyé quand la photo a changé (photo == null : photo supprimée).
class ResultatPhoto {
  final String? photo;
  const ResultatPhoto(this.photo);
}

class PhotoProfilDialog extends StatefulWidget {
  final String nom;
  final String? photoActuelle;

  const PhotoProfilDialog({super.key, required this.nom, this.photoActuelle});

  @override
  State<PhotoProfilDialog> createState() => _PhotoProfilDialogState();
}

class _PhotoProfilDialogState extends State<PhotoProfilDialog> {
  static const _couleur = Color(0xFF2D7A8F);

  final ProfilService _service = ProfilService();

  Uint8List? _apercu; // nouvelle photo (recadrée), pas encore enregistrée
  bool _occupe = false;
  String? _erreur;

  // ---------- Choix de la photo ----------
  Future<void> _importer() async {
    setState(() => _erreur = null);
    try {
      final resultat = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final octets = resultat?.files.single.bytes;
      if (octets == null) return; // annulé
      _preparer(octets);
    } catch (e) {
      setState(() => _erreur = 'Impossible d\'ouvrir le fichier : $e');
    }
  }

  Future<void> _prendreAvecCamera() async {
    setState(() => _erreur = null);
    final octets = await CameraCaptureDialog.ouvrir(context);
    if (octets == null || !mounted) return;
    _preparer(octets);
  }

  void _preparer(Uint8List octets) {
    final jpeg = photoCarreeJpeg(octets);
    if (jpeg == null) {
      setState(() => _erreur = 'Image illisible. Utilisez une photo JPG, PNG ou WebP.');
      return;
    }
    setState(() => _apercu = jpeg);
  }

  // ---------- Enregistrement ----------
  Future<void> _enregistrer() async {
    final apercu = _apercu;
    if (apercu == null) return;

    setState(() {
      _occupe = true;
      _erreur = null;
    });

    try {
      final photo = await _service.enregistrerPhoto(apercu);
      if (!mounted) return;
      Navigator.pop(context, ResultatPhoto(photo));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _occupe = false;
        _erreur = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _supprimer() async {
    setState(() {
      _occupe = true;
      _erreur = null;
    });

    try {
      await _service.supprimerPhoto();
      if (!mounted) return;
      Navigator.pop(context, const ResultatPhoto(null));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _occupe = false;
        _erreur = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ---------- Interface ----------
  @override
  Widget build(BuildContext context) {
    final aUnePhoto = widget.photoActuelle != null && widget.photoActuelle!.isNotEmpty;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.account_circle, color: _couleur),
          SizedBox(width: 12),
          Text('Ma photo de profil'),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Aperçu
            _apercu != null
                ? CircleAvatar(radius: 70, backgroundImage: MemoryImage(_apercu!))
                : AvatarUtilisateur(
                    photo: widget.photoActuelle,
                    nom: widget.nom,
                    rayon: 70,
                  ),
            const SizedBox(height: 8),
            Text(
              _apercu != null
                  ? 'Aperçu de votre nouvelle photo'
                  : (aUnePhoto ? 'Votre photo actuelle' : 'Aucune photo pour le moment'),
              style: const TextStyle(fontSize: 13, color: Color(0xFF718096)),
            ),
            const SizedBox(height: 20),

            // Choix de la source
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _occupe ? null : _importer,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Importer'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _occupe ? null : _prendreAvecCamera,
                    icon: const Icon(Icons.photo_camera),
                    label: const Text('Caméra'),
                  ),
                ),
              ],
            ),

            if (aUnePhoto && _apercu == null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _occupe ? null : _supprimer,
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                label: const Text(
                  'Supprimer ma photo',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],

            if (_erreur != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _erreur!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _occupe ? null : () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
        ElevatedButton(
          onPressed: (_occupe || _apercu == null) ? null : _enregistrer,
          style: ElevatedButton.styleFrom(backgroundColor: _couleur),
          child: _occupe
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Enregistrer'),
        ),
      ],
    );
  }
}