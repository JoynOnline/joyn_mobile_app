import 'package:flutter/material.dart';
import '../theme/joyn_colors.dart';
import 'update_service.dart' show scaffoldMessengerKey;

/// The one place that shows toasts, so their colors stay the same everywhere:
/// green for success, red for everything else unless a [color] is given.
///
/// For an API result:
/// `ToastService.show(res['message'] ?? 'Saved', success: res['success'] == true);`
class ToastService {
  ToastService._();

  /// For messages that are neither a success nor an error, such as "Copied".
  static const Color info = JoynColors.primary;

  static void show(
    String label, {
    bool success = false,
    Color? color,
    Duration duration = const Duration(seconds: 4),
    SnackBarAction? action,
  }) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(label, style: const TextStyle(color: Colors.white)),
        backgroundColor:
            color ?? (success ? JoynColors.success : JoynColors.error),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: duration,
        action: action,
      ),
    );
  }
}
