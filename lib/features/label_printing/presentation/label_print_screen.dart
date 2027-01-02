import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/joyn_colors.dart';
import '../../../core/theme/joyn_typography.dart';
import '../label/barcode_format.dart';
import '../label/label_content.dart';
import '../label/label_layout.dart';
import '../label/label_raster.dart';
import '../label/label_size.dart';
import '../label/qr_content.dart';
import '../printer/printer_controller.dart';
import '../printer/printer_link.dart';
import 'code_inputs.dart';
import 'labeled_field.dart';
import 'printer_card.dart';
import 'printer_sheet.dart';

Future<PrinterController>? _sharedPrinter;

/// Opens label printing. Every screen shares one printer connection.
///
/// To print an item's label, give its [code], the [type] to draw it as, and a
/// [heading] of up to two lines, such as its name and price.
Future<void> openLabelPrinting(
  BuildContext context, {
  String code = '',
  String heading = '',
  CodeType? type,
}) async {
  final printer = await (_sharedPrinter ??= SharedPreferences.getInstance()
      .then((prefs) => PrinterController(AndroidPrinterLink(), prefs)));
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LabelPrintScreen(
        printer: printer,
        code: code,
        heading: heading,
        type: type,
      ),
    ),
  );
}

class LabelPrintScreen extends StatelessWidget {
  const LabelPrintScreen({
    super.key,
    required this.printer,
    this.code = '',
    this.heading = '',
    this.type,
  });

  final PrinterController printer;
  final String code;
  final String heading;
  final CodeType? type;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    OutlineInputBorder border(Color color, [double width = 1.2]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    return Theme(
      data: theme.copyWith(
        textTheme: GoogleFonts.plusJakartaSansTextTheme(theme.textTheme),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: SegmentedButton.styleFrom(
            backgroundColor: JoynColors.cardSurface,
            selectedBackgroundColor: JoynColors.primary,
            selectedForegroundColor: Colors.white,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: JoynColors.cardSurface,
          hintStyle: JoynTypography.bodyLarge.copyWith(
            fontSize: 14,
            color: JoynColors.secondaryText.withValues(alpha: 0.7),
          ),
          border: border(JoynColors.border),
          enabledBorder: border(JoynColors.border),
          focusedBorder: border(JoynColors.primary, 1.6),
          errorBorder: border(JoynColors.error),
          focusedErrorBorder: border(JoynColors.error, 1.6),
        ),
      ),
      child: _LabelPrintView(this),
    );
  }
}

class _LabelPrintView extends StatefulWidget {
  const _LabelPrintView(this.screen);

  final LabelPrintScreen screen;

  @override
  State<_LabelPrintView> createState() => _LabelPrintViewState();
}

class _LabelPrintViewState extends State<_LabelPrintView> {
  static const _maxCopies = 50;

  final _form = QrForm();
  late final _heading = TextEditingController(text: widget.screen.heading);
  late final AppLifecycleListener _lifecycle;

  // What was used last, except that an item's own code opens as plain text.
  late CodeType _type = widget.screen.type ?? _printer.codeType;
  late BarcodeFormat _format = _hasCode
      ? BarcodeFormat.code128
      : _printer.barcodeFormat;
  late QrKind _kind = _hasCode ? QrKind.text : _printer.qrKind;
  LabelSize _size = labelSizes.first;
  int _copies = 1;

  bool get _hasCode => widget.screen.code.isNotEmpty;
  PrinterController get _printer => widget.screen.printer;

  @override
  void initState() {
    super.initState();
    _form.values[QrField.text] = widget.screen.code;
    _printer.reconnect();
    // The user may come back from changing Bluetooth in the phone's settings.
    _lifecycle = AppLifecycleListener(onResume: _printer.refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _heading.dispose();
    super.dispose();
  }

  Future<void> _print(LabelLayout layout) async {
    FocusScope.of(context).unfocus();
    if (_printer.device == null) {
      await showPrinterSheet(context, _printer);
      return;
    }
    final copies = _copies;
    try {
      // The printer does not confirm, so this says "sent", not "printed".
      if (await _printer.printLabel(layout, copies)) {
        _say(
          copies == 1
              ? 'Sent 1 label to the printer'
              : 'Sent $copies labels to the printer',
        );
      }
    } on PrinterException catch (e) {
      _explain(e);
    }
  }

  Future<void> _connect() async {
    final device = _printer.device;
    if (device == null) {
      await showPrinterSheet(context, _printer);
      return;
    }
    try {
      await _printer.connect(device);
    } on PrinterException catch (e) {
      _explain(e);
    }
  }

  Future<void> _disconnect() async {
    try {
      await _printer.disconnect();
    } on PrinterException catch (e) {
      _explain(e);
    }
  }

  void _explain(PrinterException e) => _say(
    e.message,
    action: e.needsSettings
        ? SnackBarAction(
            label: 'Settings',
            onPressed: () => _printer.link.openSettings().ignore(),
          )
        : null,
  );

  void _say(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          action: action,
          duration: Duration(seconds: action == null ? 4 : 8),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final type = _type;
    LabelLayout? layout;
    String? problem;
    var problems = const <QrField, String>{};
    try {
      layout = LabelLayout.build(
        switch (type) {
          CodeType.barcode => _format.read(_form.values[QrField.text] ?? ''),
          CodeType.qrCode => _form.read(_kind),
        },
        _size,
        heading: _heading.text,
      );
    } on LabelException catch (e) {
      problem = e.message;
      if (e is QrInputException) problems = e.problems;
    }
    // Problems with filled-in boxes show under those boxes. The preview says
    // what is still missing, once something has been filled in.
    String? missing;
    if (type == CodeType.qrCode) {
      bool isEmpty(QrField field) => (_form.values[field] ?? '').trim().isEmpty;
      if (!_form.fieldsOf(_kind).every(isEmpty)) {
        missing = problems.isEmpty
            ? problem
            : problems.entries
                  .where((entry) => isEmpty(entry.key))
                  .firstOrNull
                  ?.value;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Print labels', style: JoynTypography.screenTitle),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                PrinterCard(
                  printer: _printer,
                  onConnect: _connect,
                  onDisconnect: _disconnect,
                  onChange: () => showPrinterSheet(context, _printer),
                ),
                const SizedBox(height: 16),
                SegmentedButton<CodeType>(
                  segments: const [
                    ButtonSegment(
                      value: CodeType.barcode,
                      icon: Icon(Icons.view_week_outlined),
                      label: Text('Barcode'),
                    ),
                    ButtonSegment(
                      value: CodeType.qrCode,
                      icon: Icon(Icons.qr_code_2),
                      label: Text('QR code'),
                    ),
                  ],
                  selected: {type},
                  showSelectedIcon: false,
                  onSelectionChanged: (chosen) {
                    setState(() => _type = chosen.single);
                    _printer.setCodeType(_type);
                  },
                ),
                const SizedBox(height: 16),
                switch (type) {
                  CodeType.barcode => BarcodeInputs(
                    format: _format,
                    form: _form,
                    problem: problem,
                    onFormat: (format) {
                      setState(() => _format = format);
                      _printer.setBarcodeFormat(format);
                    },
                    onChanged: () => setState(() {}),
                  ),
                  CodeType.qrCode => QrInputs(
                    kind: _kind,
                    form: _form,
                    problems: problems,
                    onKind: (kind) {
                      setState(() => _kind = kind);
                      _printer.setQrKind(kind);
                    },
                    onChanged: () => setState(() {}),
                  ),
                },
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Text above the code (optional)',
                  child: TextField(
                    controller: _heading,
                    onChanged: (_) => setState(() {}),
                    minLines: 1,
                    maxLines: LabelLayout.maxHeadingLines,
                    decoration: const InputDecoration(
                      hintText: 'Enter name and price',
                      helperText: 'Up to 2 lines, like a name and a price',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Label size',
                  child: DropdownButtonFormField<LabelSize>(
                    initialValue: _size,
                    items: [
                      for (final size in labelSizes)
                        DropdownMenuItem(value: size, child: Text(size.name)),
                    ],
                    onChanged: (size) => setState(() => _size = size!),
                  ),
                ),
                const SizedBox(height: 16),
                _Preview(
                  size: _size,
                  type: type,
                  layout: layout,
                  problem: missing,
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _PrintBar(
        printer: _printer,
        copies: _copies,
        maxCopies: _maxCopies,
        onCopies: (copies) => setState(() => _copies = copies),
        onPrint: layout == null ? null : () => _print(layout!),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.size,
    required this.type,
    required this.layout,
    required this.problem,
  });

  final LabelSize size;
  final CodeType type;
  final LabelLayout? layout;

  /// Why there is nothing to show yet.
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final layout = this.layout;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: JoynColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: AspectRatio(
            aspectRatio: size.widthMm / size.heightMm,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: ColoredBox(
                color: Colors.white,
                child: layout == null
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: Text(
                            problem ??
                                switch (type) {
                                  CodeType.barcode =>
                                    'Your barcode appears here',
                                  CodeType.qrCode =>
                                    'Your QR code appears here',
                                },
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.black54),
                          ),
                        ),
                      )
                    : Semantics(
                        label: '${type.label} for ${layout.content.caption}',
                        child: CustomPaint(painter: _LabelPainter(layout)),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LabelPainter extends CustomPainter {
  const _LabelPainter(this.layout);

  final LabelLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / layout.size.widthDots);
    paintLabel(canvas, layout);
  }

  @override
  bool shouldRepaint(_LabelPainter old) => old.layout != layout;
}

class _PrintBar extends StatelessWidget {
  const _PrintBar({
    required this.printer,
    required this.copies,
    required this.maxCopies,
    required this.onCopies,
    required this.onPrint,
  });

  final PrinterController printer;
  final int copies;
  final int maxCopies;
  final ValueChanged<int> onCopies;
  final VoidCallback? onPrint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Stay above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: BottomAppBar(
        child: Row(
          children: [
            IconButton(
              tooltip: 'Fewer copies',
              onPressed: copies > 1 ? () => onCopies(copies - 1) : null,
              icon: const Icon(Icons.remove),
            ),
            Text(copies == 1 ? '1 copy' : '$copies copies'),
            IconButton(
              tooltip: 'More copies',
              onPressed: copies < maxCopies ? () => onCopies(copies + 1) : null,
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ListenableBuilder(
                listenable: printer,
                builder: (context, _) {
                  final connecting = printer.status == PrinterStatus.connecting;
                  final busy = printer.isPrinting || connecting;
                  return FilledButton(
                    onPressed: busy ? null : onPrint,
                    child: Text(
                      printer.isPrinting
                          ? 'Printing…'
                          : connecting
                          ? 'Connecting…'
                          : 'Print',
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
