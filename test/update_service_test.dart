// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:joyn/core/services/update_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upgrader/upgrader.dart';

void main() {
  const channel = MethodChannel('de.ffuf.in_app_update/methods');
  final calls = <String>[];

  void mockPlay(WidgetTester tester,
      {int availability = 2,
      int priority = 0,
      int installStatus = 0,
      bool decline = false}) {
    calls.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      calls.add(call.method);
      if (call.method == 'checkForUpdate') {
        return {
          'updateAvailability': availability,
          'immediateAllowed': true,
          'flexibleAllowed': true,
          'installStatus': installStatus,
          'packageName': 'com.joynonline.app',
          'updatePriority': priority,
        };
      }
      if (decline) throw PlatformException(code: 'USER_DENIED_UPDATE');
      return null;
    });
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('de.ffuf.in_app_update/stateEvents'),
        MockStreamHandler.inline(onListen: (_, _) {}));
  }

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(body: Text('any screen'))));

  // The service is a singleton, so the declining test (1-day snooze) runs last.
  testWidgets('Android: does nothing when no update is available', (t) async {
    mockPlay(t, availability: 1);
    await UpdateService.instance.checkForAndroidUpdate();
    expect(calls, ['checkForUpdate']);
  });

  testWidgets('Android: a failing check does not throw', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel, (_) async => throw PlatformException(code: 'TASK_FAILURE'));
    await UpdateService.instance.checkForAndroidUpdate();
  });

  testWidgets('Android: overlapping checks run once; Restart installs',
      (t) async {
    mockPlay(t);
    await pumpApp(t);
    await Future.wait([
      UpdateService.instance.checkForAndroidUpdate(),
      UpdateService.instance.checkForAndroidUpdate(),
    ]);
    expect(calls, ['checkForUpdate', 'startFlexibleUpdate']);
    await t.pumpAndSettle();
    expect(find.text('Update downloaded'), findsOneWidget);
    await t.tap(find.text('Restart'));
    await t.pumpAndSettle();
    expect(calls.last, 'completeFlexibleUpdate');
  });

  testWidgets('Android: already downloaded update offers Restart', (t) async {
    mockPlay(t, availability: 3, installStatus: 11);
    await pumpApp(t);
    await UpdateService.instance.checkForAndroidUpdate();
    await t.pumpAndSettle();
    expect(calls, ['checkForUpdate']);
    expect(find.text('Update downloaded'), findsOneWidget);
    await t.pump(const Duration(seconds: 11));
    await t.pumpAndSettle();
    expect(find.text('Update downloaded'), findsNothing);
  });

  testWidgets('Android: declining does not prompt again on resume', (t) async {
    mockPlay(t, decline: true);
    await UpdateService.instance.checkForAndroidUpdate();
    await UpdateService.instance.checkForAndroidUpdate();
    expect(calls, ['checkForUpdate', 'startFlexibleUpdate', 'checkForUpdate']);
  });

  testWidgets('iOS: dialog waits for the splash, then shows on top',
      (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
        appName: 'JOYN',
        packageName: 'com.joynonline.app',
        version: '1.0.4',
        buildNumber: '5',
        buildSignature: '');
    final router = GoRouter(navigatorKey: navigatorKey, routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('splash'))),
      GoRoute(
          path: '/dashboard',
          builder: (_, _) => const Scaffold(body: Text('dashboard'))),
    ]);
    final urls = <Uri>[];
    final upgrader = StoreUpgrader(
      router: router,
      upgraderOS: MockUpgraderOS(ios: true),
      client: MockClient((request) async {
        urls.add(request.url);
        return http.Response(
            jsonEncode({
              'resultCount': 1,
              'results': [
                {
                  'version': '1.0.5',
                  'bundleId': 'com.joynonline.app',
                  'trackViewUrl': 'https://apps.apple.com/in/app/id1',
                }
              ]
            }),
            200);
      }),
    );
    await t.pumpWidget(MaterialApp.router(
      routerConfig: router,
      builder: (_, child) => UpgradeAlert(
          upgrader: upgrader,
          navigatorKey: navigatorKey,
          showIgnore: false,
          child: child),
    ));
    await t.pumpAndSettle();
    expect(urls.single.queryParameters['country'], 'IN');
    expect(find.byType(AlertDialog), findsNothing);

    router.go('/dashboard');
    await t.pumpAndSettle();
    expect(find.text('dashboard'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('IGNORE'), findsNothing);
    await t.tap(find.text('LATER'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    upgrader.dispose();
    debugDefaultTargetPlatformOverride = null;
  });
}
