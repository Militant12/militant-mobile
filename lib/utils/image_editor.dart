import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../services/language_service.dart';

const _channel = MethodChannel('com.militant.militant_flutter/image_editor');

/// Ouvre l'éditeur de rognage et de rotation sur une image choisie.
/// Renvoie l'image modifiée, l'originale si la personne annule, ou null
/// si aucune image n'a été choisie.
Future<XFile?> editPickedImage(BuildContext context, XFile? picked) async {
  if (picked == null) return null;
  // L'écran a pu être fermé pendant le choix de la photo.
  if (!context.mounted) return picked;
  final scheme = Theme.of(context).colorScheme;
  final title = LanguageService.instance.translate('edit_image');
  try {
    // Les couleurs du bas de l'éditeur suivent le thème de l'application.
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('setNightMode', {
        'dark': scheme.brightness == Brightness.dark,
      });
    }
    final cropped = await ImageCropper().cropImage(
      sourcePath: picked.path,
      compressQuality: 90,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: title,
          toolbarColor: scheme.surface,
          toolbarWidgetColor: scheme.onSurface,
          statusBarLight: scheme.brightness == Brightness.light,
          backgroundColor: scheme.surface,
          dimmedLayerColor: scheme.surface.withValues(alpha: 0.7),
          activeControlsWidgetColor: scheme.primary,
          cropFrameColor: scheme.onSurface,
          cropGridColor: scheme.onSurface.withValues(alpha: 0.5),
          lockAspectRatio: false,
        ),
        IOSUiSettings(title: title, rotateButtonsHidden: false),
      ],
    );
    return cropped == null ? picked : XFile(cropped.path);
  } catch (e) {
    debugPrint('Édition d\'image impossible : $e');
    return picked;
  } finally {
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('resetNightMode');
    }
  }
}
