import 'dart:convert';
import 'dart:math' as math;

import 'package:barcode/barcode.dart';

import 'barcode_format.dart';
import 'gs1_databar.dart';
import 'label_content.dart';
import 'label_size.dart';

/// A black rectangle: a whole bar, or a run of squares in one QR code row.
typedef Block = ({int left, int top, int width, int height});

/// Where everything goes on a label, in printer dots.
///
/// Blocks always cover whole dots. An edge that falls between two dots gets
/// rounded by the printer, which is what makes small codes unscannable.
class LabelLayout {
  const LabelLayout._({
    required this.size,
    required this.content,
    required this.moduleDots,
    required this.blocks,
    required this.codeTop,
    required this.codeHeight,
    required this.textTop,
    required this.textHeight,
    required this.heading,
    required this.headingTop,
  });

  /// The widest area the printer reaches: 48 mm, less than a 50 mm label.
  static const maxPrintDots = 48 * dotsPerMm;

  final LabelSize size;
  final LabelContent content;

  /// Width of the thinnest bar, or of one QR code square.
  final int moduleDots;
  final List<Block> blocks;
  final int codeTop;
  final int codeHeight;
  final int textTop;
  final int textHeight;

  /// Lines above the code, such as a product's name and price.
  final List<String> heading;
  final int headingTop;

  /// From the top of one heading line to the top of the next.
  int get headingStep => textHeight + _lineGap(size);

  /// Leaves 3 mm on each side, so the text stays centered under the code.
  int get maxTextWidth =>
      math.min(size.widthDots - 6 * dotsPerMm, maxPrintDots);

  /// The most lines that fit above the code.
  static const maxHeadingLines = 2;

  static int _lineGap(LabelSize size) => size.heightDots ~/ 40;

  /// [heading] goes above the code, one line of the label per line of text.
  static LabelLayout build(
    LabelContent content,
    LabelSize size, {
    String heading = '',
  }) {
    final lines = [
      for (final line in heading.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ].take(maxHeadingLines).toList();
    return switch (content.format) {
      null => _qrCode(content, size, lines),
      final format => _barcode(content, format, size, lines),
    };
  }

  static LabelLayout _barcode(
    LabelContent content,
    BarcodeFormat format,
    LabelSize size,
    List<String> heading,
  ) {
    // The thinnest bar allowed is 2 dots (0.25 mm); thinner ones often fail to
    // scan from a 203 dpi printer.
    const minModule = 2;
    const maxModule = 4;

    final data = content.data;
    final code = switch (format) {
      BarcodeFormat.code128 => _draw(Barcode.code128(), data),
      BarcodeFormat.ean13 => _draw(Barcode.ean13(), data),
      BarcodeFormat.upcA => _draw(Barcode.upcA(), data),
      BarcodeFormat.ean8 => _draw(Barcode.ean8(), data),
      BarcodeFormat.code39 => _draw(Barcode.code39(), data),
      BarcodeFormat.itf14 => _draw(Barcode.itf14(drawBorder: false), data),
      BarcodeFormat.codabar => _draw(Barcode.codabar(), data),
      BarcodeFormat.gs1DataBar => _dataBar(data),
    };
    // The blank space each side, in thin bars. EAN-13 needs the most, 11.
    final quietModules = format == BarcodeFormat.ean13 ? 11 : 10;

    final printable = math.min(size.widthDots, maxPrintDots);
    final height = size.heightDots * 9 ~/ 20;
    var module = maxModule;
    // The blank space may use the label's edges, which the printer leaves white.
    while (code.modules * module > printable ||
        (code.modules + 2 * quietModules) * module > size.widthDots ||
        // GS1 DataBar must be at least 33 modules high.
        (format == BarcodeFormat.gs1DataBar && 33 * module > height)) {
      module--;
      if (module < minModule) {
        throw LabelException(
          'This is too long for a ${format.label} barcode on a ${size.name} '
          'label. Try a QR code.',
        );
      }
    }

    final left = (size.widthDots - code.modules * module) ~/ 2;
    final textHeight = size.heightDots ~/ 10;
    final gap = _lineGap(size);
    final headingHeight = heading.length * (textHeight + gap);
    final headingTop =
        (size.heightDots - headingHeight - height - gap - textHeight) ~/ 2;
    final top = headingTop + headingHeight;

    return LabelLayout._(
      size: size,
      content: content,
      moduleDots: module,
      blocks: [
        for (final bar in code.blocks)
          (
            left: left + bar.left * module,
            top: top,
            width: bar.width * module,
            height: height,
          ),
      ],
      codeTop: top,
      codeHeight: height,
      textTop: top + height + gap,
      textHeight: textHeight,
      heading: heading,
      headingTop: headingTop,
    );
  }

  static LabelLayout _qrCode(
    LabelContent content,
    LabelSize size,
    List<String> heading,
  ) {
    const minModule = 3;
    const maxModule = 8;
    // QR codes need blank space of 4 squares on every side.
    const quietModules = 4;

    final textHeight = size.heightDots ~/ 10;
    final lineGap = _lineGap(size);
    final headingHeight = heading.isEmpty
        ? 0
        : heading.length * (textHeight + lineGap) - lineGap;
    // From the top: blank space, code, blank space, text, blank space. A
    // heading adds itself and one more blank space above the code.
    final spaces = heading.isEmpty ? 3 : 4;
    bool fits(int modules, int module) =>
        (modules + spaces * quietModules) * module +
                headingHeight +
                textHeight <=
            size.heightDots &&
        (modules + 2 * quietModules) * module <= size.widthDots;

    final tooLong = LabelException(
      'This is too much for a QR code on a ${size.name} label. Shorten it'
      '${heading.isEmpty ? '' : ' or remove the text above the code'}.',
    );
    // More than the largest QR code holds, which the library cannot draw.
    if (utf8.encode(content.data).length > 2331) throw tooLong;
    // Medium correction still scans with about 15% of the code damaged. Long
    // content that only fits with low correction, 7%, gets that.
    var code = _draw(
      Barcode.qrCode(errorCorrectLevel: BarcodeQRCorrectionLevel.medium),
      content.data,
    );
    if (!fits(code.modules, minModule)) {
      code = _draw(
        Barcode.qrCode(errorCorrectLevel: BarcodeQRCorrectionLevel.low),
        content.data,
      );
    }
    var module = maxModule;
    while (!fits(code.modules, module)) {
      if (--module < minModule) throw tooLong;
    }

    final side = code.modules * module;
    final gap = quietModules * module;
    final left = (size.widthDots - side) ~/ 2;
    final above = heading.isEmpty ? 0 : headingHeight + gap;
    final headingTop = (size.heightDots - above - side - gap - textHeight) ~/ 2;
    final top = headingTop + above;

    return LabelLayout._(
      size: size,
      content: content,
      moduleDots: module,
      blocks: [
        for (final run in code.blocks)
          (
            left: left + run.left * module,
            top: top + run.top * module,
            width: run.width * module,
            height: module,
          ),
      ],
      codeTop: top,
      codeHeight: side,
      textTop: top + side + gap,
      textHeight: textHeight,
      heading: heading,
      headingTop: headingTop,
    );
  }

  /// The code's black parts counted in modules, its smallest unit.
  static ({int modules, List<Block> blocks}) _draw(
    Barcode barcode,
    String data,
  ) {
    const width = 1000.0;
    final drawn = barcode
        .make(data, width: width, height: width)
        .whereType<BarcodeBar>()
        .toList();
    // Every kind of code has parts that are a single module wide.
    final unit = drawn.map((bar) => bar.width).reduce(math.min);
    return _measure([
      for (final bar in drawn)
        if (bar.black)
          (
            left: (bar.left / unit).round(),
            top: (bar.top / unit).round(),
            width: (bar.width / unit).round(),
            height: (bar.height / unit).round(),
          ),
    ]);
  }

  static ({int modules, List<Block> blocks}) _dataBar(String gtin) {
    final blocks = <Block>[];
    var left = 0;
    for (final (i, width) in gs1DataBarWidths(gtin).indexed) {
      if (i.isOdd) blocks.add((left: left, top: 0, width: width, height: 1));
      left += width;
    }
    return _measure(blocks);
  }

  /// Leaves out white modules at the ends, which some kinds include.
  static ({int modules, List<Block> blocks}) _measure(List<Block> blocks) {
    final left = blocks.map((b) => b.left).reduce(math.min);
    final right = blocks.map((b) => b.left + b.width).reduce(math.max);
    return (
      modules: right - left,
      blocks: [
        for (final b in blocks)
          (left: b.left - left, top: b.top, width: b.width, height: b.height),
      ],
    );
  }
}
