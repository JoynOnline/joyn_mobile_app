import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../label/barcode_format.dart';
import '../label/label_content.dart';
import '../label/label_layout.dart';
import '../label/label_raster.dart';
import '../label/qr_content.dart';
import 'label_printer.dart';
import 'print_position.dart';
import 'printer_link.dart';

enum PrinterStatus { disconnected, connecting, connected }

/// The chosen printer, its connection and how labels are printed on it.
/// Remembers everything but the connection between launches.
class PrinterController extends ChangeNotifier {
  PrinterController(this.link, this._prefs, {LabelPrinter? printer})
    : _printer = printer ?? LabelPrinter(link) {
    final address = _prefs.getString(_addressKey);
    if (address != null) {
      _device = PrinterDevice(
        name: _prefs.getString(_nameKey) ?? address,
        address: address,
      );
    }
    _position = const PrintPosition().move(
      right: _prefs.getInt(_rightKey) ?? 0,
      down: _prefs.getInt(_downKey) ?? 0,
    );
    _codeType =
        CodeType.values.asNameMap()[_prefs.getString(_codeTypeKey)] ??
        CodeType.barcode;
    _barcodeFormat =
        BarcodeFormat.values.asNameMap()[_prefs.getString(_formatKey)] ??
        BarcodeFormat.code128;
    _qrKind =
        QrKind.values.asNameMap()[_prefs.getString(_qrKindKey)] ?? QrKind.text;
  }

  static const _nameKey = 'label_printing.printer_name';
  static const _addressKey = 'label_printing.printer_address';
  static const _rightKey = 'label_printing.print_right';
  static const _downKey = 'label_printing.print_down';
  static const _codeTypeKey = 'label_printing.code_type';
  static const _formatKey = 'label_printing.barcode_format';
  static const _qrKindKey = 'label_printing.qr_kind';
  static const _stayOffKey = 'label_printing.stay_disconnected';

  final PrinterLink link;
  final SharedPreferences _prefs;
  final LabelPrinter _printer;
  StreamSubscription<LinkEvent>? _subscription;

  PrinterDevice? get device => _device;
  PrinterDevice? _device;

  PrinterStatus get status => _status;
  PrinterStatus _status = PrinterStatus.disconnected;

  /// Null until [refresh] has checked.
  BluetoothState? get bluetooth => _bluetooth;
  BluetoothState? _bluetooth;

  PrintPosition get position => _position;
  late PrintPosition _position;

  CodeType get codeType => _codeType;
  late CodeType _codeType;

  BarcodeFormat get barcodeFormat => _barcodeFormat;
  late BarcodeFormat _barcodeFormat;

  QrKind get qrKind => _qrKind;
  late QrKind _qrKind;

  bool get isPrinting => _isPrinting;
  bool _isPrinting = false;

  /// Checks Bluetooth and keeps watching it. Asks the user nothing.
  Future<void> refresh() async {
    final bluetooth = await link.bluetoothState();
    if (_disposed) return;
    _bluetooth = bluetooth;
    // While connecting, the phone may be asking to turn Bluetooth on.
    if (bluetooth != BluetoothState.on && _status == PrinterStatus.connected) {
      _status = PrinterStatus.disconnected;
    }
    _notify();
    if (bluetooth == BluetoothState.unsupported) return;
    _subscription ??= link.events.listen((event) {
      if (event is ConnectionLost) _setStatus(PrinterStatus.disconnected);
      if (event is BluetoothChanged) refresh();
    }, onError: (_) {});
  }

  /// Reconnects to the remembered printer, quietly: no questions, no errors.
  /// A printer the user disconnected stays disconnected until they connect or
  /// print again.
  Future<void> reconnect() async {
    await refresh();
    final device = _device;
    if (device == null ||
        _bluetooth != BluetoothState.on ||
        _status != PrinterStatus.disconnected ||
        (_prefs.getBool(_stayOffKey) ?? false)) {
      return;
    }
    try {
      await connect(device);
    } on PrinterException {
      // The screen shows "Not connected", and Print tries again.
    }
  }

  Future<void> connect(PrinterDevice device) async {
    if (_status == PrinterStatus.connecting || _isPrinting) {
      throw const PrinterException('The printer is busy. Try again shortly.');
    }
    _setStatus(PrinterStatus.connecting);
    try {
      await link.ensureReady();
      await refresh();
      await link.connect(device.address);
      _device = device;
      _setStatus(PrinterStatus.connected);
      await _prefs.setString(_nameKey, device.name);
      await _prefs.setString(_addressKey, device.address);
      await _prefs.setBool(_stayOffKey, false);
    } catch (_) {
      _setStatus(PrinterStatus.disconnected);
      await refresh();
      rethrow;
    }
  }

  /// Lets go of the printer, so another phone can use it. It is remembered.
  Future<void> disconnect() async {
    if (_isPrinting) {
      throw const PrinterException('Wait until the labels have printed.');
    }
    if (_status != PrinterStatus.connected) return;
    await link.disconnect();
    _setStatus(PrinterStatus.disconnected);
    await _prefs.setBool(_stayOffKey, true);
  }

  Future<void> setCodeType(CodeType type) async {
    _codeType = type;
    _notify();
    await _prefs.setString(_codeTypeKey, type.name);
  }

  Future<void> setBarcodeFormat(BarcodeFormat format) async {
    _barcodeFormat = format;
    _notify();
    await _prefs.setString(_formatKey, format.name);
  }

  Future<void> setQrKind(QrKind kind) async {
    _qrKind = kind;
    _notify();
    await _prefs.setString(_qrKindKey, kind.name);
  }

  Future<void> setPosition(PrintPosition position) async {
    _position = position;
    _notify();
    await _prefs.setInt(_rightKey, position.right);
    await _prefs.setInt(_downKey, position.down);
  }

  /// Prints, connecting first if needed. Returns false if a job was already
  /// running, in which case nothing was sent.
  Future<bool> printLabel(LabelLayout layout, int copies) async {
    final device = _device;
    if (_isPrinting) return false;
    if (device == null) {
      throw const PrinterException('Choose a printer first.');
    }
    if (_status != PrinterStatus.connected) await connect(device);
    if (_isPrinting) return false;
    _isPrinting = true;
    _notify();
    try {
      await _printer.printLabels(
        await rasterize(layout),
        copies: copies,
        position: _position,
      );
      return true;
    } finally {
      _isPrinting = false;
      _notify();
    }
  }

  void _setStatus(PrinterStatus status) {
    _status = status;
    _notify();
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
