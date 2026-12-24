import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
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

  static Future<void> logBusinessSetupComplete({
    required String platform,
    String? businessType,
  }) => _logEvent('business_setup_complete', {
    'platform': platform,
    if (businessType != null && businessType.isNotEmpty)
      'business_type': businessType,
  });

  static Future<void> logFirstItemAdded({required String platform}) =>
      _logEvent('first_item_added', {'platform': platform});

  static Future<void> logFirstPartyAdded({
    required String platform,
    required String partyType,
  }) => _logEvent('first_party_added', {
    'platform': platform,
    'party_type': partyType,
  });

  static Future<void> logFirstInvoiceCreated({
    required String platform,
    required double value,
  }) => _logEvent('first_invoice_created', {
    'platform': platform,
    'value': value,
    'currency': 'INR',
  });

  static Future<void> logFirstPurchaseCreated({
    required String platform,
    required double value,
  }) => _logEvent('first_purchase_created', {
    'platform': platform,
    'value': value,
    'currency': 'INR',
  });

  static Future<void> logFirstPaymentRecorded({
    required String platform,
    required String direction,
  }) => _logEvent('first_payment_recorded', {
    'platform': platform,
    'direction': direction,
  });

  static Future<void> logInvoiceCreated({
    required String platform,
    required double value,
    required bool hasGst,
  }) async {
    await _logEvent('invoice_created', {
      'platform': platform,
      'value': value,
      'currency': 'INR',
      'gst': hasGst ? 'yes' : 'no',
    });
  }

  static Future<void> logInvoiceShared({
    required String platform,
    required String method,
  }) => _logEvent('invoice_shared', {'platform': platform, 'method': method});

  static Future<void> logPaymentRecorded({
    required String platform,
    required String direction,
    required String mode,
  }) async {
    await _logEvent('payment_recorded', {
      'platform': platform,
      'direction': direction,
      'mode': mode,
    });
  }

  static Future<void> logPurchaseCreated({
    required String platform,
    required double value,
  }) async {
    await _logEvent('purchase_created', {
      'platform': platform,
      'value': value,
      'currency': 'INR',
    });
  }

  static Future<void> logItemAdded({required String platform}) async {
    await _logEvent('item_added', {'platform': platform});
  }

  static Future<void> logPartyAdded({
    required String platform,
    required String partyType,
  }) async {
    await _logEvent('party_added', {
      'platform': platform,
      'party_type': partyType,
    });
  }

  static String get platform => _getPlatform();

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
