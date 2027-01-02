// lib/features/transactions/presentation/transaction_history_screen.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/transaction_filters.dart';
import '../models/transaction_models.dart';
import '../providers/transaction_providers.dart';
import 'widgets/transaction_filter_sheets.dart';
import 'widgets/transaction_list_item.dart';
import 'widgets/txn_style.dart';

class TransactionHistoryScreen extends ConsumerStatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  ConsumerState<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState
    extends ConsumerState<TransactionHistoryScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 320) {
      ref.read(transactionListProvider.notifier).loadMore();
    }
  }

  void _setFilters(TransactionFilters f) {
    ref.read(transactionFiltersProvider.notifier).set(f);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final f = ref.read(transactionFiltersProvider);
      if (f.search != text.trim()) _setFilters(f.copyWith(search: text.trim()));
    });
    setState(() {}); // refresh the clear icon
  }

  void _clearSearch() {
    _search.clear();
    _debounce?.cancel();
    final f = ref.read(transactionFiltersProvider);
    _setFilters(f.copyWith(search: ''));
    setState(() {});
  }

  Future<void> _openSheet(
    Future<TransactionFilters?> Function(BuildContext, TransactionFilters) open,
  ) async {
    final current = ref.read(transactionFiltersProvider);
    final next = await open(context, current);
    if (next != null) _setFilters(next);
  }

  void _openDetail(TransactionListItem item) {
    context.push('/transaction-details/${item.kind.apiValue}/${item.id}');
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(transactionFiltersProvider);
    final list = ref.watch(transactionListProvider);

    return Scaffold(
      backgroundColor: TxnColors.pageBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _searchBar(filters),
            _chips(filters),
            const SizedBox(height: 4),
            Expanded(child: _body(filters, list)),
          ],
        ),
      ),
    );
  }

  // ── Search bar (Google Pay style pill) ─────────────────────────────────────

  Widget _searchBar(TransactionFilters f) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 10),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: TxnColors.text),
          ),
          Expanded(
            child: Container(
              height: 48,
              padding: const EdgeInsets.only(left: 16, right: 4),
              decoration: BoxDecoration(
                color: TxnColors.accentSoft,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    color: TxnColors.textMuted,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: _onSearchChanged,
                      textInputAction: TextInputAction.search,
                      style: txnText(size: 15, weight: FontWeight.w500),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: 'Search party, amount, invoice no.',
                        hintStyle: txnText(
                          size: 14.5,
                          weight: FontWeight.w500,
                          color: TxnColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  if (_search.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear search',
                      visualDensity: VisualDensity.compact,
                      onPressed: _clearSearch,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: TxnColors.textMuted,
                      ),
                    ),
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: TxnColors.textMuted,
                    ),
                    onSelected: (v) {
                      if (v == 'clear') {
                        _clearSearch();
                        _setFilters(TransactionFilters.initial());
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'clear',
                        enabled: f.hasAnyFilter,
                        child: const Text('Clear all filters'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Filter chips (Google Pay style) ────────────────────────────────────────

  Widget _chips(TransactionFilters f) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _chip(
            label: _paymentLabel(f),
            active: f.paymentModes.isNotEmpty,
            onTap: () => _openSheet(showPaymentMethodSheet),
          ),
          const SizedBox(width: 8),
          _chip(
            label: _dateLabel(f),
            active: f.datePreset != TxnDatePreset.all,
            onTap: () => _openSheet(showDateSheet),
          ),
          const SizedBox(width: 8),
          _chip(
            label: _amountLabel(f),
            active: f.amountPreset != TxnAmountPreset.any,
            onTap: () => _openSheet(showAmountSheet),
          ),
          const SizedBox(width: 8),
          _chip(
            label: _typeLabel(f),
            active: f.hasTypeFilter,
            onTap: () => _openSheet(showTransactionTypeSheet),
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: StadiumBorder(
        side: BorderSide(
          color: active ? TxnColors.accent : TxnColors.border,
          width: active ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: txnText(
                  size: 13.5,
                  weight: FontWeight.w600,
                  color: active ? TxnColors.text : TxnColors.textMuted,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: active ? TxnColors.text : TxnColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _paymentLabel(TransactionFilters f) => f.paymentModes.isEmpty
      ? 'Payment method'
      : (f.paymentModes.toList()..sort()).join(', ');

  String _dateLabel(TransactionFilters f) => switch (f.datePreset) {
    TxnDatePreset.all => 'Date',
    TxnDatePreset.month => TxnFmt.monthShort(f.month),
    TxnDatePreset.last30 => 'Last 30 days',
    TxnDatePreset.last90 => 'Last 90 days',
    TxnDatePreset.custom =>
      f.dateRange == null
          ? 'Custom'
          : '${TxnFmt.dayShort(f.dateRange!.start)} – ${TxnFmt.dayShort(f.dateRange!.end)}',
  };

  String _amountLabel(TransactionFilters f) => switch (f.amountPreset) {
    TxnAmountPreset.any => 'Amount',
    TxnAmountPreset.under1000 => 'Under ₹1,000',
    TxnAmountPreset.between1000and10000 => '₹1,000 – ₹10,000',
    TxnAmountPreset.above10000 => 'Above ₹10,000',
    TxnAmountPreset.custom => [
      if (f.minAmount != null) 'Min ${TxnFmt.moneyCompact(f.minAmount!)}',
      if (f.maxAmount != null) 'Max ${TxnFmt.moneyCompact(f.maxAmount!)}',
    ].join(' · ').ifEmpty('Custom'),
  };

  String _typeLabel(TransactionFilters f) {
    final parts = <String>[
      if (f.kinds.isNotEmpty)
        TransactionKind.values
            .where(f.kinds.contains)
            .map((k) => k.label)
            .join(', '),
      if (f.partyFilter != TxnPartyFilter.all)
        f.partyFilter == TxnPartyFilter.supplier ? 'Supplier' : 'Customer',
    ];
    return parts.isEmpty ? 'Transaction type' : parts.join(' · ');
  }

  // ── Body ───────────────────────────────────────────────────────────────────

  Widget _body(TransactionFilters f, TransactionListState s) {
    if (s.isLoading && s.items.isEmpty) return const _SkeletonList();

    if (s.error != null && s.items.isEmpty) {
      return _StateMessage(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load transactions',
        message: 'Check your connection.',
        actionLabel: 'Retry',
        onAction: () => ref.read(transactionListProvider.notifier).reload(),
      );
    }

    if (s.items.isEmpty) {
      return RefreshIndicator(
        color: TxnColors.accent,
        onRefresh: () => ref.read(transactionListProvider.notifier).reload(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _StateMessage(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions found',
              message: 'Try a different search or change the filters.',
              actionLabel: f.hasAnyFilter ? 'Clear all filters' : null,
              onAction: () {
                _clearSearch();
                _setFilters(TransactionFilters.initial());
              },
            ),
          ],
        ),
      );
    }

    // Flatten into month headers and rows (list is newest first).
    final rows = <Object>[];
    (int, int)? lastMonth;
    for (final item in s.items) {
      final m = (item.date.year, item.date.month);
      if (m != lastMonth) {
        rows.add(item.date);
        lastMonth = m;
      }
      rows.add(item);
    }

    return RefreshIndicator(
      color: TxnColors.accent,
      onRefresh: () => ref.read(transactionListProvider.notifier).reload(),
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: rows.length + 1,
        itemBuilder: (context, i) {
          if (i == rows.length) return _footer(s);
          final row = rows[i];
          if (row is DateTime) {
            return Padding(
              padding: EdgeInsets.only(top: i == 0 ? 6 : 18, bottom: 4),
              child: Text(
                TxnFmt.monthYear(row),
                style: txnText(
                  size: 14,
                  weight: FontWeight.w700,
                  color: TxnColors.textMuted,
                ),
              ),
            );
          }
          final item = row as TransactionListItem;
          return Column(
            children: [
              TransactionListTile(item: item, onTap: () => _openDetail(item)),
              const Divider(height: 1, color: TxnColors.border),
            ],
          );
        },
      ),
    );
  }

  Widget _footer(TransactionListState s) {
    if (s.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: TxnColors.accent,
            ),
          ),
        ),
      );
    }
    if (s.error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: TextButton(
            onPressed: () =>
                ref.read(transactionListProvider.notifier).loadMore(),
            child: Text(
              'Couldn’t load more. Tap to retry',
              style: txnText(size: 13, color: TxnColors.accent),
            ),
          ),
        ),
      );
    }
    if (!s.hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: Text(
            '${s.total} transaction${s.total == 1 ? '' : 's'}',
            style: txnText(
              size: 12,
              weight: FontWeight.w600,
              color: TxnColors.textMuted,
            ),
          ),
        ),
      );
    }
    return const SizedBox(height: 40);
  }
}

extension _IfEmpty on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

class _SkeletonList extends StatelessWidget {
  const _SkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      itemCount: 6,
      itemBuilder: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: TxnColors.accentSoft,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 12,
                    width: 140,
                    color: TxnColors.accentSoft,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 10,
                    width: 100,
                    color: TxnColors.accentSoft,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _StateMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 60, 32, 32),
      child: Column(
        children: [
          Icon(icon, color: TxnColors.textMuted, size: 44),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: txnText(size: 16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: txnText(
              size: 13,
              weight: FontWeight.w500,
              color: TxnColors.textMuted,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                shape: const StadiumBorder(),
                side: const BorderSide(color: TxnColors.border),
              ),
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: txnText(size: 13.5, weight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
