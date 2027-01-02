import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/document_compressor.dart';
import '../utils/image_optimizer.dart';
import 'api_service.dart';
import 'toast_service.dart';

export '../utils/image_optimizer.dart'
    show ImageRules, UploadException, formatFileSize;

/// Keep in step with `backend/src/utils/file.utils.ts`.
class UploadLimits {
  /// After compression. For images see [ImageRules.maxImageBytes].
  static const int maxDocumentBytes = 10 * 1024 * 1024;

  /// Before compression. Protects the phone's memory.
  static const int maxSourceBytes = 50 * 1024 * 1024;

  static const List<String> documentExtensions = [
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'txt',
  ];
}

/// Records that hold files. The names are part of the API path.
class FileOwner {
  static const sale = 'sale';
  static const purchase = 'purchase';
  static const item = 'item';
  static const party = 'party';
  static const member = 'member';

  /// Logo and signature, which keep their own endpoints.
  static const business = 'business';
}

/// A sale's or purchase's photo or document.
class Attachment {
  final String kind;
  final String fileName;
  final int fileSize;

  /// Before compression. 0 if not known.
  final int originalSize;

  /// See [CompressedDocument.encoding].
  final String encoding;
  final String version;

  /// Set while it is on this phone only, waiting to upload.
  final String? pendingPath;

  const Attachment({
    required this.kind,
    required this.fileName,
    required this.fileSize,
    this.originalSize = 0,
    this.encoding = '',
    this.version = '',
    this.pendingPath,
  });

  bool get isPending => pendingPath != null;
}

/// A file prepared for upload and saved in the app's own folder.
class StoredFile {
  final String path;
  final String fileName;
  final int fileSize;

  /// Before compression.
  final int originalSize;

  /// See [CompressedDocument.encoding].
  final String encoding;

  const StoredFile(
    this.path,
    this.fileName,
    this.fileSize, {
    this.originalSize = 0,
    this.encoding = '',
  });
}

/// Why a file is not on the server: refused, or only waiting.
class UploadProblem {
  final String message;
  final bool refused;
  const UploadProblem(this.message, {required this.refused});
}

/// A file or removal the server does not have yet.
class _Pending {
  final String owner;
  final String id;
  final String kind;

  /// Name inside the app's upload folder. Null means "remove it on the server".
  /// Not a full path: iOS moves the folder when the app is updated.
  final String? file;
  final String fileName;
  final int originalSize;
  final String encoding;
  final String businessId;
  final int stamp;

  _Pending({
    required this.owner,
    required this.id,
    required this.kind,
    required this.file,
    required this.fileName,
    required this.originalSize,
    required this.encoding,
    required this.businessId,
    required this.stamp,
  });

  bool isFor(String owner, String id, String kind) =>
      this.owner == owner && this.id == id && this.kind == kind;

  Map<String, dynamic> toJson() => {
    'owner': owner,
    'id': id,
    'kind': kind,
    'file': file,
    'fileName': fileName,
    'originalSize': originalSize,
    'encoding': encoding,
    'businessId': businessId,
    'stamp': stamp,
  };

  factory _Pending.fromJson(Map<String, dynamic> j) => _Pending(
    owner: j['owner'] as String,
    id: j['id'] as String,
    kind: j['kind'] as String,
    file: j['file'] as String?,
    fileName: j['fileName'] as String? ?? '',
    originalSize: j['originalSize'] as int? ?? 0,
    encoding: j['encoding'] as String? ?? '',
    businessId: j['businessId'] as String? ?? '',
    stamp: j['stamp'] as int,
  );
}

enum UploadResult { done, waiting, refused }

/// Compresses, stores and uploads every image and document in the app.
///
/// Uploads go through a queue kept on the phone, so one made offline, or before
/// its sale has reached the server, is sent later.
class FileUploadService {
  FileUploadService._();

  static const _keyPending = 'pending_file_uploads';
  static const _retryDelays = [2, 5, 15, 60, 300];

  static final _changes = StreamController<String>.broadcast();

  /// Emits a [FileOwner] when one of its files was queued, sent or downloaded.
  static Stream<String> get changes => _changes.stream;

  // ---------------------------------------------------------------- prepare

  static Future<Directory> _folder() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/uploads').create(recursive: true);
  }

  static String _nameOf(String path) => path.split(RegExp(r'[\\/]')).last;

  static Future<Uint8List> _readAndOptimize(
    String path,
    ImageRules rules,
  ) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const UploadException('The image is no longer available.');
    }
    _checkSource(await file.length(), 'image');
    return compute(_optimizeFile, (path, rules));
  }

  static void _checkSource(int size, String what) {
    if (size == 0) throw UploadException('This $what is empty.');
    if (size > UploadLimits.maxSourceBytes) {
      throw UploadException(
        'This $what is ${formatFileSize(size)}, too large to compress on the '
        'phone. The limit before compression is '
        '${formatFileSize(UploadLimits.maxSourceBytes)}.',
      );
    }
  }

  /// Throws an [UploadException] if a picked image cannot be used. Call it
  /// before cropping: the crop dialogs cannot say what is wrong.
  static Future<void> checkImage(String path) =>
      _readAndOptimize(path, ImageRules.photo);

  /// What to tell the user when picking or preparing a file failed.
  static String reasonFor(Object error) => switch (error) {
    UploadException(:final message) => message,
    PlatformException(code: 'camera_access_denied') =>
      'Camera permission is off. Allow it in the phone\'s settings.',
    PlatformException(code: 'photo_access_denied') =>
      'Photo permission is off. Allow it in the phone\'s settings.',
    PlatformException(code: 'no_available_camera') =>
      'This phone has no camera available.',
    _ => 'The file could not be opened. Try again or choose another one.',
  };

  /// Compresses an image and saves it for upload as an attachment.
  static Future<StoredFile> prepareImage(String path) async {
    final bytes = await _readAndOptimize(path, ImageRules.attachment);
    final ext = imageMimeOf(bytes) == 'image/png' ? 'png' : 'jpg';
    final original = _nameOf(path);
    final dot = original.lastIndexOf('.');
    final base = dot > 0 ? original.substring(0, dot) : original;
    final stored = File('${(await _folder()).path}/pending_${_stamp()}.$ext');
    await stored.writeAsBytes(bytes, flush: true);
    return StoredFile(
      stored.path,
      '$base.$ext',
      bytes.length,
      originalSize: await File(path).length(),
    );
  }

  /// Checks and compresses a document, and saves it for upload.
  static Future<StoredFile> prepareDocument(String path, String name) async {
    final ext = name.toLowerCase().split('.').last;
    if (!UploadLimits.documentExtensions.contains(ext)) {
      throw const UploadException(
        'Unsupported document. Use PDF, DOC, DOCX, XLS, XLSX or TXT.',
      );
    }
    final size = await File(path).length();
    _checkSource(size, 'document');
    final result = await compute(_compressDocumentFile, (path, ext));
    if (result == null) {
      throw UploadException(
        'This file is damaged, locked with a password, or not really a '
        '${ext.toUpperCase()} file.',
      );
    }
    if (result.bytes.length > UploadLimits.maxDocumentBytes) {
      throw UploadException(
        'This document is ${formatFileSize(result.bytes.length)} after '
        'compression. The limit is '
        '${formatFileSize(UploadLimits.maxDocumentBytes)}.',
      );
    }
    final stored = File('${(await _folder()).path}/pending_${_stamp()}.$ext');
    await stored.writeAsBytes(result.bytes, flush: true);
    return StoredFile(
      stored.path,
      name,
      result.bytes.length,
      originalSize: size,
      encoding: result.encoding,
    );
  }

  /// Deletes a prepared file that was never queued.
  static Future<void> discardPrepared(StoredFile file) async {
    try {
      await File(file.path).delete();
    } catch (_) {}
  }

  static bool _isStoredPhoto(String path) =>
      RegExp(r'^photo_[0-9a-f]{32}\.img$').hasMatch(_nameOf(path));

  /// Compresses a photo and keeps it in the app's folder, named by its version.
  /// A photo that is already there is not compressed again.
  static Future<String> storePhoto(
    String path, [
    ImageRules rules = ImageRules.photo,
  ]) async {
    if (_isStoredPhoto(path)) return path;
    return _writePhoto(await _readAndOptimize(path, rules));
  }

  static Future<String> _writePhoto(Uint8List bytes) async {
    final mime = imageMimeOf(bytes) ?? 'image/jpeg';
    final version = photoVersion(mime, bytes);
    final file = File('${(await _folder()).path}/photo_$version.img');
    if (!await file.exists()) {
      final part = File('${file.path}.${_stamp()}');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
    }
    return file.path;
  }

  /// Keeps an image received as a data URI, and returns its path. Null if the
  /// text is not an image.
  static Future<String?> storeDataUri(String? uri) async {
    if (uri == null || !uri.startsWith('data:image')) return null;
    try {
      final known = File(
        '${(await _folder()).path}/photo_${dataUriVersion(uri)}.img',
      );
      if (await known.exists()) return known.path;
      final bytes = await compute(_decodeDataUri, uri);
      if (bytes.isEmpty) return null;
      await known.writeAsBytes(bytes, flush: true);
      return known.path;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> dataUriOf(String path) async {
    try {
      return await compute(_encodeDataUri, path);
    } catch (_) {
      return null;
    }
  }

  static int _lastStamp = 0;
  static int _stamp() => _lastStamp = math.max(
    _lastStamp + 1,
    DateTime.now().microsecondsSinceEpoch,
  );

  // ------------------------------------------------------------------ queue

  static Future<List<_Pending>> _pending() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      return (jsonDecode(prefs.getString(_keyPending) ?? '[]') as List)
          .map((e) => _Pending.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _lock = Future.value();

  /// Changes the queue one caller at a time, so no entry is lost.
  static Future<void> _edit(void Function(List<_Pending>) change) {
    final run = _lock.then((_) async {
      final list = await _pending();
      change(list);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyPending, jsonEncode(list));
    });
    _lock = run.catchError((_) {});
    return run;
  }

  /// Queues [path] as the record's file, or its removal when [path] is null,
  /// and starts sending. Await the result only if the screen has to show it.
  static Future<UploadResult> upload({
    required String owner,
    required String id,
    required String kind,
    required String? path,
    String fileName = '',
    int originalSize = 0,
    String encoding = '',
    String? businessId,
  }) async {
    final entry = _Pending(
      owner: owner,
      id: id,
      kind: kind,
      file: path == null ? null : _nameOf(path),
      fileName: fileName,
      originalSize: originalSize,
      encoding: encoding,
      businessId: businessId ?? await ApiService.getActiveBusinessId() ?? '',
      stamp: _stamp(),
    );
    final replaced = <_Pending>[];
    await _edit((list) {
      replaced.addAll(list.where((e) => e.isFor(owner, id, kind)));
      list.removeWhere((e) => e.isFor(owner, id, kind));
      list.add(entry);
    });
    for (final old in replaced) {
      await _deleteTemporary(old);
    }
    await _setRefusal(owner, id, kind, null);
    _changes.add(owner);
    _retries = 0;

    // A run already in progress may have ended without seeing this entry.
    await flush();
    if (!_tried.contains(entry.stamp)) await flush();
    if (_refused.remove(entry.stamp)) return UploadResult.refused;
    return (await _pending()).any((e) => e.stamp == entry.stamp)
        ? UploadResult.waiting
        : UploadResult.done;
  }

  /// Forgets waiting uploads of a record that was deleted.
  static Future<void> discard(String owner, String id) async {
    final dropped = <_Pending>[];
    await _edit((list) {
      dropped.addAll(list.where((e) => e.owner == owner && e.id == id));
      list.removeWhere((e) => e.owner == owner && e.id == id);
    });
    for (final e in dropped) {
      await _deleteTemporary(e);
    }
    for (final kind in const ['photo', 'document']) {
      await _setRefusal(owner, id, kind, null);
    }
  }

  // --------------------------------------------------------------- problems

  static const _keyRefusals = 'refused_file_uploads';

  /// Why a waiting entry was not sent the last time, by its stamp.
  static final Map<int, String> _delays = {};

  static Map<String, dynamic> _refusals(SharedPreferences prefs) =>
      jsonDecode(prefs.getString(_keyRefusals) ?? '{}') as Map<String, dynamic>;

  /// Kept until the file is replaced, since the form is closed by the time the
  /// server answers.
  static Future<void> _setRefusal(
    String owner,
    String id,
    String kind,
    String? message,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final all = _refusals(prefs);
    final key = '$owner/$id/$kind';
    if (message == null && !all.containsKey(key)) return;
    message == null ? all.remove(key) : all[key] = message;
    await prefs.setString(_keyRefusals, jsonEncode(all));
  }

  /// Why this file is not on the server, or null if nothing is wrong.
  static Future<UploadProblem?> problem(
    String owner,
    String id,
    String kind,
  ) async {
    final waiting = (await _pending())
        .where((e) => e.isFor(owner, id, kind) && e.file != null)
        .firstOrNull;
    if (waiting != null) {
      return UploadProblem(
        'Waiting to upload. ${_delays[waiting.stamp] ?? ''}'.trim(),
        refused: false,
      );
    }
    final refusal = _refusals(await SharedPreferences.getInstance());
    final message = refusal['$owner/$id/$kind'] as String?;
    return message == null ? null : UploadProblem(message, refused: true);
  }

  static Future<bool> isWaiting(String owner, String id, String kind) async =>
      (await _pending()).any((e) => e.isFor(owner, id, kind));

  static Future<void>? _running;
  static Timer? _retryTimer;
  static int _retries = 0;
  static final Set<int> _refused = {};

  /// Entries the latest run has attempted.
  static final Set<int> _tried = {};

  /// Sends everything that is waiting.
  static Future<void> flush() =>
      _running ??= _flush().whenComplete(() => _running = null);

  static Future<void> _flush() async {
    _retryTimer?.cancel();
    _tried.clear();
    if (await ApiService.getToken() == null) return;

    while (true) {
      final next = (await _pending())
          .where((e) => !_tried.contains(e.stamp))
          .firstOrNull;
      if (next == null) break;
      _tried.add(next.stamp);
      try {
        await _send(next);
      } catch (e) {
        debugPrint('FileUploadService: ${next.owner}/${next.kind}: $e');
      }
    }

    if ((await _pending()).isNotEmpty && _retries < _retryDelays.length) {
      _retryTimer = Timer(
        Duration(seconds: _retryDelays[_retries++]),
        () => flush(),
      );
    }
  }

  static Future<void> _send(_Pending e) async {
    Map<String, dynamic> res;
    if (e.file == null) {
      res = await ApiService.deleteFile(e.owner, e.id, e.kind, e.businessId);
    } else {
      final path = '${(await _folder()).path}/${e.file}';
      if (!await File(path).exists()) {
        await _edit((list) => list.removeWhere((x) => x.stamp == e.stamp));
        return;
      }
      final body = await compute(_uploadBody, (
        path,
        e.owner == FileOwner.business ? e.kind : 'data',
        {
          'fileName': e.fileName,
          'originalSize': e.originalSize,
          'encoding': e.encoding,
        },
      ));
      res = await ApiService.uploadFile(
        e.owner,
        e.id,
        e.kind,
        body,
        e.businessId,
      );
    }

    final status = res['statusCode'] as int? ?? 0;
    final ok = res['success'] == true;
    // 404 also means "the sale itself is not on the server yet".
    final permanent =
        status >= 400 &&
        status < 500 &&
        !const {401, 404, 408, 429}.contains(status);
    final expired =
        DateTime.now().microsecondsSinceEpoch - e.stamp >
        const Duration(days: 30).inMicroseconds;
    if (!ok && !permanent && !expired) {
      _delays[e.stamp] = switch (status) {
        0 => 'The server could not be reached.',
        401 => 'Log in again to continue.',
        404 => 'The entry itself is not on the server yet.',
        _ => 'The server had a problem ($status).',
      };
      _changes.add(e.owner);
      return;
    }

    _delays.remove(e.stamp);
    if (!ok) {
      final reason =
          res['message']?.toString() ??
          (status == 413
              ? 'The file is too large for the server.'
              : 'The server refused the file ($status).');
      _refused.add(e.stamp);
      // Not if the user has already picked another file.
      if ((await _pending()).any((x) => x.stamp == e.stamp)) {
        await _setRefusal(e.owner, e.id, e.kind, 'Not uploaded: $reason');
      }
      ToastService.show('A file was not uploaded: $reason');
    }
    await _edit((list) => list.removeWhere((x) => x.stamp == e.stamp));
    await _deleteTemporary(e);
    _changes.add(e.owner);
  }

  /// Attachments are only kept until sent. Photos stay: screens show that file.
  static Future<void> _deleteTemporary(_Pending e) async {
    if (e.file == null || _isStoredPhoto(e.file!)) return;
    try {
      await File('${(await _folder()).path}/${e.file}').delete();
    } catch (_) {}
  }

  // ------------------------------------------------------------ attachments

  /// The order's files: the server's list with this phone's waiting changes on
  /// top. Null if the server could not be reached and nothing is waiting.
  static Future<Map<String, Attachment>?> attachments(
    String owner,
    String id,
  ) async {
    final res = await ApiService.fetchFiles(owner, id);
    final reached = res['success'] == true || res['statusCode'] == 404;
    final result = <String, Attachment>{};
    for (final f in (res['files'] as List?) ?? const []) {
      final kind = f['kind'].toString();
      result[kind] = Attachment(
        kind: kind,
        fileName: f['fileName']?.toString() ?? kind,
        fileSize: (f['fileSize'] as num?)?.toInt() ?? 0,
        originalSize: (f['originalSize'] as num?)?.toInt() ?? 0,
        encoding: f['encoding']?.toString() ?? '',
        version: f['version']?.toString() ?? '',
      );
    }

    final waiting = (await _pending())
        .where((e) => e.owner == owner && e.id == id)
        .toList();
    if (!reached && waiting.isEmpty) return null;
    final folder = (await _folder()).path;
    for (final e in waiting) {
      if (e.file == null) {
        result.remove(e.kind);
        continue;
      }
      final file = File('$folder/${e.file}');
      if (!await file.exists()) continue;
      result[e.kind] = Attachment(
        kind: e.kind,
        fileName: e.fileName,
        fileSize: await file.length(),
        originalSize: e.originalSize,
        encoding: e.encoding,
        pendingPath: file.path,
      );
    }
    return result;
  }

  /// A local copy of an attachment, downloaded once per version.
  static Future<String> openAttachment(
    String owner,
    String id,
    Attachment a,
  ) async {
    final pending = a.pendingPath;
    if (pending != null && a.encoding.isEmpty) return pending;
    final tmp = await getTemporaryDirectory();
    final version = pending == null ? a.version : _nameOf(pending);
    final dir = Directory('${tmp.path}/attachments/${id}_${a.kind}_$version');
    final file = File('${dir.path}/${_nameOf(a.fileName)}');
    if (await file.exists()) return file.path;
    if (pending != null) {
      await dir.create(recursive: true);
      await file.writeAsBytes(
        gzip.decode(await File(pending).readAsBytes()),
        flush: true,
      );
      return file.path;
    }

    final res = await ApiService.downloadFile(owner, id, a.kind);
    final data = res['file'] is Map ? res['file']['data'] as String? : null;
    if (data == null) {
      throw UploadException(
        res['statusCode'] == null
            ? 'Could not download the file. Check your connection.'
            : res['message']?.toString() ?? 'Could not download the file.',
      );
    }
    var bytes = await compute(_decodeDataUri, data);
    if (res['file']['encoding'] == 'gzip') {
      bytes = Uint8List.fromList(gzip.decode(bytes));
    }
    await dir.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
    return file.path;
  }

  // ----------------------------------------------------------------- photos

  /// Starts matching this phone's photos of [owner] records to a server list.
  static Future<PhotoSync> photoSync(String owner) async =>
      PhotoSync._(owner, (await _folder()).path, {
        for (final e in await _pending())
          if (e.owner == owner) e.id,
      });
}

/// Decides, for each record of a server list, which local photo to show, and
/// downloads the ones this phone does not have.
class PhotoSync {
  final String _owner;
  final String _folder;
  final Set<String> _waitingIds;
  final Map<String, String> _missing = {};

  PhotoSync._(this._owner, this._folder, this._waitingIds);

  static final Set<String> _downloading = {};

  /// The path to store for record [id]. [current] is what it has now.
  String resolve(String id, String? version, String current) {
    if (version == null || _waitingIds.contains(id)) return current;
    if (version.isEmpty) {
      // Removed on another phone. A photo from an older app version, which
      // never reached the server, is kept.
      return FileUploadService._isStoredPhoto(current) ? '' : current;
    }
    final path = '$_folder/photo_$version.img';
    if (File(path).existsSync()) return path;
    _missing[id] = version;
    return current;
  }

  /// Downloads in the background, three at a time. [save] stores each path.
  void downloadMissing(Future<void> Function(String id, String path) save) {
    final queue = _missing.entries
        .where((e) => _downloading.add('$_owner/${e.key}'))
        .toList();
    if (queue.isEmpty) return;

    var saved = false;
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final entry = queue.removeLast();
        try {
          final res = await ApiService.downloadFile(_owner, entry.key, 'photo');
          final data = res['file'] is Map
              ? res['file']['data'] as String?
              : null;
          final path = await FileUploadService.storeDataUri(data);
          if (path != null) {
            await save(entry.key, path);
            saved = true;
          }
        } catch (e) {
          debugPrint('PhotoSync: $_owner/${entry.key}: $e');
        } finally {
          _downloading.remove('$_owner/${entry.key}');
        }
      }
    }

    Future.wait([worker(), worker(), worker()]).then((_) {
      if (saved) FileUploadService._changes.add(_owner);
    });
  }
}

/// Same formula as `photoListColumns` in the backend.
String dataUriVersion(String uri) => md5
    .convert(
      ascii.encode(
        '${uri.length}:${uri.substring(0, math.min(4096, uri.length))}',
      ),
    )
    .toString();

String photoVersion(String mime, Uint8List bytes) {
  final head = 'data:$mime;base64,';
  final length = head.length + (bytes.length + 2) ~/ 3 * 4;
  // Whole groups of three bytes, enough for 4096 characters.
  final start = base64Encode(
    Uint8List.sublistView(bytes, 0, math.min(3072, bytes.length)),
  );
  final text = '$head$start';
  return md5
      .convert(
        ascii.encode(
          '$length:${text.substring(0, math.min(4096, text.length))}',
        ),
      )
      .toString();
}

// Run in an isolate, so large files do not freeze the screen.

Uint8List _optimizeFile((String, ImageRules) args) {
  final before = File(args.$1).readAsBytesSync();
  final after = optimizeImage(before, args.$2);
  if (kDebugMode) _logSizes(before, after, args.$2);
  return after;
}

/// Null if the file is not what its name says.
CompressedDocument? _compressDocumentFile((String, String) args) {
  final before = File(args.$1).readAsBytesSync();
  if (!documentMatches(before, args.$2)) return null;
  final result = compressDocument(before, args.$2);
  if (kDebugMode) {
    final after = result.bytes.length;
    final saved = (1 - after / before.length) * 100;
    debugPrint(
      '📄 Before compress: ${formatFileSize(before.length)} (${before.length} bytes, ${args.$2})',
    );
    debugPrint(
      '📄 After compress:  ${formatFileSize(after)} ($after bytes), ${saved.toStringAsFixed(1)}% smaller',
    );
    debugPrint(
      '📄 Stored in DB:    ${formatFileSize(after)}${result.encoding.isEmpty ? '' : ' (${result.encoding})'}',
    );
  }
  return result;
}

/// Debug builds only. "Before" is the file the picker or crop dialog produced,
/// which is already smaller than what the camera took.
void _logSizes(Uint8List before, Uint8List after, ImageRules rules) {
  String describe(Uint8List bytes) {
    final info = img.findDecoderForData(bytes)?.startDecode(bytes);
    final size = info == null ? '' : ', ${info.width}x${info.height}';
    return '${formatFileSize(bytes.length)} (${bytes.length} bytes$size, ${imageMimeOf(bytes)})';
  }

  final saved = (1 - after.length / before.length) * 100;
  // Attachments are stored as bytes; other photos as base64 text.
  final stored = rules.maxDimension == ImageRules.attachment.maxDimension
      ? after.length
      : (after.length + 2) ~/ 3 * 4;
  debugPrint('📷 Before compress: ${describe(before)}');
  debugPrint(
    '📷 After compress:  ${describe(after)}, ${saved.toStringAsFixed(1)}% smaller',
  );
  debugPrint('📷 Stored in DB:    ${formatFileSize(stored)}');
}

Uint8List _decodeDataUri(String uri) =>
    base64Decode(uri.substring(uri.indexOf(',') + 1));

String _encodeDataUri(String path) {
  final bytes = File(path).readAsBytesSync();
  // The server detects a document's type itself.
  final mime = imageMimeOf(bytes) ?? 'application/octet-stream';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

String _uploadBody((String, String, Map<String, Object>) args) =>
    jsonEncode({args.$2: _encodeDataUri(args.$1), ...args.$3});
