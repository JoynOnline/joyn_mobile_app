import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joyn/core/services/mobile_attribution_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for the app_links plugin so cold-start and warm-start delivery can be
/// driven from the test: [initial] is the link the app was opened with, and
/// [links] is the warm-start stream.
class _FakeAppLinks implements AppLinks {
  _FakeAppLinks(this.initial);

  final Uri? initial;
  final StreamController<Uri> links = StreamController<Uri>.broadcast();

  @override
  Future<Uri?> getInitialLink() async => initial;

  @override
  Future<String?> getInitialLinkString() async => initial?.toString();

  @override
  Future<Uri?> getLatestLink() async => null;

  @override
  Future<String?> getLatestLinkString() async => null;

  @override
  Stream<Uri> get uriLinkStream => links.stream;

  @override
  Stream<String> get stringLinkStream => links.stream.map((u) => u.toString());
}

const _installReferrerChannel = MethodChannel('com.joynonline.app/install_referrer');

/// Lets queued writes and stream events finish. The service serialises writes on a
/// chain, so a few event-loop turns are enough for them to land.
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  final service = MobileAttributionService.instance;
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // No Play referrer in these tests: the install referrer answers null.
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _installReferrerChannel,
      (call) async => null,
    );
  });

  tearDown(() async {
    await service.dispose();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _installReferrerChannel,
      null,
    );
  });

  group('cold start', () {
    test('the link the app was opened with is captured on initialize', () async {
      final links = _FakeAppLinks(Uri.parse(
          'https://joynonline.com/signup?utm_source=google&utm_campaign=spring&gclid=cold1'));

      await service.initialize(appLinks: links);
      await _settle();

      expect(await service.getPayload(), {
        'utm_source': 'google',
        'utm_campaign': 'spring',
        'gclid': 'cold1',
        'landing_page': 'https://joynonline.com/signup',
      });
    });

    test('a cold start without attribution leaves nothing stored', () async {
      final links = _FakeAppLinks(Uri.parse('https://joynonline.com/dashboard'));

      await service.initialize(appLinks: links);
      await _settle();

      expect(await service.getPayload(), isNull);
    });
  });

  group('warm start', () {
    test('a link received while the app is running is captured', () async {
      final links = _FakeAppLinks(null);
      await service.initialize(appLinks: links);

      links.links.add(Uri.parse('https://joynonline.com/?utm_medium=cpc&fbclid=warm1'));
      await _settle();

      expect(await service.getPayload(), {
        'utm_medium': 'cpc',
        'fbclid': 'warm1',
        'landing_page': 'https://joynonline.com/',
      });
    });

    test('a warm-start link without attribution is ignored', () async {
      final links = _FakeAppLinks(null);
      await service.initialize(appLinks: links);

      links.links.add(Uri.parse('https://joynonline.com/terms'));
      await _settle();

      expect(await service.getPayload(), isNull);
    });
  });

  group('duplicates and first touch', () {
    test('the same link delivered as initial link and on the stream is stored once', () async {
      final link = Uri.parse('https://joynonline.com/?utm_source=meta&fbclid=dup1');
      final links = _FakeAppLinks(link);

      await service.initialize(appLinks: links);
      links.links.add(link);
      await _settle();

      expect(await service.getPayload(), {
        'utm_source': 'meta',
        'fbclid': 'dup1',
        'landing_page': 'https://joynonline.com/',
      });
    });

    test('a later different link does not overwrite the first touch', () async {
      final links = _FakeAppLinks(null);
      await service.initialize(appLinks: links);

      links.links.add(Uri.parse('https://joynonline.com/?gclid=first'));
      await _settle();
      links.links.add(Uri.parse('https://joynonline.com/?gclid=second&utm_source=later'));
      await _settle();

      final payload = await service.getPayload();
      expect(payload?['gclid'], 'first');
      expect(payload?.containsKey('utm_source'), isFalse);
    });

    test('initialize called twice does not attach a second link listener', () async {
      final links = _FakeAppLinks(Uri.parse('https://joynonline.com/?gclid=once'));
      await service.initialize(appLinks: links);
      await service.initialize(appLinks: links);
      await _settle();

      expect(links.links.hasListener, isTrue);
      expect((await service.getPayload())?['gclid'], 'once');
    });
  });
}
