import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:upgrader/upgrader.dart';

/// iOS only: the oldest app version allowed to run without updating.
///
/// `null` = every update is optional ("Later" is shown). Set it to a version
/// string, e.g. `'1.2.0'`, and any build older than that shows a dialog with no
/// "Later" button, as long as a newer version is live on the App Store.
///
/// IMPORTANT: this value is compiled into the app, so changing it cannot force
/// users who already have an older build. To force those users, add this text to
/// the App Store description of the new version instead: `[:mav: 1.2.0]`.
/// `upgrader` reads it from the store. Leave this `null` when using that text,
/// because a value set here takes priority over it.
const String? minAppVersion = null;

/// iOS debug builds only: always show the dialog, to check how it looks.
/// `flutter run --dart-define=UPGRADER_DEBUG=true`
const bool _debugAlwaysShow =
    kDebugMode && bool.fromEnvironment('UPGRADER_DEBUG');

/// Root navigator. Attached to GoRouter, because `MaterialApp.router` has no
/// `navigatorKey` parameter of its own.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Attached to `MaterialApp`, so SnackBars can be shown from any screen.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// Prompts the user when a newer version is in the store.
///
/// Android uses only `in_app_update`; iOS uses only `upgrader`; every other
/// platform (including web) does nothing.
class UpdateService {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  // ---------------------------------------------------------------- Android

  /// How long to wait before asking again after the user declines an optional
  /// update. Kept in memory, so a fresh app launch always asks again.
  static const Duration _declineSnooze = Duration(days: 1);

  /// Closing Play's own update screen also fires `resumed`. This short pause
  /// stops that event from instantly reopening the same screen in a loop.
  static const Duration _afterFlowPause = Duration(seconds: 5);

  bool _isBusy = false;
  DateTime? _snoozedUntil;

  /// Checks Google Play and starts the right update flow. Safe to call often:
  /// overlapping calls are ignored and errors are only logged.
  Future<void> checkForAndroidUpdate() async {
    if (!_isAndroid || _isBusy) return;
    _isBusy = true;
    try {
      final info = await InAppUpdate.checkForUpdate();

      // Downloaded earlier but not installed yet: offer the restart again.
      if (info.installStatus == InstallStatus.downloaded) {
        _showRestartSnackBar();
        return;
      }

      if (info.updateAvailability != UpdateAvailability.updateAvailable) return;

      final snoozedUntil = _snoozedUntil;
      if (snoozedUntil != null && DateTime.now().isBefore(snoozedUntil)) return;

      if (info.updatePriority >= 4 && info.immediateUpdateAllowed) {
        try {
          await InAppUpdate.performImmediateUpdate();
        } finally {
          _snoozedUntil = DateTime.now().add(_afterFlowPause);
        }
      } else if (info.flexibleUpdateAllowed) {
        await _runFlexibleUpdate();
      }
    } catch (e) {
      // Expected in debug builds and sideloaded installs.
      debugPrint('UpdateService: Android update check skipped: $e');
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _runFlexibleUpdate() async {
    // The plugin never completes startFlexibleUpdate() if the download is
    // cancelled (e.g. from the notification), so watch the status as well.
    // Otherwise the busy flag would stay on until the app is restarted.
    final stopped = Completer<AppUpdateResult>();
    final subscription = InAppUpdate.installUpdateListener.listen(
      (status) {
        if (!stopped.isCompleted &&
            (status == InstallStatus.canceled ||
                status == InstallStatus.failed)) {
          stopped.complete(AppUpdateResult.inAppUpdateFailed);
        }
      },
      onError: (Object e) => debugPrint('UpdateService: install status: $e'),
    );

    try {
      // Completes with success only once the download has finished.
      final result = await Future.any([
        InAppUpdate.startFlexibleUpdate(),
        stopped.future,
      ]);
      if (result == AppUpdateResult.success) {
        _showRestartSnackBar();
      } else {
        _snoozedUntil = DateTime.now().add(_declineSnooze);
      }
    } catch (_) {
      _snoozedUntil = DateTime.now().add(_afterFlowPause);
      rethrow;
    } finally {
      unawaited(subscription.cancel());
    }
  }

  void _showRestartSnackBar() {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: const Text('Update downloaded'),
        // Not kept open forever: the app's own SnackBars would queue behind it.
        // It is offered again the next time the app is opened or resumed.
        duration: const Duration(seconds: 10),
        persist: false,
        action: SnackBarAction(label: 'Restart', onPressed: _installUpdate),
      ),
    );
  }

  Future<void> _installUpdate() async {
    try {
      await InAppUpdate.completeFlexibleUpdate(); // Play restarts the app.
    } catch (e) {
      debugPrint('UpdateService: could not install update: $e');
    }
  }

  // -------------------------------------------------------------------- iOS

  StoreUpgrader? _upgrader;

  /// Wraps the whole app in [UpgradeAlert] on iOS, so the dialog can appear
  /// over any screen. Returns [child] unchanged on other platforms.
  ///
  /// `upgrader` does its own checks on launch and on every resume.
  Widget wrapWithUpgradeAlert(Widget child, GoRouter router) {
    if (!_isIOS) return child;
    return UpgradeAlert(
      upgrader: _upgrader ??= StoreUpgrader(router: router),
      navigatorKey: navigatorKey,
      showIgnore: false,
      showLater: true,
      child: child,
    );
  }
}

/// An [Upgrader] that stays quiet while the splash screen is open.
///
/// The splash replaces itself after 2 seconds, which would also remove a dialog
/// shown on top of it, and `upgrader` would then not ask again for a day.
class StoreUpgrader extends Upgrader {
  StoreUpgrader({
    required this._router,
    super.client,
    super.upgraderOS,
    super.debugDisplayAlways = _debugAlwaysShow,
  }) : super(
          countryCode: 'IN',
          durationUntilAlertAgain: const Duration(days: 1),
          minAppVersion: minAppVersion,
        ) {
    _router.routerDelegate.addListener(_onRouteChanged);
  }

  static const String _splashPath = '/';

  final GoRouter _router;

  bool get _isOnSplash {
    final matches = _router.routerDelegate.currentConfiguration;
    return matches.isEmpty || matches.uri.path == _splashPath;
  }

  /// Once the splash is gone, evaluate the store result that was held back.
  void _onRouteChanged() {
    if (_isOnSplash) return;
    _router.routerDelegate.removeListener(_onRouteChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => updateStream());
  }

  @override
  bool shouldDisplayUpgrade() => !_isOnSplash && super.shouldDisplayUpgrade();

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_onRouteChanged);
    super.dispose();
  }
}
