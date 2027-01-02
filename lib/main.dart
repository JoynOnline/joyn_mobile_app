import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/services/notification_service.dart';
import 'core/services/analytics_service.dart';
import 'core/services/update_service.dart';
import 'core/services/mobile_attribution_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);


  // Initialize Firebase before using Firebase services
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AnalyticsService.restoreUserId();

  // Initialize FCM & Cloud Notifications
  NotificationService.initialize().catchError((e) {
    debugPrint('NotificationService init: $e');
  });

  // Ad-attribution capture (install referrer + cold/warm deep links).
  // Not awaited so it never delays the first frame.
  MobileAttributionService.instance.initialize().catchError((e) {
    debugPrint('MobileAttributionService init: $e');
  });

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );

  runApp(const ProviderScope(child: JoynApp()));
}

class JoynApp extends StatefulWidget {
  const JoynApp({super.key});

  @override
  State<JoynApp> createState() => _JoynAppState();
}

class _JoynAppState extends State<JoynApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Android: check once after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UpdateService.instance.checkForAndroidUpdate();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android: check again whenever the app returns to the foreground.
    if (state == AppLifecycleState.resumed) {
      UpdateService.instance.checkForAndroidUpdate();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'JOYN',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      scaffoldMessengerKey: scaffoldMessengerKey,
      routerConfig: appRouter,
      // ✅ navigatorObservers NAHI — observers GoRouter me hai
      // iOS: shows the update dialog over every screen (no-op elsewhere).
      builder: (context, child) => UpdateService.instance
          .wrapWithUpgradeAlert(child ?? const SizedBox.shrink(), appRouter),
    );
  }
}
