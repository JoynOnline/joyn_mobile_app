import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'label_layout.dart';

/// 1.75 mm.
const _minFontSize = 14.0;

/// A black and white picture: one byte per dot, 1 where the printer burns.
class MonoBitmap {
  MonoBitmap(this.width, this.height, this.pixels)
    : assert(pixels.length == width * height);

  final int width;
  final int height;
  final Uint8List pixels;

  Uint8List row(int y) =>
      Uint8List.sublistView(pixels, y * width, (y + 1) * width);
}

/// Draws the label at one canvas unit per printer dot. Both the preview and the
/// printed picture come from here, so they cannot drift apart.
void paintLabel(Canvas canvas, LabelLayout layout) {
  final size = layout.size;
  canvas.drawRect(
    Rect.fromLTWH(0, 0, size.widthDots * 1.0, size.heightDots * 1.0),
    Paint()..color = const Color(0xFFFFFFFF),
  );

  final ink = Paint()
    ..color = const Color(0xFF000000)
    ..isAntiAlias = false;
  for (final block in layout.blocks) {
    canvas.drawRect(
      Rect.fromLTWH(
        block.left * 1.0,
        block.top * 1.0,
        block.width * 1.0,
        block.height * 1.0,
      ),
      ink,
    );
  }

  for (final (i, line) in layout.heading.indexed) {
    _paintLine(
      canvas,
      layout,
      line,
      layout.headingTop + i * layout.headingStep,
    );
  }
  _paintLine(canvas, layout, layout.content.caption, layout.textTop);
}

/// Draws one centered line, made smaller if that is what it takes to fit.
void _paintLine(Canvas canvas, LabelLayout layout, String line, int top) {
  TextPainter textAt(double fontSize) => TextPainter(
    text: TextSpan(
      text: line,
      style: TextStyle(
        color: const Color(0xFF000000),
        fontSize: fontSize,
        height: 1,
        fontWeight: FontWeight.w600,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  );

  final maxWidth = layout.maxTextWidth * 1.0;
  final fullSize = layout.textHeight * 1.0;
  var text = textAt(fullSize)..layout();
  if (text.width > maxWidth) {
    // Smaller than this cannot be read, so the rest is left out instead.
    final fitted = math.max(
      _minFontSize,
      fullSize * maxWidth / text.width * 0.98,
    );
    text.dispose();
    text = textAt(fitted)..layout(maxWidth: maxWidth);
  }
  text.paint(
    canvas,
    // Smaller text sits at the bottom of its space, so the label stays centered.
    Offset(
      (layout.size.widthDots - text.width) / 2,
      top + layout.textHeight - text.height,
    ),
  );
  text.dispose();
}

Future<MonoBitmap> rasterize(LabelLayout layout) async {
  final width = layout.size.widthDots;
  final height = layout.size.heightDots;
  final recorder = ui.PictureRecorder();
  paintLabel(Canvas(recorder), layout);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  final rgba = data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

  final pixels = Uint8List(width * height);
  for (var i = 0; i < pixels.length; i++) {
    final p = i * 4;
    final luma = 0.299 * rgba[p] + 0.587 * rgba[p + 1] + 0.114 * rgba[p + 2];
    pixels[i] = luma < 128 ? 1 : 0;
  }
  return MonoBitmap(width, height, pixels);
}
