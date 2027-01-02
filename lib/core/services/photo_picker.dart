import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import '../widgets/in_app_camera.dart';

/// Picks a photo. On Android the camera opens inside JOYN; if that fails, the
/// phone's camera app is used. Gallery picks use the system picker.
class PhotoPicker {
  PhotoPicker._();

  static final ImagePicker _picker = ImagePicker();

  static Future<XFile?> pickImage(
    BuildContext context, {
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
  }) {
    Future<XFile?> pick() => _picker.pickImage(
      source: source,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
    final inApp =
        source == ImageSource.camera &&
        defaultTargetPlatform == TargetPlatform.android;
    if (!inApp) return pick();
    if (!context.mounted) return Future.value();
    return InAppCamera.takePhoto(context, fallback: pick);
  }
}
