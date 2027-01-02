import 'package:flutter/material.dart';

import '../../../core/theme/joyn_colors.dart';
import '../printer/printer_controller.dart';
import '../printer/printer_link.dart';

/// Shows whether the printer is connected, and connects or disconnects it.
class PrinterCard extends StatelessWidget {
  const PrinterCard({
    super.key,
    required this.printer,
    required this.onConnect,
    required this.onDisconnect,
    required this.onChange,
  });

  final PrinterController printer;

  /// Also asks for permission and for Bluetooth, where needed.
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: printer,
      builder: (context, _) {
        final theme = Theme.of(context);
        final device = printer.device;
        final connected = printer.status == PrinterStatus.connected;
        final connecting = printer.status == PrinterStatus.connecting;
        final supported = printer.bluetooth != BluetoothState.unsupported;
        final (state, action, color) = switch (printer.status) {
          PrinterStatus.connected => (
            'Connected',
            'Disconnect',
            JoynColors.success,
          ),
          PrinterStatus.connecting => (
            'Connecting…',
            'Connecting…',
            const Color(0xFFB45309),
          ),
          PrinterStatus.disconnected => switch (printer.bluetooth) {
            BluetoothState.unsupported => (
              'Printing works on Android phones with Bluetooth only',
              '',
              JoynColors.secondaryText,
            ),
            BluetoothState.notAllowed => (
              'Bluetooth is not allowed yet',
              'Allow Bluetooth',
              JoynColors.error,
            ),
            BluetoothState.off => (
              'Bluetooth is off',
              'Turn on Bluetooth',
              JoynColors.error,
            ),
            BluetoothState.on || null => (
              'Not connected',
              device == null ? 'Choose printer' : 'Connect',
              JoynColors.error,
            ),
          },
        };

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: JoynColors.cardSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: JoynColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    connected ? Icons.print : Icons.print_disabled_outlined,
                    color: color,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          device?.name ?? 'No printer chosen',
                          style: theme.textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            state,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (supported) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: connected
                          ? OutlinedButton(
                              onPressed: printer.isPrinting
                                  ? null
                                  : onDisconnect,
                              child: Text(action),
                            )
                          : FilledButton(
                              onPressed: connecting ? null : onConnect,
                              child: Text(action),
                            ),
                    ),
                    if (device != null) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: connecting || printer.isPrinting
                            ? null
                            : onChange,
                        child: const Text('Printer settings'),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
