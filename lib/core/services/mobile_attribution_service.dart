import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Captures ad-attribution (GCLID / UTM / landing page) on mobile and keeps the
/// FIRST captured values until the next genuinely new-user signup.
///
/// Sources:
/// - Android: Google Play install referrer (read once per install).
/// - Android + iOS: deep / app links, both cold start and warm start
///   (website-to-app handoff).
///
/// Values are never fabricated: a missing key is simply not stored or sent.
class MobileAttributionService {
  MobileAttributionService._();
  static final MobileAttributionService instance = MobileAttributionService._();

  /// Attribution keys in the same names the backend accepts in the `attribution` object.
  static const List<String> attributionKeys = [
    'gclid',
    'gbraid',
    'wbraid',
    'fbclid',
    'utm_source',
    'utm_medium',
    'utm_campaign',
    'utm_term',
    'utm_content',
    'landing_page',
  ];

  /// Matches the backend limit (MAX_LEN in attribution.utils.ts).
  static const int _maxValueLength = 500;

  static const String _keyStored = 'mobile_attribution_v1';
  static const String _keyReferrerChecked = 'mobile_attribution_referrer_checked';

  /// Same 90-day window as the website's attribution.js. After this, a stored
  /// touch counts as absent, so a newer touch may replace it.
  static const Duration attributionTtl = Duration(days: 90);

  /// Stored alongside the attribution keys; never sent to the backend
  /// (getPayload only reads [attributionKeys]).
  static const String _keyCapturedAtMs = 'captured_at_ms';

  /// Clock used for expiry. Overridable in tests.
  @visibleForTesting
  DateTime Function() nowProvider = DateTime.now;

  static const MethodChannel _installReferrerChannel = MethodChannel(
    'com.joynonline.app/install_referrer',
  );

  AppLinks? _appLinks;
  StreamSubscription<Uri>? _linkSubscription;

  /// Serialises all writes so cold-start, referrer and warm-start captures
  /// cannot interleave their "is anything stored yet?" checks.
  Future<void> _writeChain = Future<void>.value();

  /// Platform value sent to the backend, or null when not Android/iOS.
  static String? platformForCurrentDevice() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return null;
    }
  }

  /// Starts capture. Call once at app start; does not block the first frame.
  /// The link listener is attached synchronously so warm-start links are never missed.
  Future<void> initialize({AppLinks? appLinks}) async {
    _appLinks ??= appLinks ?? AppLinks();
    _linkSubscription ??= _appLinks!.uriLinkStream.listen(
      (uri) => captureFromUri(uri),
      onError: (Object e) => debugPrint('Attribution link stream error: $e'),
    );

    await _captureInstallReferrer();

    try {
      final initial = await _appLinks!.getInitialLink();
      if (initial != null) await captureFromUri(initial);
    } catch (e) {
      debugPrint('Attribution initial link error: $e');
    }
  }

  /// Stops listening for links (used by tests and on teardown).
  Future<void> dispose() async {
    await _linkSubscription?.cancel();
    _linkSubscription = null;
    _appLinks = null;
  }

  /// Captures attribution from a deep/app link. Links without any attribution
  /// parameter are ignored, so ordinary in-app navigation never counts as a touch.
  Future<void> captureFromUri(Uri uri) {
    final params = uri.queryParameters;
    final landingPage = _nonBlank(params['landing_page']) ??
        _pageWithoutQuery(uri);
    return _enqueue(() => _storeFirstTouch(params, landingPage: landingPage));
  }

  /// Captures attribution from a raw Play install referrer string
  /// (for example `utm_source=google&utm_medium=cpc&gclid=abc`).
  Future<void> captureFromInstallReferrer(String rawReferrer) {
    Map<String, String> params;
    try {
      params = Uri.splitQueryString(rawReferrer);
    } catch (_) {
      return Future<void>.value();
    }
    return _enqueue(() => _storeFirstTouch(params));
  }

  /// Returns the stored attribution to send with a signup request, or null when
  /// nothing was captured. Only keys with a value are included.
  Future<Map<String, String>?> getPayload() async {
    final prefs = await SharedPreferences.getInstance();
    final decoded = _readStoredRecord(prefs);
    if (decoded == null) return null;
    final out = <String, String>{};
    for (final key in attributionKeys) {
      final value = decoded[key];
      if (value is String && value.trim().isNotEmpty) out[key] = value;
    }
    return out.isEmpty ? null : out;
  }

  /// Returns the stored record only when it is valid and inside the 90-day
  /// window. Invalid or expired records are treated as absent.
  Map<String, dynamic>? _readStoredRecord(SharedPreferences prefs) {
    final raw = prefs.getString(_keyStored);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final capturedAt = decoded[_keyCapturedAtMs];
      if (capturedAt is! int) return null;
      final age = nowProvider().millisecondsSinceEpoch - capturedAt;
      if (age < 0 || age > attributionTtl.inMilliseconds) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  /// Clears stored attribution only when the backend reports a genuinely new user.
  /// Failed signups and existing-user logins leave it in place.
  Future<void> clearIfNewUser(Map<String, dynamic> authResult) async {
    final isNew =
        authResult['isNewUser'] == true || authResult['is_new_user'] == true;
    if (authResult['success'] != true || !isNew) return;
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyStored);
    });
  }

  // ---------------------------------------------------------------------------

  Future<void> _captureInstallReferrer() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_keyReferrerChecked) == true) return;

      final raw = await _installReferrerChannel
          .invokeMethod<String>('getInstallReferrer')
          .timeout(const Duration(seconds: 5));

      // Only mark as checked after a definitive answer; a timeout or error is
      // retried on the next launch.
      await prefs.setBool(_keyReferrerChecked, true);
      if (raw != null && raw.isNotEmpty) {
        await captureFromInstallReferrer(raw);
      }
    } catch (e) {
      debugPrint('Install referrer not available yet: $e');
    }
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _writeChain.then((_) => task()).catchError((Object e) {
      debugPrint('Attribution write failed: $e');
    });
    _writeChain = next;
    return next;
  }

  /// First touch wins while it is inside the 90-day window. An expired or
  /// unreadable record is removed so a new touch can be stored.
  Future<void> _storeFirstTouch(
    Map<String, String> params, {
    String? landingPage,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (_readStoredRecord(prefs) != null) return;
    if (prefs.containsKey(_keyStored)) await prefs.remove(_keyStored);

    final attribution = <String, dynamic>{};
    for (final key in attributionKeys) {
      if (key == 'landing_page') continue;
      final value = _nonBlank(params[key]);
      if (value != null) attribution[key] = _clip(value);
    }

    // Without any campaign/click parameter this is not an attribution touch.
    if (attribution.isEmpty) return;

    final landing = _nonBlank(params['landing_page']) ?? _nonBlank(landingPage);
    if (landing != null) attribution['landing_page'] = _clip(landing);
    attribution[_keyCapturedAtMs] = nowProvider().millisecondsSinceEpoch;

    await prefs.setString(_keyStored, jsonEncode(attribution));
  }

  static String? _nonBlank(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static String _clip(String value) =>
      value.length > _maxValueLength ? value.substring(0, _maxValueLength) : value;

  /// The landing page URL without its query string or fragment, so click IDs
  /// are not duplicated into the page field.
  static String? _pageWithoutQuery(Uri uri) {
    if (!uri.hasScheme) return null;
    final authority = uri.hasAuthority ? uri.authority : '';
    return '${uri.scheme}://$authority${uri.path}';
  }
}
