import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'image_optimizer.dart';

/// A document made as small as is safe.
class CompressedDocument {
  final Uint8List bytes;

  /// 'gzip' if [bytes] must be unpacked before use, else ''.
  final String encoding;

  const CompressedDocument(this.bytes, this.encoding);
}

/// Shrinks the pictures inside a PDF, DOCX or XLSX, then packs any document
/// that still gets smaller. Text is never changed. When something in a file is
/// not understood, that part is left as it is. Slow, so run it in an isolate.
CompressedDocument compressDocument(Uint8List bytes, String extension) {
  var result = bytes;
  try {
    final smaller = switch (extension) {
      'pdf' => _PdfShrinker(bytes).run(),
      'docx' || 'xlsx' => _shrinkOffice(bytes),
      _ => bytes,
    };
    if (smaller.length < bytes.length) result = smaller;
  } catch (_) {
    // An unusual file. Keep the original.
  }
  final packed = Uint8List.fromList(GZipCodec(level: 9).encode(result));
  return packed.length < result.length * 0.95
      ? CompressedDocument(packed, 'gzip')
      : CompressedDocument(result, '');
}

/// Whether the contents are what the file name says.
bool documentMatches(Uint8List b, String extension) {
  bool starts(List<int> magic) =>
      b.length >= magic.length &&
      [for (var i = 0; i < magic.length; i++) b[i] == magic[i]].every((x) => x);
  return switch (extension) {
    'pdf' =>
      latin1
          .decode(Uint8List.sublistView(b, 0, math.min(1024, b.length)))
          .contains('%PDF-'),
    // The list of contents is at the end, so a cut-off file has none.
    'docx' || 'xlsx' =>
      starts(const [0x50, 0x4B, 0x03, 0x04]) &&
          latin1
              .decode(Uint8List.sublistView(b, math.max(0, b.length - 65557)))
              .contains('PK\x05\x06'),
    'doc' || 'xls' => starts(const [0xD0, 0xCF, 0x11, 0xE0]),
    'txt' => !b.contains(0),
    _ => false,
  };
}

/// The number of colour channels of a JPEG we can safely re-encode, or null.
int? _jpegChannels(Uint8List b) {
  if (imageMimeOf(b) != 'image/jpeg') return null;
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) return null;
    final marker = b[i + 1];
    if (marker == 0xFF) {
      i++;
      continue;
    }
    final length = b[i + 2] << 8 | b[i + 3];
    // Adobe files may hold plain RGB, which would come out in wrong colours.
    if (marker == 0xEE &&
        length >= 14 &&
        i + 15 < b.length &&
        latin1.decode(b.sublist(i + 4, i + 9)) == 'Adobe' &&
        b[i + 15] != 1) {
      return null;
    }
    if (marker >= 0xC0 &&
        marker <= 0xCF &&
        !const {0xC4, 0xC8, 0xCC}.contains(marker)) {
      final height = b[i + 5] << 8 | b[i + 6];
      final width = b[i + 7] << 8 | b[i + 8];
      if (width * height > 50000000) return null; // Protects phone memory.
      return b[i + 9];
    }
    i += 2 + length;
  }
  return null;
}

/// A smaller copy of a JPEG with the same settings as photos, or null.
(Uint8List, int, int)? _shrinkJpeg(Uint8List bytes) {
  if (bytes.length < 50 * 1024) return null;
  final image = img.decodeJpg(bytes);
  if (image == null) return null;
  const rules = ImageRules.attachment;
  final scaled = fitImage(image, rules.maxDimension);
  final out = img.encodeJpg(scaled, quality: rules.jpegQuality);
  return out.length < bytes.length * 0.9
      ? (out, scaled.width, scaled.height)
      : null;
}

// ------------------------------------------------------------- DOCX and XLSX

/// Both are ZIP files, with their pictures in a `media` folder.
Uint8List _shrinkOffice(Uint8List bytes) {
  final source = ZipDecoder().decodeBytes(bytes, verify: true);
  final total = source.files.fold<int>(0, (sum, f) => sum + f.size);
  final signed = source.files.any((f) => f.name.startsWith('_xmlsignatures/'));
  final readable = source.files.any((f) => f.name == '[Content_Types].xml');
  if (!readable || signed || total > 200 * 1024 * 1024) return bytes;

  final target = Archive();
  for (final file in source.files) {
    if (!file.isFile) continue;
    var content = file.readBytes()!;
    final name = file.name.toLowerCase();
    if (name.contains('/media/')) {
      if (name.endsWith('.jpg') || name.endsWith('.jpeg')) {
        if (const {1, 3}.contains(_jpegChannels(content))) {
          content = _shrinkJpeg(content)?.$1 ?? content;
        }
      } else if (name.endsWith('.png')) {
        // Must stay a PNG: the document refers to it by name and type.
        final image = img.decodePng(content);
        const max = 1920;
        if (image != null && (image.width > max || image.height > max)) {
          final out = img.encodePng(fitImage(image, max));
          if (out.length < content.length) content = out;
        }
      }
    }
    target.addFile(ArchiveFile.bytes(file.name, content));
  }
  return ZipEncoder().encodeBytes(target, level: 9);
}

// ----------------------------------------------------------------------- PDF

class _Entry {
  /// As in the PDF format: 0 unused, 1 at offset [a], 2 inside object [a].
  final int type;
  final int a;
  final int b;
  const _Entry(this.type, this.a, this.b);
}

/// Replaces large JPEG pictures and packs unpacked streams. All other bytes are
/// copied as they are, and a new table of object positions is added.
class _PdfShrinker {
  _PdfShrinker(this.bytes) : text = latin1.decode(bytes);

  final Uint8List bytes;

  /// The same bytes as text, so positions match.
  final String text;
  final Map<int, _Entry> _entries = {};
  Map<String, String>? _trailer;

  Uint8List run() {
    // Changing a signed file breaks its signature; encrypted pictures cannot
    // be read.
    if (!text.startsWith('%PDF-') ||
        text.contains('/ByteRange') ||
        text.contains('/Encrypt')) {
      return bytes;
    }
    final at = text.lastIndexOf('startxref');
    _readPositions(int.parse(_word.matchAsPrefix(text, _skip(at + 9))![0]!));

    final changes = <(int, int, Uint8List)>[];
    for (final MapEntry(key: number, value: e) in _entries.entries) {
      if (e.type != 1) continue;
      final head = RegExp(r'\s*(\d+)\s+(\d+)\s+obj').matchAsPrefix(text, e.a);
      if (head == null || int.parse(head[1]!) != number) {
        throw const FormatException('Positions do not match');
      }
      final change = _shrinkObject(head.end);
      if (change != null) changes.add(change);
    }
    if (changes.isEmpty) return bytes;
    changes.sort((x, y) => x.$1.compareTo(y.$1));

    final out = BytesBuilder(copy: false);
    var from = 0;
    for (final (start, end, data) in changes) {
      out.add(Uint8List.sublistView(bytes, from, start));
      out.add(data);
      from = end;
    }
    out.add(Uint8List.sublistView(bytes, from));
    _writePositions(out, changes);
    return out.takeBytes();
  }

  // ---- reading

  static final _word = RegExp(r'[^\s()<>\[\]{}/%]+');
  static final _space = RegExp(r'(?:[\x00\t\n\f\r ]|%[^\r\n]*)*');

  int _skip(int i) => _space.matchAsPrefix(text, i)!.end;

  /// The end of the value that starts at [i].
  int _valueEnd(int i) {
    if (text.startsWith('<<', i)) return _dict(i).$2;
    switch (text[i]) {
      case '[':
        i = _skip(i + 1);
        while (text[i] != ']') {
          i = _skip(_valueEnd(i));
        }
        return i + 1;
      case '(':
        var depth = 0;
        for (; ; i++) {
          if (text[i] == r'\') {
            i++;
          } else if (text[i] == '(') {
            depth++;
          } else if (text[i] == ')' && --depth == 0) {
            return i + 1;
          }
        }
      case '<':
        return text.indexOf('>', i) + 1;
      case '/':
        return _word.matchAsPrefix(text, i + 1)?.end ?? i + 1;
    }
    final reference = RegExp(r'\d+\s+\d+\s+R\b').matchAsPrefix(text, i);
    return reference?.end ?? _word.matchAsPrefix(text, i)!.end;
  }

  /// The dictionary at [i], values as written, and where it ends.
  (Map<String, String>, int) _dict(int i) {
    final result = <String, String>{};
    i = _skip(i + 2);
    while (!text.startsWith('>>', i)) {
      final keyEnd = _valueEnd(i);
      final start = _skip(keyEnd);
      final end = _valueEnd(start);
      result[text.substring(i + 1, keyEnd)] = text.substring(start, end);
      i = _skip(end);
    }
    return (result, i + 2);
  }

  /// Newest positions first: an earlier one for the same object is outdated.
  void _readPositions(int start) {
    final queue = [start];
    final seen = <int>{};
    while (queue.isNotEmpty) {
      var i = _skip(queue.removeAt(0));
      if (!seen.add(i)) continue;
      final found = <int, _Entry>{};
      Map<String, String> dict;
      if (text.startsWith('xref', i)) {
        i = _skip(i + 4);
        final row = RegExp(r'(\d+)\s+(\d+)\s*([nf])?\s*');
        while (!text.startsWith('trailer', i)) {
          final head = row.matchAsPrefix(text, i)!;
          var number = int.parse(head[1]!);
          i = head.end;
          for (var n = int.parse(head[2]!); n > 0; n--, number++) {
            final m = row.matchAsPrefix(text, i)!;
            found[number] = _Entry(
              m[3] == 'n' ? 1 : 0,
              int.parse(m[1]!),
              int.parse(m[2]!),
            );
            i = m.end;
          }
        }
        dict = _dict(_skip(i + 7)).$1;
        final extra = dict['XRefStm'];
        if (extra != null) {
          _readPositionStream(int.parse(extra), found);
        }
      } else {
        dict = _readPositionStream(i, found);
      }
      _trailer ??= dict;
      found.forEach((k, v) => _entries.putIfAbsent(k, () => v));
      final previous = dict['Prev'];
      if (previous != null) queue.add(int.parse(previous));
    }
  }

  Map<String, String> _readPositionStream(int i, Map<int, _Entry> found) {
    final head = RegExp(r'\s*\d+\s+\d+\s+obj').matchAsPrefix(text, i)!;
    final (dict, end) = _dict(_skip(head.end));
    final (start, length) = _streamAt(dict, end)!;
    List<int> data = Uint8List.sublistView(bytes, start, start + length);
    if (dict['Filter'] != null) {
      if (!dict['Filter']!.contains('/FlateDecode')) {
        throw const FormatException('Unknown filter');
      }
      data = zlib.decode(data);
    }
    final widths = _numbers(dict['W']!);
    final size = widths[0] + widths[1] + widths[2];
    final parms = dict['DecodeParms'] ?? '';
    int parm(String key) =>
        int.parse(RegExp('/$key\\s+(\\d+)').firstMatch(parms)?[1] ?? '1');
    if (parm('Predictor') >= 10) data = _undoPredictor(data, parm('Columns'));

    final index = dict['Index'] == null
        ? [0, int.parse(dict['Size']!)]
        : _numbers(dict['Index']!);
    var p = 0;
    int read(int width, int missing) {
      if (width == 0) return missing;
      var value = 0;
      for (var n = 0; n < width; n++) {
        value = value << 8 | data[p++];
      }
      return value;
    }

    for (var n = 0; n < index.length; n += 2) {
      for (var k = 0; k < index[n + 1] && p + size <= data.length; k++) {
        final entry = _Entry(
          read(widths[0], 1),
          read(widths[1], 0),
          read(widths[2], 0),
        );
        // In a file with both kinds, the table marks these as unused.
        found[index[n] + k] = entry;
      }
    }
    return dict;
  }

  static List<int> _numbers(String s) => [
    for (final m in RegExp(r'\d+').allMatches(s)) int.parse(m[0]!),
  ];

  static Uint8List _undoPredictor(List<int> data, int columns) {
    final rows = data.length ~/ (columns + 1);
    final out = Uint8List(rows * columns);
    for (var r = 0; r < rows; r++) {
      final filter = data[r * (columns + 1)];
      for (var c = 0; c < columns; c++) {
        final at = r * columns + c;
        final left = c > 0 ? out[at - 1] : 0;
        final up = r > 0 ? out[at - columns] : 0;
        final corner = r > 0 && c > 0 ? out[at - columns - 1] : 0;
        final guess = switch (filter) {
          0 => 0,
          1 => left,
          2 => up,
          3 => (left + up) ~/ 2,
          4 => _paeth(left, up, corner),
          _ => throw const FormatException('Unknown predictor'),
        };
        out[at] = data[r * (columns + 1) + 1 + c] + guess;
      }
    }
    return out;
  }

  static int _paeth(int a, int b, int c) {
    final p = a + b - c;
    final pa = (p - a).abs(), pb = (p - b).abs(), pc = (p - c).abs();
    return pa <= pb && pa <= pc ? a : (pb <= pc ? b : c);
  }

  /// Start and length of the stream after a dictionary that ends at [i].
  (int, int)? _streamAt(Map<String, String> dict, int i) {
    i = _skip(i);
    if (!text.startsWith('stream', i)) return null;
    i += 6;
    if (text[i] == '\r') i++;
    if (text[i] == '\n') i++;
    final value = dict['Length'];
    if (value == null) return null;
    var length = int.tryParse(value);
    if (length == null) {
      final entry = _entries[int.parse(value.split(RegExp(r'\s+')).first)];
      if (entry?.type != 1) return null;
      final m = RegExp(
        r'\s*\d+\s+\d+\s+obj\s*(\d+)',
      ).matchAsPrefix(text, entry!.a);
      if (m == null) return null;
      length = int.parse(m[1]!);
    }
    final end = i + length;
    if (end > text.length) return null;
    return RegExp(r'\s*endstream').matchAsPrefix(text, end) == null
        ? null
        : (i, length);
  }

  // ---- changing

  /// What to put in place of the dictionary and stream at [i], if smaller.
  (int, int, Uint8List)? _shrinkObject(int i) {
    final start = _skip(i);
    if (!text.startsWith('<<', start)) return null;
    final (dict, dictEnd) = _dict(start);
    final stream = _streamAt(dict, dictEnd);
    if (stream == null || dict['Type'] == '/XRef') return null;
    final (from, length) = stream;
    final data = Uint8List.sublistView(bytes, from, from + length);

    Uint8List? smaller;
    final filter = dict['Filter']?.replaceAll(RegExp(r'[\[\]\s]'), '');
    if (filter == null) {
      if (length < 1024 || dict['Type'] == '/Metadata') return null;
      smaller = Uint8List.fromList(ZLibCodec(level: 9).encode(data));
      if (smaller.length >= length) return null;
      dict['Filter'] = '/FlateDecode';
    } else if (filter == '/DCTDecode' &&
        dict['Subtype'] == '/Image' &&
        !dict.containsKey('Decode') &&
        !dict.containsKey('DecodeParms') &&
        !(dict['Mask']?.startsWith('[') ?? false)) {
      final channels = _jpegChannels(data);
      // The result always has three channels.
      final gray = channels == 1 && dict['ColorSpace'] == '/DeviceGray';
      if (channels != 3 && !gray) return null;
      final result = _shrinkJpeg(data);
      if (result == null) return null;
      smaller = result.$1;
      dict['Width'] = '${result.$2}';
      dict['Height'] = '${result.$3}';
      if (gray) dict['ColorSpace'] = '/DeviceRGB';
    }
    if (smaller == null) return null;
    dict['Length'] = '${smaller.length}';
    final out = BytesBuilder()
      ..add(latin1.encode('${_write(dict)}\nstream\n'))
      ..add(smaller)
      ..add(latin1.encode('\n'));
    return (start, from + length, out.takeBytes());
  }

  static String _write(Map<String, String> dict) =>
      '<<${dict.entries.map((e) => '/${e.key} ${e.value}').join('\n')}>>';

  void _writePositions(BytesBuilder out, List<(int, int, Uint8List)> changes) {
    int moved(int offset) {
      var shift = 0;
      for (final (start, end, data) in changes) {
        if (start >= offset) break;
        shift += data.length - (end - start);
      }
      return offset + shift;
    }

    final trailer = Map.of(_trailer!)
      ..removeWhere(
        (k, _) => const {
          'Prev',
          'XRefStm',
          'W',
          'Index',
          'Filter',
          'DecodeParms',
          'Length',
          'Type',
        }.contains(k),
      );
    var size = _entries.keys.reduce(math.max) + 1;
    out.add(latin1.encode('\n'));
    final position = out.length;

    if (_entries.values.any((e) => e.type == 2)) {
      final own = size++;
      final rows = BytesBuilder();
      for (var n = 0; n < size; n++) {
        final e = n == own
            ? _Entry(1, position, 0)
            : _entries[n] ?? const _Entry(0, 0, 65535);
        final a = n != own && e.type == 1 ? moved(e.a) : e.a;
        rows.add([
          e.type,
          a >> 24 & 255,
          a >> 16 & 255,
          a >> 8 & 255,
          a & 255,
          e.b >> 8 & 255,
          e.b & 255,
        ]);
      }
      final data = zlib.encode(rows.takeBytes());
      trailer.addAll({
        'Type': '/XRef',
        'Size': '$size',
        'W': '[1 4 2]',
        'Filter': '/FlateDecode',
        'Length': '${data.length}',
      });
      out
        ..add(latin1.encode('$own 0 obj\n${_write(trailer)}\nstream\n'))
        ..add(data)
        ..add(latin1.encode('\nendstream\nendobj\n'));
    } else {
      trailer['Size'] = '$size';
      final table = StringBuffer('xref\n0 $size\n');
      for (var n = 0; n < size; n++) {
        final e = _entries[n];
        final used = e?.type == 1;
        final offset = '${used ? moved(e!.a) : 0}'.padLeft(10, '0');
        final generation = '${used ? e!.b : 65535}'.padLeft(5, '0');
        table.write('$offset $generation ${used ? 'n' : 'f'} \n');
      }
      out.add(latin1.encode('${table}trailer\n${_write(trailer)}\n'));
    }
    out.add(latin1.encode('startxref\n$position\n%%EOF\n'));
  }
}
