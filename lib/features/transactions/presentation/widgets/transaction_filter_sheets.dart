// lib/features/transactions/presentation/widgets/transaction_filter_sheets.dart
//
// Bottom sheets opened from the filter chips. Each sheet edits a local draft.
//   Apply      -> returns the updated filters (sheet closes)
//   Clear all  -> resets only this sheet's filter and returns it (sheet closes)
//   X / cancel / tap outside / drag down -> returns null, nothing changes.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/services/api_service.dart';
import '../../models/transaction_filters.dart';
import '../../models/transaction_models.dart';
import 'txn_style.dart';

Future<TransactionFilters?> _open(BuildContext context, Widget sheet) {
  return showModalBottomSheet<TransactionFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black38,
    builder: (_) => sheet,
  );
}

Future<TransactionFilters?> showPaymentMethodSheet(
  BuildContext context,
  TransactionFilters current,
) =>
    _open(context, _PaymentMethodSheet(current: current));

Future<TransactionFilters?> showDateSheet(
  BuildContext context,
  TransactionFilters current,
) =>
    _open(context, _DateSheet(current: current));

Future<TransactionFilters?> showAmountSheet(
  BuildContext context,
  TransactionFilters current,
) =>
    _open(context, _AmountSheet(current: current));

Future<TransactionFilters?> showTransactionTypeSheet(
  BuildContext context,
  TransactionFilters current,
) =>
    _open(context, _TransactionTypeSheet(current: current));

// ── Shared frame ─────────────────────────────────────────────────────────────

class _SheetFrame extends StatelessWidget {
  final String title;
  final Widget child;
  final VoidCallback onApply;
  final VoidCallback onClearAll;

  const _SheetFrame({
    required this.title,
    required this.child,
    required this.onApply,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.88;
    final bottomPad = MediaQuery.of(context).viewPadding.bottom;
    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFD1D5DB),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: txnText(size: 19, weight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: TxnColors.text),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: child,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + bottomPad),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: TxnColors.accent,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onApply,
                    child: Text('Apply',
                        style: txnText(size: 15, weight: FontWeight.w700, color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: TxnColors.border),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onClearAll,
                    child: Text('Clear all',
                        style: txnText(size: 15, weight: FontWeight.w600, color: TxnColors.text)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Google-style option row: label on the left, control on the right. Whole row is tappable.
class _OptionRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool selected;
  final bool radio;
  final VoidCallback onTap;

  const _OptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.radio = false,
  });

  @override
  Widget build(BuildContext context) {
    final icon = radio
        ? (selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded)
        : (selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: txnText(size: 15, weight: FontWeight.w500)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: txnText(size: 12, weight: FontWeight.w500, color: TxnColors.textMuted)),
                  ],
                ],
              ),
            ),
            Icon(
              icon,
              size: 22,
              color: selected ? TxnColors.accent : const Color(0xFF9CA3AF),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
        child: Text(text, style: txnText(size: 12.5, weight: FontWeight.w700, color: TxnColors.textMuted)),
      );
}

// ── Payment Method ───────────────────────────────────────────────────────────

class _PaymentMethodSheet extends StatefulWidget {
  final TransactionFilters current;
  const _PaymentMethodSheet({required this.current});

  @override
  State<_PaymentMethodSheet> createState() => _PaymentMethodSheetState();
}

class _PaymentMethodSheetState extends State<_PaymentMethodSheet> {
  late Set<String> _draft = {...widget.current.paymentModes};

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: 'Payment method',
      onApply: () => Navigator.of(context).pop(widget.current.copyWith(paymentModes: _draft)),
      onClearAll: () => Navigator.of(context).pop(widget.current.copyWith(paymentModes: <String>{})),
      child: Column(
        children: [
          for (final mode in kTxnPaymentModes)
            _OptionRow(
              label: mode,
              selected: _draft.contains(mode),
              onTap: () => setState(() {
                _draft = {..._draft};
                _draft.contains(mode) ? _draft.remove(mode) : _draft.add(mode);
              }),
            ),
        ],
      ),
    );
  }
}

// ── Date ─────────────────────────────────────────────────────────────────────

class _DateSheet extends StatefulWidget {
  final TransactionFilters current;
  const _DateSheet({required this.current});

  @override
  State<_DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<_DateSheet> {
  late TxnDatePreset _preset = widget.current.datePreset;
  late DateTime _month = widget.current.month;
  late DateTimeRange? _custom = widget.current.customRange;

  String _monthLabel(DateTime d) => TxnFmt.month(d);

  void _shiftMonth(int delta) {
    final now = DateTime.now();
    final next = DateTime(_month.year, _month.month + delta, 1);
    if (next.isAfter(DateTime(now.year, now.month, 1))) return;
    setState(() {
      _month = next;
      _preset = TxnDatePreset.month;
    });
  }

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _custom,
    );
    if (picked == null) return;
    setState(() {
      _custom = picked;
      _preset = TxnDatePreset.custom;
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isLatest = _month.year == now.year && _month.month == now.month;
    return _SheetFrame(
      title: 'Date',
      onApply: () => Navigator.of(context).pop(widget.current.copyWith(
        datePreset: _preset,
        month: _month,
        customRange: _custom,
      )),
      onClearAll: () => Navigator.of(context).pop(widget.current.copyWith(
        datePreset: TxnDatePreset.all,
        customRange: null,
      )),
      child: Column(
        children: [
          _OptionRow(
            label: 'All time',
            radio: true,
            selected: _preset == TxnDatePreset.all,
            onTap: () => setState(() => _preset = TxnDatePreset.all),
          ),
          _OptionRow(
            label: 'This month',
            radio: true,
            selected: _preset == TxnDatePreset.month,
            onTap: () => setState(() {
              _preset = TxnDatePreset.month;
              _month = DateTime(now.year, now.month, 1);
            }),
          ),
          if (_preset == TxnDatePreset.month)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: TxnColors.accentSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => _shiftMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        _monthLabel(_month),
                        textAlign: TextAlign.center,
                        style: txnText(size: 14, weight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      onPressed: isLatest ? null : () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
            ),
          _OptionRow(
            label: 'Last 30 days',
            radio: true,
            selected: _preset == TxnDatePreset.last30,
            onTap: () => setState(() => _preset = TxnDatePreset.last30),
          ),
          _OptionRow(
            label: 'Last 90 days',
            radio: true,
            selected: _preset == TxnDatePreset.last90,
            onTap: () => setState(() => _preset = TxnDatePreset.last90),
          ),
          _OptionRow(
            label: 'Custom range',
            subtitle: _custom == null
                ? null
                : '${TxnFmt.dayShort(_custom!.start)} – ${TxnFmt.day(_custom!.end)}',
            radio: true,
            selected: _preset == TxnDatePreset.custom,
            onTap: _pickCustom,
          ),
        ],
      ),
    );
  }
}

// ── Amount ───────────────────────────────────────────────────────────────────

class _AmountSheet extends StatefulWidget {
  final TransactionFilters current;
  const _AmountSheet({required this.current});

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late TxnAmountPreset _preset = widget.current.amountPreset;
  late final TextEditingController _min =
      TextEditingController(text: widget.current.minAmount?.toStringAsFixed(0) ?? '');
  late final TextEditingController _max =
      TextEditingController(text: widget.current.maxAmount?.toStringAsFixed(0) ?? '');

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _apply() {
    final min = double.tryParse(_min.text.trim());
    final max = double.tryParse(_max.text.trim());
    if (_preset == TxnAmountPreset.custom && min != null && max != null && min > max) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Minimum cannot be greater than maximum.')),
      );
      return;
    }
    Navigator.of(context).pop(widget.current.copyWith(
      amountPreset: _preset,
      minAmount: _preset == TxnAmountPreset.custom ? min : null,
      maxAmount: _preset == TxnAmountPreset.custom ? max : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final options = <(TxnAmountPreset, String)>[
      (TxnAmountPreset.any, 'Any amount'),
      (TxnAmountPreset.under1000, 'Under ₹1,000'),
      (TxnAmountPreset.between1000and10000, '₹1,000 – ₹10,000'),
      (TxnAmountPreset.above10000, 'Above ₹10,000'),
      (TxnAmountPreset.custom, 'Custom range'),
    ];
    return _SheetFrame(
      title: 'Amount',
      onApply: _apply,
      onClearAll: () => Navigator.of(context).pop(widget.current.copyWith(
        amountPreset: TxnAmountPreset.any,
        minAmount: null,
        maxAmount: null,
      )),
      child: Column(
        children: [
          for (final (preset, label) in options)
            _OptionRow(
              label: label,
              radio: true,
              selected: _preset == preset,
              onTap: () => setState(() => _preset = preset),
            ),
          if (_preset == TxnAmountPreset.custom)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  Expanded(child: _amountField(_min, 'Min ₹')),
                  const SizedBox(width: 12),
                  Expanded(child: _amountField(_max, 'Max ₹')),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _amountField(TextEditingController c, String hint) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        style: txnText(size: 15, weight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: TxnColors.accentSoft,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      );
}

// ── Transaction type + party ─────────────────────────────────────────────────

class _TransactionTypeSheet extends StatefulWidget {
  final TransactionFilters current;
  const _TransactionTypeSheet({required this.current});

  @override
  State<_TransactionTypeSheet> createState() => _TransactionTypeSheetState();
}

class _TransactionTypeSheetState extends State<_TransactionTypeSheet> {
  late Set<TransactionKind> _kinds = {...widget.current.kinds};
  late TxnPartyFilter _party = widget.current.partyFilter;
  late String? _partyId = widget.current.partyId;
  late String? _partyName = widget.current.partyName;

  List<Map<String, dynamic>> _parties = const [];
  bool _loadingParties = false;

  @override
  void initState() {
    super.initState();
    if (_party != TxnPartyFilter.all) _loadParties();
  }

  Future<void> _loadParties() async {
    setState(() => _loadingParties = true);
    final type = _party == TxnPartyFilter.supplier ? 'supplier' : 'customer';
    final json = await ApiService.fetchParties(null, type);
    if (!mounted) return;
    setState(() {
      _parties = (json['parties'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _loadingParties = false;
    });
  }

  void _selectParty(TxnPartyFilter p) {
    setState(() {
      _party = p;
      _partyId = null;
      _partyName = null;
      _parties = const [];
    });
    if (p != TxnPartyFilter.all) _loadParties();
  }

  @override
  Widget build(BuildContext context) {
    const kindOptions = <(TransactionKind, String)>[
      (TransactionKind.sale, 'Sales'),
      (TransactionKind.purchase, 'Purchase'),
      (TransactionKind.paymentIn, 'Payment In'),
      (TransactionKind.paymentOut, 'Payment Out'),
    ];
    return _SheetFrame(
      title: 'Transaction type',
      onApply: () => Navigator.of(context).pop(widget.current.copyWith(
        kinds: _kinds,
        partyFilter: _party,
        partyId: _partyId,
        partyName: _partyName,
      )),
      onClearAll: () => Navigator.of(context).pop(widget.current.copyWith(
        kinds: <TransactionKind>{},
        partyFilter: TxnPartyFilter.all,
        partyId: null,
        partyName: null,
      )),
      child: Column(
        children: [
          for (final (kind, label) in kindOptions)
            _OptionRow(
              label: label,
              selected: _kinds.contains(kind),
              onTap: () => setState(() {
                _kinds = {..._kinds};
                _kinds.contains(kind) ? _kinds.remove(kind) : _kinds.add(kind);
              }),
            ),
          const _SectionLabel('Party'),
          _OptionRow(
            label: 'Supplier',
            radio: true,
            selected: _party == TxnPartyFilter.supplier,
            onTap: () => _selectParty(TxnPartyFilter.supplier),
          ),
          _OptionRow(
            label: 'Customer',
            radio: true,
            selected: _party == TxnPartyFilter.customer,
            onTap: () => _selectParty(TxnPartyFilter.customer),
          ),
          _OptionRow(
            label: 'All',
            radio: true,
            selected: _party == TxnPartyFilter.all,
            onTap: () => _selectParty(TxnPartyFilter.all),
          ),
          if (_party != TxnPartyFilter.all) ...[
            const _SectionLabel('Select party'),
            if (_loadingParties)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: TxnColors.accent),
                  ),
                ),
              )
            else ...[
              _OptionRow(
                label: 'All ${_party == TxnPartyFilter.supplier ? 'suppliers' : 'customers'}',
                radio: true,
                selected: _partyId == null,
                onTap: () => setState(() {
                  _partyId = null;
                  _partyName = null;
                }),
              ),
              for (final p in _parties)
                _OptionRow(
                  label: '${p['name'] ?? 'Party'}',
                  radio: true,
                  selected: _partyId == '${p['id']}',
                  onTap: () => setState(() {
                    _partyId = '${p['id']}';
                    _partyName = '${p['name'] ?? ''}';
                  }),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
