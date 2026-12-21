import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sms_autofill/sms_autofill.dart';

/// Listens for incoming OTP SMS using Google Play Services SMS User Consent API
/// (no SMS permissions required, works without app-hash in DLT SMS) and
/// falls back to SmsRetriever API via sms_autofill when available.
class OtpAutoFillService {
  OtpAutoFillService._() {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static final OtpAutoFillService instance = OtpAutoFillService._();
  static const MethodChannel _channel = MethodChannel('com.joynonline.app/sms_consent');

  final StreamController<String> _otpController = StreamController<String>.broadcast();
  String? _pendingOtp;
  bool _isListening = false;

  Stream<String> get otpStream => _otpController.stream;

  String? consumePendingOtp() {
    final otp = _pendingOtp;
    _pendingOtp = null;
    return otp;
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onSmsReceived') {
      final msg = call.arguments?.toString() ?? '';
      final otp = extractOtp(msg);
      if (otp != null) {
        _pendingOtp = otp;
        _otpController.add(otp);
      }
    }
  }

  static String? extractOtp(String message) {
    if (message.isEmpty) return null;
    final wordMatch = RegExp(r'\b(\d{4})\b').firstMatch(message);
    if (wordMatch != null) return wordMatch.group(1);
    final digits = message.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) return digits.substring(0, 4);
    return null;
  }

  Future<void> startListening({bool forceRestart = false}) async {
    if (_isListening && !forceRestart) return;
    _isListening = true;
    _pendingOtp = null;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        await _channel.invokeMethod('startSmsUserConsent');
      }
    } catch (e) {
      debugPrint('SMS User Consent start error: $e');
    }

    try {
      await SmsAutoFill().listenForCode();
    } catch (e) {
      debugPrint('SmsAutoFill listen error: $e');
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        await _channel.invokeMethod('stopSmsUserConsent');
      }
    } catch (_) {}
    try {
      await SmsAutoFill().unregisterListener();
    } catch (_) {}
  }
}
