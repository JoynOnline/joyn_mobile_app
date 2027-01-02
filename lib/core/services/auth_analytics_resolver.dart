/// Decides which Firebase Analytics auth event (if any) a successful backend
/// auth response should produce, and which Firebase user ID to attach.
///
/// Pure Dart on purpose: no Firebase or platform calls, so it is unit-tested
/// directly. Values from the response are never placed in warnings; only key
/// names and runtime types are described, so no phone number, token or
/// personal data can reach the diagnostic output.
library;

enum AuthAnalyticsEvent { signUp, login, none }

class AuthAnalyticsDecision {
  const AuthAnalyticsDecision({
    required this.event,
    this.userId,
    this.warning,
  });

  /// `sign_up` for a new user, `login` for an existing one, `none` otherwise.
  final AuthAnalyticsEvent event;

  /// Backend user ID to attach to Firebase, or null when the response has none.
  final String? userId;

  /// Non-null only when a field needed for the decision is missing or invalid.
  final String? warning;
}

/// Resolves the analytics decision for one auth response.
///
/// Only a response with `success == true` can produce an event. Otherwise the
/// result is [AuthAnalyticsEvent.none] with no warning, because a failed
/// attempt is expected and not a data problem.
AuthAnalyticsDecision resolveAuthAnalytics(Map<String, dynamic> result) {
  if (result['success'] != true) {
    return const AuthAnalyticsDecision(event: AuthAnalyticsEvent.none);
  }

  final userId = extractAuthUserId(result);
  final isNewUser = _extractIsNewUser(result);

  final missing = <String>[
    if (userId == null) 'user_id',
    if (isNewUser == null) 'isNewUser',
  ];
  if (missing.isNotEmpty) {
    return AuthAnalyticsDecision(
      event: AuthAnalyticsEvent.none,
      userId: userId,
      warning:
          'missing_or_invalid=${missing.join(',')} '
          'response_shape=${describeAuthResponseShape(result)}',
    );
  }

  return AuthAnalyticsDecision(
    event: isNewUser! ? AuthAnalyticsEvent.signUp : AuthAnalyticsEvent.login,
    userId: userId,
  );
}

/// Describes the response structure as key names and runtime types only.
/// Values are never included.
String describeAuthResponseShape(Map<String, dynamic> result) {
  String typeOf(Object? value) => value == null ? 'null' : value.runtimeType.toString();

  final parts = <String>[];
  for (final entry in result.entries) {
    final value = entry.value;
    if (entry.key == 'user' && value is Map) {
      final nested = value.keys
          .map((k) => '$k:${typeOf(value[k])}')
          .join(',');
      parts.add('user{$nested}');
    } else {
      parts.add('${entry.key}:${typeOf(value)}');
    }
  }
  return '{${parts.join(', ')}}';
}

/// First non-empty ID among the keys the backend has used for the user.
/// Order matches the previous implementation so existing responses resolve
/// to the same ID.
String? extractAuthUserId(Map<String, dynamic> result) {
  final rawUser = result['user'];
  final user = rawUser is Map
      ? Map<String, dynamic>.from(rawUser)
      : <String, dynamic>{};

  final candidates = <Object?>[
    result['userId'],
    result['user_id'],
    result['uid'],
    user['id'],
    user['userId'],
    user['user_id'],
    user['uid'],
  ];

  for (final candidate in candidates) {
    final value = candidate?.toString().trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  return null;
}

/// Reads `isNewUser`, or `is_new_user` for the snake_case contract that
/// mobile attribution already accepts. Only a real boolean counts; a string
/// such as "true" is treated as invalid and reported in the warning.
bool? _extractIsNewUser(Map<String, dynamic> result) {
  final camel = result['isNewUser'];
  if (camel is bool) return camel;
  final snake = result['is_new_user'];
  if (snake is bool) return snake;
  return null;
}
