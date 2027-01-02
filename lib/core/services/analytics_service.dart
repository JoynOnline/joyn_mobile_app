import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class AnalyticsService {
  static final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;
  static const String _userIdKey = 'firebase_analytics_user_id';
  static const String appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.6+11',
  );
  static String? _currentUserId;

  static void _debugEvent(
    String eventName,
    Map<String, Object> parameters, {
    required bool success,
    Object? error,
    String? userId,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      '[Firebase Analytics] event=$eventName '
      'parameters=$parameters '
      'timestamp=${DateTime.now().toIso8601String()} '
      'status=${success ? 'success' : 'failure'}'
      '${userId == null ? '' : ' user_id=$userId'}'
      '${error == null ? '' : ' error=$error'}',
    );
  }

  static Future<void> _logEvent(
  String eventName,
  Map<String, Object> parameters, {
  String? userId,
}) async {
  Map<String, Object> commonParameters = parameters;
  String? effectiveUserId;

  try {
    commonParameters = await _commonParameters(parameters);

    effectiveUserId =
        _currentUserId ?? userId ?? await _restoreStoredUserId();

    _debugMissingUserIdWarning(eventName, effectiveUserId);

    await _analytics.logEvent(
      name: eventName,
      parameters: commonParameters,
    );

    _debugEvent(
      eventName,
      commonParameters,
      success: true,
      userId: effectiveUserId,
    );
  } catch (e) {
    _debugEvent(
      eventName,
      commonParameters,
      success: false,
      error: e,
      userId: effectiveUserId,
    );
  }
}
  
  static void _debugMissingUserIdWarning(String eventName, String? userId) {
    if (kDebugMode && (userId == null || userId.isEmpty)) {
      debugPrint(
        '[Firebase Analytics] warning=JOYN user ID unavailable; '
        'event will still be sent without a Firebase user ID '
        'event=$eventName timestamp=${DateTime.now().toIso8601String()}',
      );
    }
  }

  static Future<Map<String, Object>> _commonParameters(
    Map<String, Object> parameters,
  ) async {
    final businessId = await ApiService.getActiveBusinessId();
    return {
      'app_version': appVersion,
      if (businessId != null && businessId.isNotEmpty)
        'business_id': businessId,
      ...parameters,
    };
  }

  // Milestones (business_setup_complete, first_*), invoice_created and payment_recorded are
  // recorded by the backend (GA4 Measurement Protocol). Flutter must not send them too.

  /// Whether a share_plus result should count as a completed share.
  ///
  /// share_plus reports [ShareResultStatus.dismissed] only when the user closed
  /// the sheet without choosing an action. Other statuses count as shared:
  /// `success` (an action was chosen; on Android this does not prove the target
  /// app finished) and `unavailable` (the platform gives no cancel signal).
  static bool wasShareCompleted(ShareResult result) =>
      result.status != ShareResultStatus.dismissed;

  /// Call once per user action that actually shared an invoice. Callers must
  /// not call this for printing or for cancelled shares.
  static Future<void> logInvoiceShared({
    required String platform,
    required String method,
  }) => _logEvent('invoice_shared', {'platform': platform, 'method': method});


  static String get platform => _getPlatform();

  /// Firebase app-instance id, sent to the backend at OTP and Google sign-in so
  /// server-side GA4 (Measurement Protocol) events join the app's identity.
  /// Returns null when unavailable; it is never fabricated.
  static Future<String?> appInstanceId() async {
    if (kIsWeb) return null;
    try {
      final id = await _analytics.appInstanceId;
      final trimmed = id?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (e) {
      if (kDebugMode) debugPrint('[Firebase Analytics] app_instance_id unavailable: $e');
      return null;
    }
  }

  /// `{'app_instance_id': ...}` for request bodies, or null when unavailable.
  static Future<Map<String, String>?> appInstanceIdPayload() async {
    final id = await appInstanceId();
    return id == null ? null : {'app_instance_id': id};
  }

  /// Set or clear the authenticated database user ID for Firebase Analytics.
  static Future<bool> setUserId(String? userId) async {
    final normalizedUserId = userId?.trim() ?? '';
    try {
      await _analytics.setUserId(
        id: normalizedUserId.isEmpty ? null : normalizedUserId,
      );
      _currentUserId = normalizedUserId.isEmpty ? null : normalizedUserId;
      final prefs = await SharedPreferences.getInstance();
      if (_currentUserId == null) {
        await prefs.remove(_userIdKey);
      } else {
        await prefs.setString(_userIdKey, _currentUserId!);
      }
      if (kDebugMode) {
        debugPrint(
          '[Firebase Analytics] user_id=${_currentUserId ?? 'cleared'} '
          'timestamp=${DateTime.now().toIso8601String()} status=success',
        );
      }
      return true;
    } catch (e) {
      // Never retain a previous account after a failed identity switch.
      _currentUserId = null;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_userIdKey);
      } catch (_) {}
      if (kDebugMode) {
        debugPrint(
          '[Firebase Analytics] user_id=${normalizedUserId.isEmpty ? 'cleared' : normalizedUserId} '
          'timestamp=${DateTime.now().toIso8601String()} '
          'status=failure error=$e',
        );
      }
      return false;
    }
  }

  static Future<void> restoreUserId() async {
    await _restoreStoredUserId();
  }

  static Future<String?> _restoreStoredUserId() async {
    if (_currentUserId != null && _currentUserId!.isNotEmpty) {
      return _currentUserId;
    }
    final prefs = await SharedPreferences.getInstance();
    final storedUserId = prefs.getString(_userIdKey);
    if (storedUserId != null && storedUserId.isNotEmpty) {
      final restored = await setUserId(storedUserId);
      if (restored) return _currentUserId;
    }
    return null;
  }

  /// Track a successful new user registration.
  static Future<void> logSignUp({
    required String method,
    String? userId,
  }) async {
    final parameters = await _commonParameters({
      'platform': _getPlatform(),
      'method': method,
    });
    final effectiveUserId =
        _currentUserId ?? userId ?? await _restoreStoredUserId();
    _debugMissingUserIdWarning('sign_up', effectiveUserId);
    try {
      await _analytics.logSignUp(signUpMethod: method, parameters: parameters);
      _debugEvent(
        'sign_up',
        parameters,
        success: true,
        userId: effectiveUserId,
      );
    } catch (e) {
      _debugEvent(
        'sign_up',
        parameters,
        success: false,
        error: e,
        userId: effectiveUserId,
      );
    }
  }

  /// Track a successful existing user login.
  static Future<void> logLogin({required String method, String? userId}) async {
    final parameters = await _commonParameters({
      'platform': _getPlatform(),
      'method': method,
    });
    final effectiveUserId =
        _currentUserId ?? userId ?? await _restoreStoredUserId();
    _debugMissingUserIdWarning('login', effectiveUserId);
    try {
      await _analytics.logLogin(loginMethod: method, parameters: parameters);
      _debugEvent('login', parameters, success: true, userId: effectiveUserId);
    } catch (e) {
      _debugEvent(
        'login',
        parameters,
        success: false,
        error: e,
        userId: effectiveUserId,
      );
    }
  }

  /// Identify the current platform.
  static String _getPlatform() {
    if (kIsWeb) return 'web';

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return 'other';
    }
  }
}
