import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../services/language_service.dart';

/// Ouvre l'éditeur de rognage et de rotation sur une image choisie.
/// Renvoie l'image modifiée, l'originale si la personne annule, ou null
/// si aucune image n'a été choisie.
Future<XFile?> editPickedImage(XFile? picked) async {
  if (picked == null) return null;
  final title = LanguageService.instance.translate('edit_image');
  try {
    final cropped = await ImageCropper().cropImage(
      sourcePath: picked.path,
      compressQuality: 90,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: title,
          toolbarColor: const Color(0xFF111111),
          toolbarWidgetColor: Colors.white,
          activeControlsWidgetColor: const Color(0xFFBE1E1E),
          lockAspectRatio: false,
        ),
        IOSUiSettings(title: title, rotateButtonsHidden: false),
      ],
    );
    return cropped == null ? picked : XFile(cropped.path);
  } catch (e) {
    debugPrint('Édition d\'image impossible : $e');
    return picked;
  }
}
