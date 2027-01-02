import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../label/barcode_format.dart';
import '../label/qr_content.dart';
import 'labeled_field.dart';

/// Chooses a barcode type and takes what goes in it.
class BarcodeInputs extends StatelessWidget {
  const BarcodeInputs({
    super.key,
    required this.format,
    required this.form,
    required this.problem,
    required this.onFormat,
    required this.onChanged,
  });

  final BarcodeFormat format;
  final QrForm form;
  final String? problem;
  final ValueChanged<BarcodeFormat> onFormat;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Picker(
          label: 'Barcode type',
          value: format,
          values: BarcodeFormat.values,
          nameOf: (format) => format.label,
          useOf: (format) => format.use,
          onChanged: onFormat,
        ),
        const SizedBox(height: 16),
        _Input(
          // Shared with the QR code's text, so switching keeps what was typed.
          key: const ValueKey(QrField.text),
          form: form,
          field: QrField.text,
          label: format.input,
          hint: 'Enter ${format.input.toLowerCase()}',
          helper: format.accepts,
          problem: problem,
          keyboard: format.digitsOnly ? TextInputType.number : null,
          capitals: format == BarcodeFormat.code39,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// Chooses what a QR code does and takes what it needs.
class QrInputs extends StatelessWidget {
  const QrInputs({
    super.key,
    required this.kind,
    required this.form,
    required this.problems,
    required this.onKind,
    required this.onChanged,
  });

  final QrKind kind;
  final QrForm form;
  final Map<QrField, String> problems;
  final ValueChanged<QrKind> onKind;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Picker(
          label: 'QR code for',
          value: kind,
          values: QrKind.values,
          nameOf: (kind) => kind.label,
          useOf: (kind) => kind.use,
          onChanged: onKind,
        ),
        if (kind == QrKind.social) ...[
          const SizedBox(height: 16),
          LabeledField(
            label: 'Network',
            child: DropdownButtonFormField<SocialNetwork>(
              initialValue: form.network,
              items: [
                for (final network in SocialNetwork.values)
                  DropdownMenuItem(value: network, child: Text(network.label)),
              ],
              onChanged: (network) {
                form.network = network!;
                onChanged();
              },
            ),
          ),
        ],
        for (final field in form.fieldsOf(kind)) ...[
          const SizedBox(height: 16),
          _Input(
            key: ValueKey(field),
            form: form,
            field: field,
            label: field.optional ? '${field.label} (optional)' : field.label,
            hint: field.example ?? _enter(field.label),
            helper: _help(field),
            problem: problems[field],
            keyboard: _keyboard(field),
            secret: field == QrField.password,
            onChanged: onChanged,
          ),
        ],
        if (kind == QrKind.wifi)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('This network has a password'),
            value: form.wifiHasPassword,
            onChanged: (value) {
              form.wifiHasPassword = value;
              onChanged();
            },
          ),
        if (kind == QrKind.event) ...[
          const SizedBox(height: 16),
          _TimeInput(
            label: 'Starts',
            value: form.start,
            suggested: null,
            onChanged: (time) {
              final end = form.end;
              form.start = time;
              if (end == null || !end.isAfter(time)) {
                form.end = time.add(const Duration(hours: 1));
              }
              onChanged();
            },
          ),
          const SizedBox(height: 16),
          _TimeInput(
            label: 'Ends',
            value: form.end,
            suggested: form.start,
            onChanged: (time) {
              form.end = time;
              onChanged();
            },
          ),
        ],
      ],
    );
  }

  /// "Network name" becomes "Enter network name"; "UPI ID" keeps its capitals.
  static String _enter(String label) => label[1] == label[1].toUpperCase()
      ? 'Enter $label'
      : 'Enter ${label[0].toLowerCase()}${label.substring(1)}';

  static String? _help(QrField field) => switch (field) {
    QrField.phone ||
    QrField.contactPhone => 'Start with the country code, like +91',
    QrField.location => 'In Google Maps, press and hold a place to copy these',
    QrField.upiId => 'Payments go to this ID, so check it carefully',
    QrField.amount => 'Leave empty to let the payer choose',
    QrField.appLink => 'In the store, open the app and use Share to copy it',
    QrField.password => 'Anyone who scans the label can join the network',
    _ => null,
  };

  static TextInputType? _keyboard(QrField field) => switch (field) {
    QrField.website || QrField.appLink || QrField.profile => TextInputType.url,
    QrField.phone || QrField.contactPhone => TextInputType.phone,
    QrField.email ||
    QrField.contactEmail ||
    QrField.upiId => TextInputType.emailAddress,
    QrField.amount => const TextInputType.numberWithOptions(decimal: true),
    QrField.message || QrField.address => TextInputType.multiline,
    _ => null,
  };
}

class _Picker<T> extends StatelessWidget {
  const _Picker({
    required this.label,
    required this.value,
    required this.values,
    required this.nameOf,
    required this.useOf,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> values;
  final String Function(T) nameOf;
  final String Function(T) useOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final quiet = Theme.of(context).colorScheme.onSurfaceVariant;
    return LabeledField(
      label: label,
      child: DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        itemHeight: 56,
        decoration: InputDecoration(helperText: useOf(value)),
        selectedItemBuilder: (context) => [
          for (final v in values)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(nameOf(v)),
            ),
        ],
        items: [
          for (final v in values)
            DropdownMenuItem(
              value: v,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nameOf(v)),
                  Text(
                    useOf(v),
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: quiet),
                  ),
                ],
              ),
            ),
        ],
        onChanged: (v) => onChanged(v as T),
      ),
    );
  }
}

class _Input extends StatefulWidget {
  const _Input({
    super.key,
    required this.form,
    required this.field,
    required this.label,
    required this.problem,
    required this.onChanged,
    this.hint,
    this.helper,
    this.keyboard,
    this.capitals = false,
    this.secret = false,
  });

  final QrForm form;
  final QrField field;
  final String label;
  final String? hint;
  final String? helper;
  final String? problem;
  final TextInputType? keyboard;
  final bool capitals;
  final bool secret;
  final VoidCallback onChanged;

  @override
  State<_Input> createState() => _InputState();
}

class _InputState extends State<_Input> {
  late final _text = TextEditingController(
    text: widget.form.values[widget.field],
  );
  late bool _hidden = widget.secret;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed() {
    widget.form.values[widget.field] = _text.text;
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final isEmpty = _text.text.trim().isEmpty;
    final multiline = widget.keyboard == TextInputType.multiline;
    return LabeledField(
      label: widget.label,
      child: TextField(
        controller: _text,
        onChanged: (_) => _changed(),
        autocorrect: false,
        enableSuggestions: false,
        obscureText: _hidden,
        keyboardType: widget.keyboard,
        minLines: 1,
        maxLines: multiline ? 3 : 1,
        textCapitalization: widget.capitals
            ? TextCapitalization.characters
            : TextCapitalization.none,
        inputFormatters: [
          if (!multiline) FilteringTextInputFormatter.singleLineFormatter,
        ],
        decoration: InputDecoration(
          hintText: widget.hint,
          helperText: widget.helper,
          helperMaxLines: 2,
          // An empty box is not a mistake yet.
          errorText: isEmpty ? null : widget.problem,
          errorMaxLines: 3,
          suffixIcon: _text.text.isEmpty
              ? null
              : widget.secret
              ? IconButton(
                  tooltip: _hidden ? 'Show' : 'Hide',
                  icon: Icon(
                    _hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _text.clear();
                    _changed();
                  },
                ),
        ),
      ),
    );
  }
}

class _TimeInput extends StatelessWidget {
  const _TimeInput({
    required this.label,
    required this.value,
    required this.suggested,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final DateTime? suggested;
  final ValueChanged<DateTime> onChanged;

  Future<void> _choose(BuildContext context) async {
    final now = DateTime.now();
    final from = value ?? suggested ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: from,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10, 12, 31),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(from),
    );
    if (time == null) return;
    onChanged(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return LabeledField(
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _choose(context),
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(
            hintText: 'Choose date and time',
            suffixIcon: const Icon(Icons.calendar_today_outlined),
          ),
          child: value == null ? null : Text(describeTime(value)),
        ),
      ),
    );
  }
}
