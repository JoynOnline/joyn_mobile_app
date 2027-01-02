import 'package:flutter_test/flutter_test.dart';
import 'package:joyn/features/transactions/models/transaction_filters.dart';
import 'package:joyn/features/transactions/models/transaction_models.dart';

void main() {
  group('TransactionKind', () {
    test('parses API values and dashed variants', () {
      expect(TransactionKindX.parse('sale'), TransactionKind.sale);
      expect(TransactionKindX.parse('payment-in'), TransactionKind.paymentIn);
      expect(TransactionKindX.parse('payment_out'), TransactionKind.paymentOut);
      expect(TransactionKindX.parse('bogus'), isNull);
      expect(TransactionKindX.parse(null), isNull);
    });

    test('incoming kinds are sale and payment in only', () {
      expect(TransactionKind.sale.isIncoming, isTrue);
      expect(TransactionKind.paymentIn.isIncoming, isTrue);
      expect(TransactionKind.purchase.isIncoming, isFalse);
      expect(TransactionKind.paymentOut.isIncoming, isFalse);
    });
  });

  group('TxnPaymentStatus', () {
    test('only paid and completed count as settled', () {
      expect(TxnPaymentStatusX.parse('paid').isSettled, isTrue);
      expect(TxnPaymentStatusX.parse('completed').isSettled, isTrue);
      expect(TxnPaymentStatusX.parse('partial').isSettled, isFalse);
      expect(TxnPaymentStatusX.parse('unpaid').isSettled, isFalse);
      expect(TxnPaymentStatusX.parse(null), TxnPaymentStatus.unknown);
    });
  });

  group('TransactionPage.fromJson', () {
    test('maps rows, amounts and pagination', () {
      final page = TransactionPage.fromJson({
        'success': true,
        'transactions': [
          {
            'id': 'abc',
            'type': 'sale',
            'direction': 'in',
            'reference': '3',
            'date': '2026-12-30',
            'createdAt': '2026-12-30T10:24:00Z',
            'partyId': '',
            'partyName': 'Rahul Traders',
            'partyPhone': '',
            'amount': 12500,
            'paidAmount': '5000',
            'outstandingAmount': 7500,
            'paymentStatus': 'partial',
            'paymentMode': 'UPI',
          }
        ],
        'pagination': {'page': 2, 'limit': 20, 'total': 41, 'totalPages': 3, 'hasMore': true},
      });

      expect(page.items, hasLength(1));
      final row = page.items.single;
      expect(row.kind, TransactionKind.sale);
      expect(row.amount, 12500);
      expect(row.paidAmount, 5000);
      expect(row.paymentStatus, TxnPaymentStatus.partial);
      expect(row.displayReference, 'INV-3');
      expect(row.date, DateTime(2026, 12, 30));
      expect(page.page, 2);
      expect(page.total, 41);
      expect(page.hasMore, isTrue);
    });

    test('purchase and payment references use their own prefixes', () {
      TransactionListItem parse(String type, String ref) => TransactionListItem.fromJson({
            'id': 'x',
            'type': type,
            'reference': ref,
            'date': '2026-01-01',
            'amount': 1,
            'paidAmount': 1,
            'outstandingAmount': 0,
            'paymentStatus': 'unpaid',
          });
      expect(parse('purchase', '451').displayReference, 'PUR-451');
      expect(parse('payment_in', '201').displayReference, 'PIN-201');
      expect(parse('payment_out', '182').displayReference, 'POU-182');
    });
  });

  group('TransactionDetail.fromJson', () {
    test('reads items, party and financials for a sale', () {
      final detail = TransactionDetail.fromJson({
        'success': true,
        'transaction': {
          'id': 'abc',
          'type': 'sale',
          'reference': '1021',
          'date': '2026-12-31',
          'createdAt': '2026-12-31T10:24:00Z',
          'amount': 12500,
          'paidAmount': 12500,
          'outstandingAmount': 0,
          'paymentStatus': 'paid',
          'paymentMode': 'UPI',
          'typeLabel': 'Sale',
          'party': {'id': 'p1', 'name': 'Rahul Traders', 'phone': '+91 98765 43210'},
          'business': {'name': 'RK Traders', 'gstin': '27ABCDE1234F1Z5'},
          'items': [
            {
              'name': 'Cotton Shirt',
              'qty': 2,
              'rate': 500,
              'discount': 0,
              'taxRate': 5,
              'taxAmount': 50,
              'lineTotal': 1050,
            }
          ],
          'financials': {
            'itemsSubtotal': 1000,
            'discountTotal': 0,
            'taxTotal': 50,
            'total': 12500,
            'paid': 12500,
            'outstanding': 0,
          },
        },
      });

      expect(detail.summary.kind, TransactionKind.sale);
      expect(detail.party.name, 'Rahul Traders');
      expect(detail.business?.gstin, '27ABCDE1234F1Z5');
      expect(detail.items.single.qty, 2);
      expect(detail.items.single.taxAmount, 50);
      expect(detail.financials.total, 12500);
      expect(detail.summary.paymentStatus.isSettled, isTrue);
    });
  });

  group('TransactionFilters', () {
    final now = DateTime(2027, 1, 1, 10);

    test('default filters are "all" and send no date or amount', () {
      final f = TransactionFilters.initial(now);
      expect(f.hasAnyFilter, isFalse);
      expect(f.dateRange, isNull);
      expect(f.amountBounds, (null, null));
    });

    test('month preset spans the whole selected month', () {
      final f = TransactionFilters.initial(now).copyWith(
        datePreset: TxnDatePreset.month,
        month: DateTime(2026, 2, 1),
      );
      expect(f.dateRange!.start, DateTime(2026, 2, 1));
      expect(f.dateRange!.end, DateTime(2026, 2, 28));
    });

    test('last 30 and last 90 days end today and include today', () {
      final f30 = TransactionFilters.initial(now).copyWith(datePreset: TxnDatePreset.last30);
      final f90 = TransactionFilters.initial(now).copyWith(datePreset: TxnDatePreset.last90);
      expect(f30.dateRange!.end, DateTime(2027, 1, 1));
      expect(f30.dateRange!.start, DateTime(2026, 12, 3)); // 30 days inclusive
      expect(f90.dateRange!.start, DateTime(2026, 10, 4)); // 90 days inclusive
    });

    test('amount presets map to bounds', () {
      final base = TransactionFilters.initial(now);
      expect(base.copyWith(amountPreset: TxnAmountPreset.under1000).amountBounds, (null, 1000));
      expect(base.copyWith(amountPreset: TxnAmountPreset.between1000and10000).amountBounds, (1000, 10000));
      expect(base.copyWith(amountPreset: TxnAmountPreset.above10000).amountBounds, (10000, null));
      expect(
        base.copyWith(amountPreset: TxnAmountPreset.custom, minAmount: 50, maxAmount: 500).amountBounds,
        (50, 500),
      );
    });

    test('cleared() resets every filter but keeps the search text', () {
      final f = TransactionFilters.initial(now).copyWith(
        kinds: {TransactionKind.purchase},
        paymentModes: {'Cash'},
        datePreset: TxnDatePreset.last30,
        partyFilter: TxnPartyFilter.supplier,
        search: 'rahul',
      );
      expect(f.hasTypeFilter, isTrue);
      final c = f.cleared();
      expect(c.kinds, isEmpty);
      expect(c.paymentModes, isEmpty);
      expect(c.datePreset, TxnDatePreset.all);
      expect(c.partyFilter, TxnPartyFilter.all);
      expect(c.search, 'rahul');
    });

    test('copyWith can explicitly clear nullable fields', () {
      final f = TransactionFilters.initial().copyWith(partyId: 'p1', partyName: 'Asha');
      expect(f.copyWith(partyId: null, partyName: null).partyId, isNull);
      expect(f.copyWith().partyId, 'p1');
    });

    test('copyWith accepts an int amount', () {
      final f = TransactionFilters.initial().copyWith(minAmount: 100);
      expect(f.minAmount, 100.0);
    });
  });
}
