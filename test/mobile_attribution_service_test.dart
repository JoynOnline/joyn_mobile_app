import 'package:flutter_test/flutter_test.dart';
import 'package:joyn/core/services/api_service.dart';
import 'package:joyn/core/services/mobile_attribution_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final service = MobileAttributionService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('capture from deep links', () {
    test('stores attribution params and landing page without query', () async {
      await service.captureFromUri(Uri.parse(
          'https://example.com/signup?utm_source=google&utm_medium=cpc&utm_campaign=spring&gclid=abc123'));

      final payload = await service.getPayload();
      expect(payload, {
        'utm_source': 'google',
        'utm_medium': 'cpc',
        'utm_campaign': 'spring',
        'gclid': 'abc123',
        'landing_page': 'https://example.com/signup',
      });
    });

    test('ignores links that carry no attribution parameter', () async {
      await service.captureFromUri(Uri.parse('joyn://dashboard'));
      expect(await service.getPayload(), isNull);
    });

    test('uses explicit landing_page parameter when present', () async {
      await service.captureFromUri(Uri.parse(
          'https://example.com/x?fbclid=f1&landing_page=https%3A%2F%2Fexample.com%2Fpricing'));
      final payload = await service.getPayload();
      expect(payload!['fbclid'], 'f1');
      expect(payload['landing_page'], 'https://example.com/pricing');
    });

    test('captures gbraid and wbraid click IDs', () async {
      await service.captureFromUri(
          Uri.parse('https://example.com/?gbraid=g1&wbraid=w1'));
      final payload = await service.getPayload();
      expect(payload!['gbraid'], 'g1');
      expect(payload['wbraid'], 'w1');
    });
  });

  group('capture from Play install referrer', () {
    test('parses a raw referrer query string', () async {
      await service.captureFromInstallReferrer(
          'utm_source=google&utm_medium=cpc&gclid=xyz%20789');
      final payload = await service.getPayload();
      expect(payload, {
        'utm_source': 'google',
        'utm_medium': 'cpc',
        'gclid': 'xyz 789',
      });
      expect(payload!.containsKey('landing_page'), isFalse);
    });

    test('a referrer without attribution keys stores nothing', () async {
      await service.captureFromInstallReferrer('utm_nothing=1');
      expect(await service.getPayload(), isNull);
    });
  });

  group('first-touch', () {
    test('a later link does not overwrite the first captured attribution',
        () async {
      await service.captureFromUri(
          Uri.parse('https://example.com/a?utm_source=first&gclid=g_first'));
      await service.captureFromUri(
          Uri.parse('https://example.com/b?utm_source=second&gclid=g_second'));
      await service.captureFromInstallReferrer('utm_source=third');

      final payload = await service.getPayload();
      expect(payload!['utm_source'], 'first');
      expect(payload['gclid'], 'g_first');
    });

    test('attribution survives a fresh read (simulates app restart)', () async {
      await service
          .captureFromUri(Uri.parse('https://example.com/?utm_campaign=c1'));
      // A restart re-reads from SharedPreferences; nothing in memory is needed.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('mobile_attribution_v1'), isNotNull);
      expect((await service.getPayload())!['utm_campaign'], 'c1');
    });
  });

  group('values are never fabricated or over-long', () {
    test('blank values are dropped and long values are clipped', () async {
      final long = 'a' * 600;
      await service.captureFromUri(
          Uri.parse('https://example.com/?utm_term=%20%20&utm_content=$long'));
      final payload = await service.getPayload();
      expect(payload!.containsKey('utm_term'), isFalse);
      expect(payload['utm_content']!.length, 500);
    });
  });

  group('clearing', () {
    test('a genuinely new user (isNewUser=true) clears stored attribution',
        () async {
      await service.captureFromUri(Uri.parse('https://example.com/?gclid=g'));
      await service.clearIfNewUser({'success': true, 'isNewUser': true});
      expect(await service.getPayload(), isNull);
    });

    test('snake_case is_new_user=true also clears', () async {
      await service.captureFromUri(Uri.parse('https://example.com/?gclid=g'));
      await service.clearIfNewUser({'success': true, 'is_new_user': true});
      expect(await service.getPayload(), isNull);
    });

    test('an existing-user login does not clear attribution', () async {
      await service.captureFromUri(Uri.parse('https://example.com/?gclid=g'));
      await service.clearIfNewUser({'success': true, 'isNewUser': false});
      expect(await service.getPayload(), isNotNull);
    });

    test('a failed signup does not clear attribution', () async {
      await service.captureFromUri(Uri.parse('https://example.com/?gclid=g'));
      await service.clearIfNewUser({'success': false, 'isNewUser': true});
      await service.clearIfNewUser({'isNewUser': true});
      expect(await service.getPayload(), isNotNull);
    });

    test('after a new-user clear, a fresh capture can be stored again',
        () async {
      await service.captureFromUri(Uri.parse('https://example.com/?gclid=one'));
      await service.clearIfNewUser({'success': true, 'isNewUser': true});
      await service.captureFromUri(Uri.parse('https://example.com/?gclid=two'));
      expect((await service.getPayload())!['gclid'], 'two');
    });
  });

  group('request bodies', () {
    test('verify-otp includes platform and nested attribution', () {
      final body = ApiService.buildVerifyOtpBody(
        '9999999999',
        '123456',
        platform: 'android',
        attribution: {'gclid': 'g1', 'utm_source': 'google'},
      );
      expect(body, {
        'phoneNumber': '9999999999',
        'otp': '123456',
        'platform': 'android',
        'attribution': {'gclid': 'g1', 'utm_source': 'google'},
      });
    });

    test('verify-otp omits platform and attribution when missing', () {
      final body = ApiService.buildVerifyOtpBody('9999999999', '123456');
      expect(body, {'phoneNumber': '9999999999', 'otp': '123456'});
      expect(body.containsKey('attribution'), isFalse);
      expect(body.containsKey('platform'), isFalse);
    });

    test('verify-otp omits an empty attribution object', () {
      final body = ApiService.buildVerifyOtpBody('9999999999', '1',
          platform: 'ios', attribution: {});
      expect(body.containsKey('attribution'), isFalse);
      expect(body['platform'], 'ios');
    });

    test('google body keeps existing keys and adds platform/attribution', () {
      final body = ApiService.buildGoogleAuthBody(
        email: '  User@Example.com ',
        displayName: 'User',
        photoUrl: null,
        idToken: null,
        platform: 'ios',
        attribution: {'fbclid': 'f1'},
      );
      expect(body, {
        'email': 'user@example.com',
        'displayName': 'User',
        'photoUrl': null,
        'platform': 'ios',
        'attribution': {'fbclid': 'f1'},
      });
    });

    test('google body never contains a null idToken', () {
      final body = ApiService.buildGoogleAuthBody(email: 'a@b.c');
      expect(body.containsKey('idToken'), isFalse);
    });

    test('google body sends a real idToken unchanged', () {
      final body = ApiService.buildGoogleAuthBody(
          email: 'a@b.c', idToken: 'eyJhbGciOi.payload.sig');
      expect(body['idToken'], 'eyJhbGciOi.payload.sig');
    });

    test('google body treats a blank idToken as missing', () {
      final body = ApiService.buildGoogleAuthBody(email: 'a@b.c', idToken: '   ');
      expect(body.containsKey('idToken'), isFalse);
    });

    test('analytics identifiers are sent only when present', () {
      final withIds = ApiService.buildVerifyOtpBody('9999999999', '123456',
          analytics: {'app_instance_id': 'abc123'});
      expect(withIds['analytics'], {'app_instance_id': 'abc123'});
      final without = ApiService.buildVerifyOtpBody('9999999999', '123456');
      expect(without.containsKey('analytics'), isFalse);
    });
  });

  group('90-day window', () {
    tearDown(() {
      service.nowProvider = DateTime.now;
    });

    test('a touch is kept for 89 days and used for the payload', () async {
      final start = DateTime(2026, 1, 1);
      service.nowProvider = () => start;
      await service.captureFromUri(
          Uri.parse('https://example.com/x?gclid=first'));

      service.nowProvider = () => start.add(const Duration(days: 89));
      expect((await service.getPayload())!['gclid'], 'first');
    });

    test('an expired touch is not sent and does not block a new touch', () async {
      final start = DateTime(2026, 1, 1);
      service.nowProvider = () => start;
      await service.captureFromUri(
          Uri.parse('https://example.com/x?gclid=old'));

      service.nowProvider = () => start.add(const Duration(days: 91));
      expect(await service.getPayload(), isNull);

      await service.captureFromUri(
          Uri.parse('https://example.com/y?utm_source=newsletter'));
      expect(await service.getPayload(), {
        'utm_source': 'newsletter',
        'landing_page': 'https://example.com/y',
      });
    });

    test('inside the window first touch still wins', () async {
      final start = DateTime(2026, 1, 1);
      service.nowProvider = () => start;
      await service.captureFromUri(
          Uri.parse('https://example.com/x?gclid=first'));

      service.nowProvider = () => start.add(const Duration(days: 10));
      await service.captureFromUri(
          Uri.parse('https://example.com/y?gclid=second'));
      expect((await service.getPayload())!['gclid'], 'first');
    });

    test('captured_at_ms is never sent to the backend', () async {
      await service.captureFromUri(
          Uri.parse('https://example.com/x?gclid=abc'));
      final payload = await service.getPayload();
      expect(payload!.containsKey('captured_at_ms'), isFalse);
    });

    test('a record without a timestamp is treated as absent', () async {
      SharedPreferences.setMockInitialValues({
        'mobile_attribution_v1': '{"gclid":"legacy"}',
      });
      expect(await service.getPayload(), isNull);
    });
  });
}
