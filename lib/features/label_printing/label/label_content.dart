import 'barcode_format.dart';

/// Why something cannot be put on a label, in words for the user.
class LabelException implements Exception {
  const LabelException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum CodeType {
  barcode('Barcode'),
  qrCode('QR code');

  const CodeType(this.label);

  final String label;
}

/// Checked data, ready to be drawn.
class LabelContent {
  const LabelContent.barcode(
    BarcodeFormat this.format, {
    required this.data,
    required this.caption,
  });

  const LabelContent.qrCode({required this.data, required this.caption})
    : format = null;

  /// Null for a QR code.
  final BarcodeFormat? format;

  /// What a scanner reads.
  final String data;

  /// The text printed under the code. Never holds anything secret.
  final String caption;

  CodeType get type => format == null ? CodeType.qrCode : CodeType.barcode;
}
