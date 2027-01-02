// lib/features/transactions/presentation/widgets/txn_style.dart
//
// Light palette and shared helpers for the transaction screens.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../models/transaction_models.dart';

class TxnColors {
  TxnColors._();

  // Light, neutral palette. No violet/indigo anywhere.
  static const pageBg = Color(0xFFFFFFFF);
  static const card = Colors.white;
  static const border = Color(0xFFE5E7EB);
  static const text = Color(0xFF111827);
  static const textMuted = Color(0xFF6B7280);
  static const accent = Color(0xFF111827); // primary ink for selected states and Apply
  static const accentSoft = Color(0xFFF3F4F6);

  static const sale = Color(0xFF0F766E);
  static const saleSoft = Color(0xFFE6F4F2);
  static const purchase = Color(0xFFB45309);
  static const purchaseSoft = Color(0xFFFDF3E4);
  static const incoming = Color(0xFF15803D);
  static const incomingSoft = Color(0xFFE8F6EE);
  static const outgoing = Color(0xFFDC2626);
  static const outgoingSoft = Color(0xFFFDECEC);

  static const paid = Color(0xFF15803D);
  static const partial = Color(0xFFB45309);
  static const unpaid = Color(0xFFDC2626);
  static const neutral = Color(0xFF6B7280);

  static const shadow = Color(0x0A111827);
}

class TxnFmt {
  TxnFmt._();

  static final _money = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  static final _moneyCompact = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );
  static final _dayLabel = DateFormat('dd MMM yyyy');
  static final _dayShort = DateFormat('dd MMM');
  static final _time = DateFormat('dd MMM yyyy, hh:mm a');
  static final _month = DateFormat('MMMM yyyy');
  static final _monthShort = DateFormat('MMM yyyy');

  static String money(num v) => _money.format(v);
  static String moneyCompact(num v) => _moneyCompact.format(v);
  static String day(DateTime d) => _dayLabel.format(d);
  static String dayShort(DateTime d) => _dayShort.format(d);
  static String month(DateTime d) => _month.format(d);
  static String monthShort(DateTime d) => _monthShort.format(d);
  static final _monthYear = DateFormat('MMMM yyyy');
  static String monthYear(DateTime d) => _monthYear.format(d);
  static String dateTime(DateTime d) => _time.format(d);

  /// Section header label: "Today", "Yesterday", or "Wed, 30 Dec 2026".
  static String sectionLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('EEE, dd MMM yyyy').format(d);
  }
}

class TxnKindStyle {
  final IconData icon;
  final Color color;
  final Color soft;
  const TxnKindStyle(this.icon, this.color, this.soft);

  static TxnKindStyle of(TransactionKind k) => switch (k) {
        TransactionKind.sale => const TxnKindStyle(
            Icons.shopping_cart_outlined, TxnColors.sale, TxnColors.saleSoft),
        TransactionKind.purchase => const TxnKindStyle(
            Icons.shopping_bag_outlined,
            TxnColors.purchase,
            TxnColors.purchaseSoft),
        TransactionKind.paymentIn => const TxnKindStyle(
            Icons.south_west_rounded,
            TxnColors.incoming,
            TxnColors.incomingSoft),
        TransactionKind.paymentOut => const TxnKindStyle(
            Icons.north_east_rounded,
            TxnColors.outgoing,
            TxnColors.outgoingSoft),
      };
}

class TxnStatusStyle {
  final String label;
  final Color color;
  const TxnStatusStyle(this.label, this.color);

  static TxnStatusStyle of(TxnPaymentStatus s) => switch (s) {
        TxnPaymentStatus.paid => const TxnStatusStyle('Paid', TxnColors.paid),
        TxnPaymentStatus.partial =>
          const TxnStatusStyle('Partial', TxnColors.partial),
        TxnPaymentStatus.unpaid =>
          const TxnStatusStyle('Unpaid', TxnColors.unpaid),
        TxnPaymentStatus.completed =>
          const TxnStatusStyle('Completed', TxnColors.paid),
        TxnPaymentStatus.unknown =>
          const TxnStatusStyle('Not tracked', TxnColors.neutral),
      };
}

class TxnStatusChip extends StatelessWidget {
  final TxnPaymentStatus status;
  const TxnStatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final s = TxnStatusStyle.of(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: s.color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        s.label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: s.color,
        ),
      ),
    );
  }
}

TextStyle txnText({
  double size = 14,
  FontWeight weight = FontWeight.w600,
  Color color = TxnColors.text,
  double? height,
}) =>
    GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
