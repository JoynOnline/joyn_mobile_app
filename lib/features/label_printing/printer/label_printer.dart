import '../label/label_raster.dart';
import 'escpos.dart';
import 'print_position.dart';
import 'printer_link.dart';

/// Sends labels over a connected [PrinterLink].
class LabelPrinter {
  LabelPrinter(
    this._link, {
    this.timePerLabel = const Duration(milliseconds: 2500),
  });

  final PrinterLink _link;

  /// Time for the printer to print one label and feed to the next. It does not
  /// say when it has finished, and sending sooner can overfill its memory.
  final Duration timePerLabel;

  /// Sends one job per copy, so a copy can never turn into more than one label.
  Future<void> printLabels(
    MonoBitmap bitmap, {
    required int copies,
    PrintPosition position = const PrintPosition(),
  }) async {
    final job = buildEscPosLabel(bitmap, position: position);
    var lost = false;
    final subscription = _link.events.listen((event) {
      if (event is ConnectionLost) lost = true;
    });
    try {
      for (var copy = 0; copy < copies; copy++) {
        await _link.write(job);
        await Future<void>.delayed(timePerLabel);
        if (lost) {
          throw const PrinterException(
            'The connection to the printer was lost. Check the label before '
            'printing again.',
          );
        }
      }
    } finally {
      await subscription.cancel();
    }
  }
}
