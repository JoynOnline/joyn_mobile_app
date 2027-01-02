import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// How far to shrink an image before it is stored.
class ImageRules {
  final int maxDimension;
  final int jpegQuality;

  /// Tried when the result is over [maxBytes]. Text in photos stays readable.
  static const int lowerJpegQuality = 60;

  /// An image already this small, and within [maxDimension], is left alone.
  final int keepBelowBytes;

  /// A larger result is refused, or scaled down further if [shrinkToFit].
  final int maxBytes;
  final bool shrinkToFit;

  const ImageRules({
    required this.maxDimension,
    this.jpegQuality = 78,
    required this.keepBelowBytes,
    this.maxBytes = maxImageBytes,
    this.shrinkToFit = false,
  });

  /// The most an image may take after compression.
  static const int maxImageBytes = 1024 * 1024;

  /// Bills and other papers people need to read.
  static const attachment = ImageRules(
    maxDimension: 1920,
    keepBelowBytes: 300 * 1024,
  );

  /// Item, party and team photos.
  static const photo = ImageRules(
    maxDimension: 1024,
    keepBelowBytes: 200 * 1024,
  );

  /// Logos and signatures. The size keeps them within what Android can read
  /// from one SQLite row (2 MB).
  static const logo = ImageRules(
    maxDimension: 1024,
    keepBelowBytes: 200 * 1024,
    maxBytes: 500 * 1024,
    shrinkToFit: true,
  );
}

class UploadException implements Exception {
  final String message;
  const UploadException(this.message);

  @override
  String toString() => message;
}

String formatFileSize(int bytes) {
  if (bytes < 1024 * 1024) return '${math.max(1, (bytes / 1024).round())} KB';
  // Rounded up, so a file just over a limit does not read as the limit itself.
  final tenths = (bytes * 10 / (1024 * 1024)).ceil();
  return tenths % 10 == 0 ? '${tenths ~/ 10} MB' : '${tenths / 10} MB';
}

/// The image type from its own bytes, or null. File names can be wrong.
String? imageMimeOf(Uint8List b) {
  if (b.length < 12) return null;
  if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
    return 'image/png';
  }
  if (String.fromCharCodes(b, 0, 4) == 'RIFF' &&
      String.fromCharCodes(b, 8, 12) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

/// Resizes and re-encodes [bytes]: JPEG for photos, PNG when the image really
/// has transparent pixels. Slow for large images, so run it in an isolate.
Uint8List optimizeImage(Uint8List bytes, ImageRules rules) {
  final mime = imageMimeOf(bytes);
  if (mime == null) {
    throw const UploadException('Unsupported image. Use JPG, PNG or WEBP.');
  }

  img.Image? image;
  try {
    image = img.decodeImage(bytes);
  } catch (_) {}
  if (image == null) {
    throw const UploadException('This image could not be read.');
  }

  final fits =
      image.width <= rules.maxDimension && image.height <= rules.maxDimension;
  // WEBP is always converted: the invoice PDFs can only draw JPEG and PNG.
  final storable = mime != 'image/webp';
  if (fits && storable && bytes.length <= rules.keepBelowBytes) return bytes;

  image = img.bakeOrientation(image);
  if (image.hasPalette || image.format != img.Format.uint8) {
    image = image.convert(
      format: img.Format.uint8,
      numChannels: image.hasAlpha ? 4 : 3,
    );
  }
  final transparent = image.hasAlpha && image.any((p) => p.a < 255);

  var dimension = rules.maxDimension;
  while (true) {
    final scaled = fitImage(image, dimension);
    var out = transparent
        ? img.encodePng(scaled)
        : img.encodeJpg(scaled, quality: rules.jpegQuality);
    if (!transparent && !rules.shrinkToFit && out.length > rules.maxBytes) {
      out = img.encodeJpg(scaled, quality: ImageRules.lowerJpegQuality);
    }
    if (out.length <= rules.maxBytes) {
      return fits && storable && bytes.length <= out.length ? bytes : out;
    }
    if (!rules.shrinkToFit) {
      throw UploadException(
        'This image is ${formatFileSize(out.length)} after compression. '
        'The limit is ${formatFileSize(rules.maxBytes)}.',
      );
    }
    dimension =
        (scaled.width > scaled.height ? scaled.width : scaled.height) * 3 ~/ 4;
    if (dimension < 200) {
      throw const UploadException('This image is too large to upload.');
    }
  }
}

/// [image], or a copy scaled down to [maxDimension] on its longer side.
img.Image fitImage(img.Image image, int maxDimension) {
  if (image.width <= maxDimension && image.height <= maxDimension) return image;
  final wide = image.width >= image.height;
  return img.copyResize(
    image,
    width: wide ? maxDimension : null,
    height: wide ? null : maxDimension,
    interpolation: img.Interpolation.average,
  );
}
