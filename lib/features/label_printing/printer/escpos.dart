import 'dart:math' as math;
import 'dart:typed_data';

import '../label/label_layout.dart';
import '../label/label_raster.dart';
import '../label/label_size.dart';
import 'print_position.dart';

// Where the Tej's head starts on a 50 mm label, measured from photos of real
// prints. Small differences between rolls are corrected with [PrintPosition].

/// The head's first dot is at the label's left edge. The paper can sit about
/// 1 mm to either side of this, depending on how the roll was put in.
const _headLeftDots = 0;

/// Printing starts 0.75 mm below the label's top.
const _headTopDots = 6;

/// Blank space kept beside the code, because scanners need it. On the right the
/// head stops 2 mm before the edge, which is already enough.
const _sideMarginDots = 2 * dotsPerMm;

/// Blank space kept at the end, so a print never reaches the next label.
const _endMarginDots = 2 * dotsPerMm;

/// One label as an ESC/POS job, the language the Seznik Tej speaks.
///
/// The Tej prints anything that is not a command as text, so the picture's
/// declared size must match the bytes that follow it exactly.
///
/// The label commands (`1f 11 51`, `1d 0c`, `1f 11 50`) and the wake-up and
/// finish codes were confirmed on a real Tej by the BenchMate project:
/// https://github.com/Chidambaramvalathappan/BenchMate
///
/// [position] moves the print, but never so far that part of it is cut off or
/// lands on the next label.
Uint8List buildEscPosLabel(
  MonoBitmap bitmap, {
  PrintPosition position = const PrintPosition(),
}) {
  final ink = _inkBounds(bitmap);
  if (ink == null) throw ArgumentError('There is nothing to print.');

  // A wide barcode can stick out past the head by a few dots, so these limits
  // also pull it back in when no move was asked for.
  const width = LabelLayout.maxPrintDots;
  final int mostLeft = _sideMarginDots - ink.left;
  final int mostRight = _headLeftDots + width - 1 - ink.right;
  final int lowest = math.min(mostLeft, mostRight);
  final right = position.right.clamp(lowest, mostRight);
  final int mostUp = _headTopDots - ink.top;
  final int mostDown = bitmap.height - _endMarginDots - 1 - ink.bottom;
  final int highest = math.min(mostUp, mostDown);
  final down = position.down.clamp(highest, mostDown);

  final bytesPerRow = (width + 7) ~/ 8;
  final rows = ink.bottom + down - _headTopDots + 1;
  final picture = Uint8List(bytesPerRow * rows);
  for (var y = ink.top; y <= ink.bottom; y++) {
    final row = bitmap.row(y);
    final toRow = y + down - _headTopDots;
    if (toRow < 0) continue;
    for (var x = ink.left; x <= ink.right; x++) {
      final toX = x + right - _headLeftDots;
      if (row[x] == 1 && toX >= 0 && toX < width) {
        picture[toRow * bytesPerRow + (toX >> 3)] |= 0x80 >> (toX & 7);
      }
    }
  }

  return (BytesBuilder(copy: false)
        ..add([0x10, 0xff, 0xf1, 0x03, ...List.filled(12, 0)]) // wake up
        ..add([0x1b, 0x40]) // reset
        ..add([0x1f, 0x11, 0x51]) // line up the label for printing
        ..add([
          0x1d, 0x76, 0x30, 0x00, // picture, followed by its size
          bytesPerRow & 0xff, bytesPerRow >> 8,
          rows & 0xff, rows >> 8,
        ])
        ..add(picture)
        ..add([0x1d, 0x0c]) // feed to the gap before the next label
        ..add([0x1f, 0x11, 0x50]) // line up the label for tearing off
        ..add([0x10, 0xff, 0xf1, 0x45])) // finish
      .takeBytes();
}

/// The smallest box holding every black dot, or null when there are none.
({int left, int top, int right, int bottom})? _inkBounds(MonoBitmap bitmap) {
  var (left, top, right, bottom) = (bitmap.width, -1, -1, -1);
  for (var y = 0; y < bitmap.height; y++) {
    final row = bitmap.row(y);
    final first = row.indexOf(1);
    if (first < 0) continue;
    if (top < 0) top = y;
    bottom = y;
    left = math.min(left, first);
    right = math.max(right, row.lastIndexOf(1));
  }
  return top < 0 ? null : (left: left, top: top, right: right, bottom: bottom);
}
