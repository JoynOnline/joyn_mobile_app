import 'package:flutter/services.dart';

/// Something the user needs to know about the printer, in their words.
class PrinterException implements Exception {
  const PrinterException(this.message, {this.needsSettings = false});

  final String message;

  /// Whether only this app's page in the phone's settings can fix it.
  final bool needsSettings;

  @override
  String toString() => message;
}

class PrinterDevice {
  const PrinterDevice({required this.name, required this.address});

  final String name;
  final String address;

  @override
  bool operator ==(Object other) =>
      other is PrinterDevice && other.address == address;

  @override
  int get hashCode => address.hashCode;
}

/// Whether the phone can talk to a printer at all right now.
enum BluetoothState { on, off, notAllowed, unsupported }

sealed class LinkEvent {
  const LinkEvent();
}

class DeviceFound extends LinkEvent {
  const DeviceFound(this.device);
  final PrinterDevice device;
}

class SearchFinished extends LinkEvent {
  const SearchFinished();
}

class DataReceived extends LinkEvent {
  const DataReceived(this.bytes);
  final Uint8List bytes;
}

class ConnectionLost extends LinkEvent {
  const ConnectionLost();
}

/// The user turned Bluetooth on or off.
class BluetoothChanged extends LinkEvent {
  const BluetoothChanged();
}

/// A Bluetooth connection that carries raw bytes to and from a printer.
/// Every method throws [PrinterException] when it fails.
abstract class PrinterLink {
  Stream<LinkEvent> get events;

  /// Checks without asking the user anything, and never throws.
  Future<BluetoothState> bluetoothState();

  /// Asks for permission and for Bluetooth to be turned on, where needed.
  Future<void> ensureReady();

  /// Opens this app's page in the phone's settings.
  Future<void> openSettings();

  Future<List<PrinterDevice>> pairedDevices();
  Future<void> startSearch();
  Future<void> stopSearch();
  Future<void> connect(String address);
  Future<void> disconnect();

  /// Completes once every byte has been handed to the connection.
  Future<void> write(Uint8List bytes);
}

/// Talks to `PrinterChannel.kt`.
class AndroidPrinterLink implements PrinterLink {
  static const _methods = MethodChannel('label_printer/methods');
  static const _events = EventChannel('label_printer/events');

  @override
  late final Stream<LinkEvent> events = _events
      .receiveBroadcastStream()
      .map(_decode)
      .where((event) => event != null)
      .cast<LinkEvent>()
      .asBroadcastStream();

  static LinkEvent? _decode(dynamic raw) {
    final map = raw as Map;
    return switch (map['type']) {
      'found' => DeviceFound(_device(map)),
      'searchFinished' => const SearchFinished(),
      'data' => DataReceived(map['bytes'] as Uint8List),
      'lost' => const ConnectionLost(),
      'bluetooth' => const BluetoothChanged(),
      _ => null,
    };
  }

  static PrinterDevice _device(Map map) => PrinterDevice(
    name: map['name'] as String,
    address: map['address'] as String,
  );

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _methods.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw PrinterException(
        e.message ?? 'Bluetooth stopped working.',
        needsSettings: e.code == 'denied',
      );
    } on MissingPluginException {
      throw const PrinterException('Printing works on Android phones only.');
    }
  }

  @override
  Future<BluetoothState> bluetoothState() async {
    try {
      final name = await _call<String>('bluetoothState');
      return BluetoothState.values.asNameMap()[name] ??
          BluetoothState.unsupported;
    } on PrinterException {
      return BluetoothState.unsupported;
    }
  }

  @override
  Future<void> ensureReady() => _call<void>('ensureReady');

  @override
  Future<void> openSettings() => _call<void>('openSettings');

  @override
  Future<List<PrinterDevice>> pairedDevices() async {
    final list = await _call<List<Object?>>('pairedDevices') ?? const [];
    return [for (final item in list) _device(item! as Map)];
  }

  @override
  Future<void> startSearch() => _call<void>('startSearch');

  @override
  Future<void> stopSearch() => _call<void>('stopSearch');

  @override
  Future<void> connect(String address) => _call<void>('connect', address);

  @override
  Future<void> disconnect() => _call<void>('disconnect');

  @override
  Future<void> write(Uint8List bytes) => _call<void>('write', bytes);
}
