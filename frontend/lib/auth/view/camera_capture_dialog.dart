// Fenêtre de prise de photo avec la caméra (ordinateur ou téléphone).
//
// Sur le web, le navigateur demande l'autorisation d'utiliser la caméra ;
// elle ne fonctionne que sur http://localhost ou en https.
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

class CameraCaptureDialog extends StatefulWidget {
  const CameraCaptureDialog({super.key});

  /// Ouvre la caméra et retourne les octets de la photo prise (null si annulé).
  static Future<Uint8List?> ouvrir(BuildContext context) {
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const CameraCaptureDialog(),
    );
  }

  @override
  State<CameraCaptureDialog> createState() => _CameraCaptureDialogState();
}

class _CameraCaptureDialogState extends State<CameraCaptureDialog> {
  CameraController? _controller;
  String? _erreur;
  bool _capture = false;

  @override
  void initState() {
    super.initState();
    _initialiser();
  }

  Future<void> _initialiser() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _erreur = 'Aucune caméra détectée sur cet appareil.');
        return;
      }

      // Caméra frontale si elle existe (selfie), sinon la première
      final choisie = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        choisie,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on CameraException catch (e) {
      if (!mounted) return;
      final refuse = e.code.toLowerCase().contains('denied') ||
          e.code.toLowerCase().contains('permission');
      setState(() {
        _erreur = refuse
            ? 'Accès à la caméra refusé. Autorisez-la dans le navigateur '
                '(icône de cadenas à gauche de l\'adresse), puis réessayez.'
            : 'Caméra indisponible (${e.description ?? e.code}).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = 'Caméra indisponible : $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _prendre() async {
    final controller = _controller;
    if (controller == null || _capture) return;

    setState(() => _capture = true);
    try {
      final fichier = await controller.takePicture();
      final octets = await fichier.readAsBytes();
      if (!mounted) return;
      Navigator.pop(context, octets);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _capture = false;
        _erreur = 'Impossible de prendre la photo : $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    Widget contenu;
    if (_erreur != null) {
      contenu = Padding(
        padding: const EdgeInsets.all(8),
        child: Text(_erreur!, style: const TextStyle(color: Colors.red)),
      );
    } else if (controller == null) {
      contenu = const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      contenu = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: CameraPreview(controller),
        ),
      );
    }

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.photo_camera, color: Color(0xFF2D7A8F)),
          SizedBox(width: 12),
          Text('Prendre une photo'),
        ],
      ),
      content: SizedBox(width: 420, child: contenu),
      actions: [
        TextButton(
          onPressed: _capture ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ElevatedButton.icon(
          onPressed: (controller == null || _capture) ? null : _prendre,
          icon: const Icon(Icons.camera_alt),
          label: const Text('Capturer'),
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2D7A8F)),
        ),
      ],
    );
  }
}