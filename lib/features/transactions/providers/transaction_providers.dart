// lib/features/transactions/providers/transaction_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/services/api_service.dart';
import '../../../core/services/transaction_change_bus.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/transaction_filters.dart';
import '../models/transaction_models.dart';

final _dayFmt = DateFormat('yyyy-MM-dd');

/// Id of the business currently open. The transaction list and filters depend
/// on it: when the user switches business, both must reset and reload, so the
/// previous business's rows never stay on screen.
final _activeBusinessIdProvider = Provider<String?>(
  (ref) => ref.watch(authProvider.select((s) => s.activeBusiness?.id)),
);

class TransactionApiException implements Exception {
  final String message;
  const TransactionApiException(this.message);
  @override
  String toString() => message;
}

// ── Filters ──────────────────────────────────────────────────────────────────

class TransactionFiltersNotifier extends Notifier<TransactionFilters> {
  @override
  TransactionFilters build() {
    // A business switch clears filters (party, search, etc.) from the old business.
    ref.watch(_activeBusinessIdProvider);
    return TransactionFilters.initial();
  }

  void set(TransactionFilters next) => state = next;
}

final transactionFiltersProvider =
    NotifierProvider<TransactionFiltersNotifier, TransactionFilters>(
      TransactionFiltersNotifier.new,
    );

// ── Paginated list ───────────────────────────────────────────────────────────

class TransactionListState {
  final List<TransactionListItem> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final int total;
  final String? error;

  const TransactionListState({
    this.items = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 0,
    this.total = 0,
    this.error,
  });

  TransactionListState copyWith({
    List<TransactionListItem>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    int? total,
    Object? error = _keep,
  }) {
    return TransactionListState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      total: total ?? this.total,
      error: identical(error, _keep) ? this.error : error as String?,
    );
  }
}

const _keep = Object();

class TransactionListNotifier extends Notifier<TransactionListState> {
  static const _pageSize = 20;
  int _seq = 0; // Guards against stale responses from earlier filters.

  @override
  TransactionListState build() {
    // Any filter change or business switch rebuilds this notifier and reloads
    // from page 1. Returning empty loading state drops the previous business's rows.
    ref.watch(_activeBusinessIdProvider);
    ref.watch(transactionFiltersProvider);
    // A sale, purchase or payment was saved or deleted: show it without a manual refresh.
    final changes = TransactionChangeBus.changes.listen((_) => reload());
    ref.onDispose(changes.cancel);
    Future.microtask(reload);
    return const TransactionListState(isLoading: true);
  }

  Future<TransactionPage> _fetch(int page) async {
    final f = ref.read(transactionFiltersProvider);
    final range = f.dateRange;
    final (minAmount, maxAmount) = f.amountBounds;
    final json = await ApiService.fetchTransactionHistory(
      types: f.kinds.isEmpty ? null : f.kinds.map((k) => k.apiValue).join(','),
      startDate: range == null ? null : _dayFmt.format(range.start),
      endDate: range == null ? null : _dayFmt.format(range.end),
      partyId: f.partyId,
      partyType: switch (f.partyFilter) {
        TxnPartyFilter.all => null,
        TxnPartyFilter.supplier => 'supplier',
        TxnPartyFilter.customer => 'customer',
      },
      paymentMode: f.paymentModes.isEmpty ? null : f.paymentModes.join(','),
      minAmount: minAmount,
      maxAmount: maxAmount,
      search: f.search,
      page: page,
      limit: _pageSize,
    );
    if (json['success'] != true) {
      throw TransactionApiException(
        '${json['message'] ?? 'Could not load transactions.'}',
      );
    }
    return TransactionPage.fromJson(json);
  }

  /// Reloads from page 1. Existing rows stay visible while refreshing.
  Future<void> reload() async {
    final seq = ++_seq;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final page = await _fetch(1);
      if (seq != _seq) return;
      state = state.copyWith(
        items: page.items,
        isLoading: false,
        hasMore: page.hasMore,
        page: 1,
        total: page.total,
        error: null,
      );
    } catch (e) {
      if (seq != _seq) return;
      state = state.copyWith(
        isLoading: false,
        error: e is TransactionApiException
            ? e.message
            : 'Could not load transactions. Check your connection.',
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    final seq = _seq;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _fetch(state.page + 1);
      if (seq != _seq) return;
      state = state.copyWith(
        items: [...state.items, ...page.items],
        isLoadingMore: false,
        hasMore: page.hasMore,
        page: state.page + 1,
        total: page.total,
      );
    } catch (_) {
      if (seq != _seq) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }
}

final transactionListProvider =
    NotifierProvider<TransactionListNotifier, TransactionListState>(
      TransactionListNotifier.new,
    );

// ── Detail ───────────────────────────────────────────────────────────────────

typedef TxnRef = ({String type, String id, String? businessId});

final transactionDetailProvider = FutureProvider.autoDispose
    .family<TransactionDetail, TxnRef>((ref, r) async {
      final json = await ApiService.fetchTransactionDetail(
        type: r.type,
        id: r.id,
        businessId: r.businessId,
      );
      if (json['success'] != true || json['transaction'] is! Map) {
        throw TransactionApiException(
          '${json['message'] ?? 'Could not load this transaction.'}',
        );
      }
      return TransactionDetail.fromJson(json);
    });
