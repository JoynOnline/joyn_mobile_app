import 'dart:async';
import 'package:flutter/material.dart';
import '../services/file_upload_service.dart';
import '../theme/joyn_colors.dart';
import '../theme/joyn_typography.dart';

/// A line below a photo or document box: why a file was not added, in red, or
/// a plain note.
class UploadMessage extends StatelessWidget {
  const UploadMessage(this.text, {super.key, this.isError = true});

  final String? text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    if (text == null) return const SizedBox.shrink();
    final color = isError ? JoynColors.error : JoynColors.secondaryText;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: JoynTypography.caption.copyWith(
                fontSize: 11.5,
                color: color,
                fontWeight: isError ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// [error] if there is one, else why the record's saved photo is not on the
/// server yet. [id] is null for a new record.
class PhotoUploadMessage extends StatefulWidget {
  const PhotoUploadMessage({
    super.key,
    required this.owner,
    required this.id,
    required this.error,
  });

  final String owner;
  final String? id;
  final String? error;

  @override
  State<PhotoUploadMessage> createState() => _PhotoUploadMessageState();
}

class _PhotoUploadMessageState extends State<PhotoUploadMessage> {
  UploadProblem? _problem;
  StreamSubscription<String>? _changes;

  @override
  void initState() {
    super.initState();
    if (widget.id == null) return;
    _load();
    _changes = FileUploadService.changes
        .where((owner) => owner == widget.owner)
        .listen((_) => _load());
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final problem = await FileUploadService.problem(
      widget.owner,
      widget.id!,
      'photo',
    );
    if (mounted) setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) => widget.error != null
      ? UploadMessage(widget.error)
      : UploadMessage(_problem?.message, isError: _problem?.refused ?? true);
}
