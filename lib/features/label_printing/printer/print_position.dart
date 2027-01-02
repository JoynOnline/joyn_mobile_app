import '../label/label_size.dart';

/// How far to move the print on the label, in printer dots. Printers and rolls
/// differ by a millimetre or two, so the user sets this once for theirs.
class PrintPosition {
  const PrintPosition({this.right = 0, this.down = 0});

  /// Negative moves left.
  final int right;

  /// Negative moves up.
  final int down;

  /// Half a millimetre.
  static const step = dotsPerMm ~/ 2;

  /// The furthest it can move in any direction: 3 mm.
  static const limit = 3 * dotsPerMm;

  PrintPosition move({int right = 0, int down = 0}) => PrintPosition(
    right: (this.right + right).clamp(-limit, limit),
    down: (this.down + down).clamp(-limit, limit),
  );
}
