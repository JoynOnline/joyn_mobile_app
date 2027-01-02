// lib/features/transactions/models/transaction_filters.dart

import 'package:flutter/material.dart';

import 'transaction_models.dart';

/// Date options shown in the Date sheet.
enum TxnDatePreset { all, month, last30, last90, custom }

/// Amount options shown in the Amount sheet.
enum TxnAmountPreset { any, under1000, between1000and10000, above10000, custom }

/// Party type options shown in the Transaction Type sheet.
enum TxnPartyFilter { all, supplier, customer }

const _sentinel = Object();

/// Payment methods offered in the Payment Method sheet (values match API payment_mode).
const kTxnPaymentModes = <String>['Cash', 'UPI', 'Bank', 'Credit'];

class TransactionFilters {
  /// Selected transaction types. Empty means all types.
  final Set<TransactionKind> kinds;

  /// Selected payment methods. Empty means all methods.
  final Set<String> paymentModes;

  final TxnDatePreset datePreset;

  /// First day of the month when [datePreset] is [TxnDatePreset.month].
  final DateTime month;
  final DateTimeRange? customRange;

  final TxnAmountPreset amountPreset;
  final double? minAmount;
  final double? maxAmount;

  final TxnPartyFilter partyFilter;
  final String? partyId;
  final String? partyName;

  /// Free-text search: party name, invoice/receipt number, transaction id, amount.
  final String search;

  const TransactionFilters({
    required this.kinds,
    required this.paymentModes,
    required this.datePreset,
    required this.month,
    required this.customRange,
    required this.amountPreset,
    required this.minAmount,
    required this.maxAmount,
    required this.partyFilter,
    required this.partyId,
    required this.partyName,
    required this.search,
  });

  factory TransactionFilters.initial([DateTime? now]) {
    final n = now ?? DateTime.now();
    return TransactionFilters(
      kinds: const {},
      paymentModes: const {},
      datePreset: TxnDatePreset.all,
      month: DateTime(n.year, n.month, 1),
      customRange: null,
      amountPreset: TxnAmountPreset.any,
      minAmount: null,
      maxAmount: null,
      partyFilter: TxnPartyFilter.all,
      partyId: null,
      partyName: null,
      search: '',
    );
  }

  /// Inclusive date range, or null when the date filter is "All time".
  DateTimeRange? get dateRange {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (datePreset) {
      case TxnDatePreset.all:
        return null;
      case TxnDatePreset.month:
        return DateTimeRange(
          start: month,
          end: DateTime(month.year, month.month + 1, 0),
        );
      case TxnDatePreset.last30:
        return DateTimeRange(
          start: today.subtract(const Duration(days: 29)),
          end: today,
        );
      case TxnDatePreset.last90:
        return DateTimeRange(
          start: today.subtract(const Duration(days: 89)),
          end: today,
        );
      case TxnDatePreset.custom:
        return customRange ?? DateTimeRange(start: today, end: today);
    }
  }

  /// Minimum and maximum for the selected amount option.
  (double?, double?) get amountBounds => switch (amountPreset) {
        TxnAmountPreset.any => (null, null),
        TxnAmountPreset.under1000 => (null, 1000),
        TxnAmountPreset.between1000and10000 => (1000, 10000),
        TxnAmountPreset.above10000 => (10000, null),
        TxnAmountPreset.custom => (minAmount, maxAmount),
      };

  bool get hasTypeFilter =>
      kinds.isNotEmpty || partyFilter != TxnPartyFilter.all || partyId != null;

  bool get hasAnyFilter =>
      kinds.isNotEmpty ||
      paymentModes.isNotEmpty ||
      datePreset != TxnDatePreset.all ||
      amountPreset != TxnAmountPreset.any ||
      partyFilter != TxnPartyFilter.all ||
      partyId != null ||
      search.trim().isNotEmpty;

  bool get isCurrentMonth {
    final now = DateTime.now();
    return datePreset == TxnDatePreset.month &&
        month.year == now.year &&
        month.month == now.month;
  }

  TransactionFilters copyWith({
    Set<TransactionKind>? kinds,
    Set<String>? paymentModes,
    TxnDatePreset? datePreset,
    DateTime? month,
    Object? customRange = _sentinel,
    TxnAmountPreset? amountPreset,
    Object? minAmount = _sentinel,
    Object? maxAmount = _sentinel,
    TxnPartyFilter? partyFilter,
    Object? partyId = _sentinel,
    Object? partyName = _sentinel,
    String? search,
  }) {
    return TransactionFilters(
      kinds: kinds ?? this.kinds,
      paymentModes: paymentModes ?? this.paymentModes,
      datePreset: datePreset ?? this.datePreset,
      month: month ?? this.month,
      customRange: identical(customRange, _sentinel)
          ? this.customRange
          : customRange as DateTimeRange?,
      amountPreset: amountPreset ?? this.amountPreset,
      minAmount: identical(minAmount, _sentinel)
          ? this.minAmount
          : (minAmount as num?)?.toDouble(),
      maxAmount: identical(maxAmount, _sentinel)
          ? this.maxAmount
          : (maxAmount as num?)?.toDouble(),
      partyFilter: partyFilter ?? this.partyFilter,
      partyId:
          identical(partyId, _sentinel) ? this.partyId : partyId as String?,
      partyName: identical(partyName, _sentinel)
          ? this.partyName
          : partyName as String?,
      search: search ?? this.search,
    );
  }

  /// Clears every filter back to the default ("All").
  TransactionFilters cleared() => TransactionFilters.initial().copyWith(
        search: search,
      );
}
