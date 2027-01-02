import 'package:flutter_test/flutter_test.dart';
import 'package:joyn/core/utils/payment_date.dart';
import 'package:joyn/features/orders/models/sales_models.dart';

PaymentModel _payment({required String date, required bool isPaymentOut}) {
  return PaymentModel(
    id: 'pay-1',
    receiptNo: 501,
    date: date,
    partyId: 'party-1',
    partyName: 'Customer',
    receivedAmount: 250,
    isPaymentOut: isPaymentOut,
    createdAt: DateTime.utc(2026, 12, 30),
  );
}

void main() {
  group('paymentDateToApi', () {
    test('converts the app format DD/MM/YYYY to YYYY-MM-DD', () {
      expect(paymentDateToApi('30/12/2026'), '2026-12-30');
    });

    test('05/12/2026 is 5 December, not 12 May', () {
      expect(paymentDateToApi('05/12/2026'), '2026-12-05');
      expect(paymentDateToApi('01/02/2026'), '2026-02-01');
    });

    test('ignores surrounding spaces', () {
      expect(paymentDateToApi('  30/12/2026 '), '2026-12-30');
    });

    test('accepts a leap day only in a leap year', () {
      expect(paymentDateToApi('29/02/2028'), '2028-02-29');
      expect(paymentDateToApi('29/02/2026'), isNull);
    });

    test('rejects impossible calendar dates instead of rolling over', () {
      expect(paymentDateToApi('31/02/2026'), isNull);
      expect(paymentDateToApi('31/04/2026'), isNull);
    });

    test('rejects out-of-range day or month', () {
      expect(paymentDateToApi('30/13/2026'), isNull);
      expect(paymentDateToApi('00/12/2026'), isNull);
    });

    test('rejects empty, other formats and the NaN string', () {
      expect(paymentDateToApi(''), isNull);
      expect(paymentDateToApi('30-12-2026'), isNull);
      expect(paymentDateToApi('2026-12-30'), isNull);
      expect(paymentDateToApi('30 Dec 2026'), isNull);
      expect(paymentDateToApi('NaN-NaN-NaNTNaN:NaN:NaN'), isNull);
    });
  });

  group('PaymentModel API payload', () {
    test('Payment In sends the date as YYYY-MM-DD', () {
      final json = _payment(date: '30/12/2026', isPaymentOut: false).toApiJson();
      expect(json['date'], '2026-12-30');
      expect(json['isPaymentOut'], isFalse);
    });

    test('Payment Out sends the date as YYYY-MM-DD', () {
      final json = _payment(date: '30/12/2026', isPaymentOut: true).toApiJson();
      expect(json['date'], '2026-12-30');
      expect(json['isPaymentOut'], isTrue);
    });

    test('a day of 12 or less keeps day-first meaning in the payload', () {
      final json = _payment(date: '05/12/2026', isPaymentOut: true).toApiJson();
      expect(json['date'], '2026-12-05');
    });

    test('an unconvertible date is sent unchanged so the backend can reject it', () {
      final json = _payment(date: '31/02/2026', isPaymentOut: false).toApiJson();
      expect(json['date'], '31/02/2026');
    });

    test('hasValidDate reflects whether the date can be sent', () {
      expect(_payment(date: '30/12/2026', isPaymentOut: false).hasValidDate, isTrue);
      expect(_payment(date: '31/02/2026', isPaymentOut: true).hasValidDate, isFalse);
      expect(_payment(date: '', isPaymentOut: false).hasValidDate, isFalse);
    });
  });
}
