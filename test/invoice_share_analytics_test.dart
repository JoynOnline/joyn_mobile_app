import 'package:flutter_test/flutter_test.dart';
import 'package:joyn/core/services/analytics_service.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  group('AnalyticsService.wasShareCompleted', () {
    test('a chosen action counts as completed', () {
      expect(
        AnalyticsService.wasShareCompleted(
          const ShareResult('success', ShareResultStatus.success),
        ),
        isTrue,
      );
    });

    test('a platform without a cancel signal counts as completed', () {
      expect(
        AnalyticsService.wasShareCompleted(ShareResult.unavailable),
        isTrue,
      );
    });

    test('a dismissed share sheet does not count', () {
      expect(
        AnalyticsService.wasShareCompleted(
          const ShareResult('', ShareResultStatus.dismissed),
        ),
        isFalse,
      );
    });
  });
}
