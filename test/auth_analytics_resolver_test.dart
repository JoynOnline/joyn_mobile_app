import 'package:flutter_test/flutter_test.dart';
import 'package:joyn/core/services/auth_analytics_resolver.dart';

void main() {
  group('resolveAuthAnalytics', () {
    test('new user with backend user ID fires sign_up', () {
      final d = resolveAuthAnalytics({
        'success': true,
        'isNewUser': true,
        'userId': 'backend-user-1',
      });
      expect(d.event, AuthAnalyticsEvent.signUp);
      expect(d.userId, 'backend-user-1');
      expect(d.warning, isNull);
    });

    test('existing user with backend user ID fires login', () {
      final d = resolveAuthAnalytics({
        'success': true,
        'isNewUser': false,
        'user': {'id': 'backend-user-2'},
      });
      expect(d.event, AuthAnalyticsEvent.login);
      expect(d.userId, 'backend-user-2');
      expect(d.warning, isNull);
    });

    test('snake_case is_new_user is accepted, matching attribution', () {
      final d = resolveAuthAnalytics({
        'success': true,
        'is_new_user': true,
        'uid': 'u3',
      });
      expect(d.event, AuthAnalyticsEvent.signUp);
      expect(d.userId, 'u3');
    });

    test('failed authentication never fires an event', () {
      final d = resolveAuthAnalytics({
        'success': false,
        'isNewUser': true,
        'userId': 'u4',
        'message': 'invalid otp',
      });
      expect(d.event, AuthAnalyticsEvent.none);
      expect(d.warning, isNull);
    });

    test('a missing success flag never fires an event', () {
      final d = resolveAuthAnalytics({'isNewUser': false, 'userId': 'u5'});
      expect(d.event, AuthAnalyticsEvent.none);
    });

    test('missing user ID is reported and fires no event', () {
      final d = resolveAuthAnalytics({'success': true, 'isNewUser': true});
      expect(d.event, AuthAnalyticsEvent.none);
      expect(d.userId, isNull);
      expect(d.warning, contains('user_id'));
    });

    test('blank user ID counts as missing', () {
      final d = resolveAuthAnalytics({
        'success': true,
        'isNewUser': false,
        'userId': '   ',
      });
      expect(d.userId, isNull);
      expect(d.warning, contains('user_id'));
    });

    test('non-boolean isNewUser is reported and fires no event', () {
      final d = resolveAuthAnalytics({
        'success': true,
        'isNewUser': 'true',
        'userId': 'u6',
      });
      expect(d.event, AuthAnalyticsEvent.none);
      expect(d.userId, 'u6');
      expect(d.warning, contains('isNewUser'));
    });

    test('missing isNewUser is reported and fires no event', () {
      final d = resolveAuthAnalytics({'success': true, 'userId': 'u7'});
      expect(d.event, AuthAnalyticsEvent.none);
      expect(d.warning, contains('isNewUser'));
    });

    test('warning never contains values such as phone, token or email', () {
      final d = resolveAuthAnalytics({
        'success': true,
        'accessToken': 'SECRET-TOKEN-123',
        'phoneNumber': '9876543210',
        'user': {'email': 'person@example.com'},
      });
      expect(d.event, AuthAnalyticsEvent.none);
      final warning = d.warning!;
      expect(warning, isNot(contains('SECRET-TOKEN-123')));
      expect(warning, isNot(contains('9876543210')));
      expect(warning, isNot(contains('person@example.com')));
    });
  });

  group('describeAuthResponseShape', () {
    test('lists key names and types only, never values', () {
      final shape = describeAuthResponseShape({
        'success': true,
        'accessToken': 'SECRET',
        'user': {'id': 'u-private', 'email': 'a@b.com'},
        'businesses': <dynamic>[],
      });
      expect(shape, contains('success:bool'));
      expect(shape, contains('accessToken:String'));
      expect(shape, contains('user{id:String,email:String}'));
      expect(shape, contains('businesses:List<dynamic>'));
      expect(shape, isNot(contains('SECRET')));
      expect(shape, isNot(contains('u-private')));
      expect(shape, isNot(contains('a@b.com')));
    });
  });
}
