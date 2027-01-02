import 'dart:async';

import 'package:flutter/material.dart';

import '../label/label_size.dart';
import '../printer/print_position.dart';
import '../printer/printer_controller.dart';
import '../printer/printer_link.dart';

/// Lets the user choose the printer.
Future<void> showPrinterSheet(
  BuildContext context,
  PrinterController printer,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _PrinterSheet(printer: printer),
);

class _PrinterSheet extends StatefulWidget {
  const _PrinterSheet({required this.printer});

  final PrinterController printer;

  @override
  State<_PrinterSheet> createState() => _PrinterSheetState();
}

class _PrinterSheetState extends State<_PrinterSheet> {
  final _found = <PrinterDevice>{};
  StreamSubscription<LinkEvent>? _events;
  bool _searching = false;
  PrinterException? _error;
  String? _connectingTo;

  PrinterController get _printer => widget.printer;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _events?.cancel();
    if (_searching) _printer.link.stopSearch().ignore();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final link = _printer.link;
      try {
        await link.ensureReady();
      } finally {
        await _printer.refresh(); // The answer changes the printer's status.
      }
      final paired = await link.pairedDevices();
      if (!mounted) return;
      setState(() => _found.addAll(paired));
      _events ??= link.events.listen((event) {
        switch (event) {
          case DeviceFound(:final device):
            setState(() => _found.add(device));
          case SearchFinished():
            setState(() => _searching = false);
          case BluetoothChanged():
            setState(() => _searching = false);
          case DataReceived() || ConnectionLost():
            break;
        }
      });
      await link.startSearch();
    } on PrinterException catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = e;
      });
    }
  }

  Future<void> _connect(PrinterDevice device) async {
    setState(() {
      _connectingTo = device.address;
      _searching = false; // Connecting stops the search.
      _error = null;
    });
    try {
      await _printer.connect(device);
      if (mounted) Navigator.of(context).pop();
    } on PrinterException catch (e) {
      if (!mounted) return;
      setState(() {
        _connectingTo = null;
        _error = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _connectingTo != null;
    bool isConnected(PrinterDevice device) =>
        _printer.status == PrinterStatus.connected && _printer.device == device;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Printer', style: theme.textTheme.titleLarge),
              ),
              TextButton(
                onPressed: _searching || busy ? null : _search,
                child: Text(_searching ? 'Searching…' : 'Search again'),
              ),
            ],
          ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                error.message,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_error?.needsSettings ?? false)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                onPressed: () => _printer.link.openSettings().ignore(),
                child: const Text('Open settings'),
              ),
            ),
          for (final device in _found)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.print_outlined),
              title: Text(device.name),
              subtitle: Text(
                _connectingTo == device.address
                    ? 'Connecting…'
                    : isConnected(device)
                    ? 'Connected'
                    : device.address,
              ),
              enabled: !busy,
              onTap: () => isConnected(device)
                  ? Navigator.of(context).pop()
                  : _connect(device),
            ),
          if (_found.isEmpty && _error == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _searching
                    ? 'Looking for printers. Make sure yours is switched on.'
                    : 'No printers found. Switch yours on, close FlashLabel '
                          'Pro, then search again.',
              ),
            ),
          const Divider(height: 32),
          _PositionSettings(printer: _printer),
        ],
      ),
    );
  }
}

/// Moves the print on the label, half a millimetre at a time.
class _PositionSettings extends StatelessWidget {
  const _PositionSettings({required this.printer});

  final PrinterController printer;

  static String _describe(int dots, String back, String forward) {
    if (dots == 0) return 'Not moved';
    final mm = (dots.abs() / dotsPerMm).toString().replaceFirst('.0', '');
    return '$mm mm ${dots < 0 ? back : forward}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: printer,
      builder: (context, _) {
        final position = printer.position;
        Widget arrow(String tip, IconData icon, {int right = 0, int down = 0}) {
          final next = position.move(right: right, down: down);
          final atLimit =
              next.right == position.right && next.down == position.down;
          return IconButton.outlined(
            tooltip: tip,
            icon: Icon(icon),
            onPressed: atLimit
                ? null
                // Start from the latest position, so quick taps all count.
                : () => printer.setPosition(
                    printer.position.move(right: right, down: down),
                  ),
          );
        }

        const step = PrintPosition.step;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Print position',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              'If the print is off center, compare the blank space on '
              'opposite sides of a printed label and move it by half the '
              'difference.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                arrow('Move left', Icons.arrow_back, right: -step),
                const SizedBox(width: 8),
                arrow('Move right', Icons.arrow_forward, right: step),
                const SizedBox(width: 16),
                Text(_describe(position.right, 'left', 'right')),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                arrow('Move up', Icons.arrow_upward, down: -step),
                const SizedBox(width: 8),
                arrow('Move down', Icons.arrow_downward, down: step),
                const SizedBox(width: 16),
                Text(_describe(position.down, 'up', 'down')),
              ],
            ),
          ],
        );
      },
    );
  }
}
