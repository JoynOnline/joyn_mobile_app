// lib/features/orders/presentation/widgets/order_attachments.dart
//
// The photo and document of a sale or purchase: picking them on the forms and
// showing them on the detail screens.

import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/services/file_upload_service.dart';
import '../../../../core/services/photo_picker.dart';
import '../../../../core/services/toast_service.dart';
import '../../../../core/theme/joyn_colors.dart';
import '../../../../core/theme/joyn_typography.dart';
import '../../../../core/widgets/upload_message.dart';

/// What the user picked on a form, on top of what the order already has.
class OrderAttachmentsController extends ChangeNotifier {
  OrderAttachmentsController(this.owner);

  /// [FileOwner.sale] or [FileOwner.purchase].
  final String owner;

  String? _orderId;
  Map<String, Attachment> _saved = {};
  final Map<String, StoredFile> _picked = {};
  final Set<String> _removed = {};
  final Set<String> _busy = {};
  final Map<String, UploadProblem> _problems = {};
  bool _disposed = false;

  StoredFile? picked(String kind) => _picked[kind];
  Attachment? saved(String kind) =>
      _removed.contains(kind) || _picked.containsKey(kind)
      ? null
      : _saved[kind];
  UploadProblem? problem(String kind) => _problems[kind];
  bool isBusy(String kind) => _busy.contains(kind);
  String? get orderId => _orderId;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Loads what an existing order already has.
  Future<void> load(String orderId) async {
    _orderId = orderId;
    _saved = await FileUploadService.attachments(owner, orderId) ?? {};
    for (final kind in const ['photo', 'document']) {
      final problem = await FileUploadService.problem(owner, orderId, kind);
      if (problem != null) _problems.putIfAbsent(kind, () => problem);
    }
    _notify();
  }

  Future<void> pickPhoto(BuildContext context) async {
    if (isBusy('photo')) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: JoynColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;
    await _pick('photo', () async {
      // Shrinking here too keeps a 50 MP camera photo out of memory.
      final max = ImageRules.attachment.maxDimension.toDouble();
      final image = await PhotoPicker.pickImage(
        context,
        source: source,
        maxWidth: max,
        maxHeight: max,
        imageQuality: 90,
      );
      return image == null
          ? null
          : () => FileUploadService.prepareImage(image.path);
    });
  }

  Future<void> pickDocument() async {
    if (isBusy('document')) return;
    await _pick('document', () async {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: UploadLimits.documentExtensions,
      );
      final file = result?.files.single;
      return file?.path == null
          ? null
          : () => FileUploadService.prepareDocument(file!.path!, file.name);
    });
  }

  Future<void> _pick(
    String kind,
    Future<Future<StoredFile> Function()?> Function() choose,
  ) async {
    try {
      final prepare = await choose();
      if (prepare == null) return;
      _problems.remove(kind);
      _busy.add(kind);
      _notify();
      final file = await prepare();
      if (_disposed) {
        await FileUploadService.discardPrepared(file);
        return;
      }
      final previous = _picked[kind];
      _picked[kind] = file;
      if (previous != null) {
        unawaited(FileUploadService.discardPrepared(previous));
      }
    } catch (e) {
      debugPrint('Attachment pick error: $e');
      _problems[kind] = UploadProblem(
        FileUploadService.reasonFor(e),
        refused: true,
      );
    } finally {
      _busy.remove(kind);
      _notify();
    }
  }

  void remove(String kind) {
    _problems.remove(kind);
    final file = _picked.remove(kind);
    if (file != null) {
      unawaited(FileUploadService.discardPrepared(file));
    } else {
      _removed.add(kind);
    }
    _notify();
  }

  /// Hands the changes to the upload queue once the order itself is saved.
  void saveFor(String orderId) {
    for (final kind in const ['photo', 'document']) {
      final file = _picked[kind];
      final removed = _removed.contains(kind) && _saved.containsKey(kind);
      if (file == null && !removed) continue;
      unawaited(
        FileUploadService.upload(
          owner: owner,
          id: orderId,
          kind: kind,
          path: file?.path,
          fileName: file?.fileName ?? '',
          originalSize: file?.originalSize ?? 0,
          encoding: file?.encoding ?? '',
        ),
      );
    }
    _picked.clear();
    _removed.clear();
    _problems.clear();
    _saved = {};
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final file in _picked.values) {
      unawaited(FileUploadService.discardPrepared(file));
    }
    super.dispose();
  }
}

const _spinner = Center(
  child: SizedBox(
    width: 22,
    height: 22,
    child: CircularProgressIndicator(strokeWidth: 2.4),
  ),
);

BoxDecoration get _tileDecoration => BoxDecoration(
  color: JoynColors.chipBackground,
  border: Border.all(
    color: JoynColors.border.withValues(alpha: 0.8),
    width: 1.2,
  ),
  borderRadius: BorderRadius.circular(14),
);

/// "196 KB", or "196 KB (was 831 KB)" if compression helped.
String _sizeText(int size, int originalSize) => originalSize > size
    ? '${formatFileSize(size)} (was ${formatFileSize(originalSize)})'
    : formatFileSize(size);

/// Below the photo or document box: why the file was not added or uploaded. The
/// photo box has no room for its size, so that is shown here too.
class OrderAttachmentMessage extends StatelessWidget {
  const OrderAttachmentMessage({
    super.key,
    required this.controller,
    required this.kind,
  });

  final OrderAttachmentsController controller;
  final String kind;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final problem = controller.problem(kind);
      if (problem != null) {
        return UploadMessage(problem.message, isError: problem.refused);
      }
      if (kind != 'photo') return const SizedBox.shrink();
      final picked = controller.picked(kind);
      final saved = controller.saved(kind);
      if (picked == null && saved == null) return const SizedBox.shrink();
      return UploadMessage(
        'Photo: ${_sizeText(picked?.fileSize ?? saved!.fileSize, picked?.originalSize ?? saved!.originalSize)}',
        isError: false,
      );
    },
  );
}

/// The square photo box on the sale and purchase forms.
class OrderPhotoTile extends StatelessWidget {
  const OrderPhotoTile({super.key, required this.controller});

  final OrderAttachmentsController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final picked = controller.picked('photo');
      final saved = controller.saved('photo');
      final filled = picked != null || saved != null;
      return GestureDetector(
        onTap: () => controller.pickPhoto(context),
        child: Container(
          width: 100,
          height: 100,
          decoration: _tileDecoration,
          child: controller.isBusy('photo')
              ? _spinner
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    if (picked != null)
                      _photo(picked.path)
                    else if (saved != null)
                      _SavedPhoto(
                        key: ValueKey(saved.pendingPath ?? saved.version),
                        owner: controller.owner,
                        orderId: controller.orderId!,
                        attachment: saved,
                      )
                    else
                      Icon(
                        Icons.image_outlined,
                        size: 36,
                        color: JoynColors.secondaryText.withValues(alpha: 0.6),
                      ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: GestureDetector(
                        onTap: filled ? () => controller.remove('photo') : null,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: filled ? Colors.black54 : JoynColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            filled ? Icons.close : Icons.add,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      );
    },
  );
}

Widget _photo(String path) => ClipRRect(
  borderRadius: BorderRadius.circular(12),
  child: Image.file(
    File(path),
    fit: BoxFit.cover,
    cacheWidth: 400,
    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
  ),
);

class _SavedPhoto extends StatefulWidget {
  const _SavedPhoto({
    super.key,
    required this.owner,
    required this.orderId,
    required this.attachment,
  });

  final String owner;
  final String orderId;
  final Attachment attachment;

  @override
  State<_SavedPhoto> createState() => _SavedPhotoState();
}

class _SavedPhotoState extends State<_SavedPhoto> {
  late final Future<String> _path = FileUploadService.openAttachment(
    widget.owner,
    widget.orderId,
    widget.attachment,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _path,
    builder: (context, snapshot) {
      if (snapshot.hasData) return _photo(snapshot.data!);
      if (snapshot.hasError) return const Icon(Icons.cloud_off_outlined);
      return _spinner;
    },
  );
}

/// The "Add Document" row on the sale and purchase forms.
class OrderDocumentTile extends StatelessWidget {
  const OrderDocumentTile({super.key, required this.controller});

  final OrderAttachmentsController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final picked = controller.picked('document');
      final saved = controller.saved('document');
      final name = picked?.fileName ?? saved?.fileName;
      final size = _sizeText(
        picked?.fileSize ?? saved?.fileSize ?? 0,
        picked?.originalSize ?? saved?.originalSize ?? 0,
      );
      return GestureDetector(
        onTap: controller.pickDocument,
        child: Container(
          height: 60,
          decoration: _tileDecoration,
          child: controller.isBusy('document')
              ? _spinner
              : name == null
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 20,
                      color: JoynColors.secondaryText.withValues(alpha: 0.7),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Add Document',
                      style: JoynTypography.bodyMedium.copyWith(
                        fontSize: 14,
                        color: JoynColors.secondaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    const SizedBox(width: 14),
                    const Icon(
                      Icons.description,
                      color: JoynColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: _NameAndSize(name, size)),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => controller.remove('document'),
                    ),
                  ],
                ),
        ),
      );
    },
  );
}

class _NameAndSize extends StatelessWidget {
  const _NameAndSize(this.name, this.detail);

  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: JoynTypography.bodyMedium.copyWith(
          fontSize: 13,
          color: JoynColors.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      Text(detail, style: JoynTypography.caption.copyWith(fontSize: 11)),
    ],
  );
}

/// The attachments on a sale's or purchase's detail screen. Takes no space when
/// there are none.
class OrderAttachmentsSection extends StatefulWidget {
  const OrderAttachmentsSection({
    super.key,
    required this.owner,
    required this.orderId,
  });

  final String owner;
  final String orderId;

  @override
  State<OrderAttachmentsSection> createState() =>
      _OrderAttachmentsSectionState();
}

class _OrderAttachmentsSectionState extends State<OrderAttachmentsSection> {
  Map<String, Attachment>? _files = {};
  Map<String, UploadProblem> _problems = {};
  String? _opening;
  late final StreamSubscription<String> _changes;

  @override
  void initState() {
    super.initState();
    _load();
    _changes = FileUploadService.changes
        .where((owner) => owner == widget.owner)
        .listen((_) => _load());
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final files = await FileUploadService.attachments(
      widget.owner,
      widget.orderId,
    );
    final problems = <String, UploadProblem>{};
    for (final kind in const ['photo', 'document']) {
      final problem = await FileUploadService.problem(
        widget.owner,
        widget.orderId,
        kind,
      );
      if (problem != null) problems[kind] = problem;
    }
    if (!mounted) return;
    setState(() {
      _files = files;
      _problems = problems;
    });
  }

  Future<void> _open(Attachment a) async {
    if (_opening != null) return;
    setState(() => _opening = a.kind);
    try {
      final path = await FileUploadService.openAttachment(
        widget.owner,
        widget.orderId,
        a,
      );
      if (!mounted) return;
      if (a.kind == 'photo' || a.fileName.toLowerCase().endsWith('.pdf')) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _AttachmentViewer(path: path, attachment: a),
          ),
        );
      } else {
        // Word, Excel and text: let the phone offer an app that opens them.
        await Share.shareXFiles([XFile(path, name: a.fileName)]);
      }
    } catch (e) {
      ToastService.show(
        e is UploadException ? e.message : 'Could not open the file.',
      );
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    if (files != null && files.isEmpty && _problems.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: JoynColors.border.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Attachments',
            style: JoynTypography.titleMedium.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (files == null)
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Could not load attachments. Tap to retry.'),
            )
          else
            for (final a in files.values)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    a.kind == 'photo'
                        ? Icons.image_outlined
                        : Icons.description,
                    color: JoynColors.primary,
                  ),
                  title: _NameAndSize(
                    a.fileName,
                    _sizeText(a.fileSize, a.originalSize),
                  ),
                  trailing: _opening == a.kind
                      ? const SizedBox(width: 22, height: 22, child: _spinner)
                      : const Icon(Icons.chevron_right),
                  onTap: () => _open(a),
                ),
              ),
          for (final MapEntry(key: kind, value: problem) in _problems.entries)
            UploadMessage(
              '${kind == 'photo' ? 'Photo' : 'Document'}: ${problem.message}',
              isError: problem.refused,
            ),
        ],
      ),
    );
  }
}

class _AttachmentViewer extends StatelessWidget {
  const _AttachmentViewer({required this.path, required this.attachment});

  final String path;
  final Attachment attachment;

  @override
  Widget build(BuildContext context) {
    final isPhoto = attachment.kind == 'photo';
    return Scaffold(
      backgroundColor: isPhoto ? Colors.black : JoynColors.background,
      appBar: AppBar(
        title: Text(attachment.fileName, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () =>
                Share.shareXFiles([XFile(path, name: attachment.fileName)]),
          ),
        ],
      ),
      body: isPhoto
          ? InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: Image.file(
                  File(path),
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white,
                    size: 48,
                  ),
                ),
              ),
            )
          : PdfPreview(
              build: (_) => File(path).readAsBytes(),
              useActions: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
            ),
    );
  }
}
