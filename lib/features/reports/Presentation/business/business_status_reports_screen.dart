import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/report_export_service.dart';
import '../../../../core/theme/joyn_colors.dart';
import '../../../../core/theme/joyn_typography.dart';

enum BusinessStatusReportType {
  bankStatement,
  discountReport,
  loanStatement,
}

class BusinessStatusReportScreen extends StatefulWidget {
  final BusinessStatusReportType reportType;

  const BusinessStatusReportScreen({super.key, required this.reportType});

  @override
  State<BusinessStatusReportScreen> createState() => _BusinessStatusReportScreenState();
}

class _BusinessStatusReportScreenState extends State<BusinessStatusReportScreen> {
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _selectedMode = 'All';
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month >= 4 ? 4 : 1, 1);
  DateTime _endDate = DateTime.now();

  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _entries = [];

  final _currencyFmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

  String get _title {
    switch (widget.reportType) {
      case BusinessStatusReportType.bankStatement:
        return 'Bank Statement';
      case BusinessStatusReportType.discountReport:
        return 'Discount Report';
      case BusinessStatusReportType.loanStatement:
        return 'Loan Statement';
    }
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final startStr = DateFormat('yyyy-MM-dd').format(_startDate);
    final endStr = DateFormat('yyyy-MM-dd').format(_endDate);

    try {
      late Map<String, dynamic> res;
      if (widget.reportType == BusinessStatusReportType.discountReport) {
        res = await ApiService.getDiscountReport(startDate: startStr, endDate: endStr);
      } else if (widget.reportType == BusinessStatusReportType.loanStatement) {
        res = await ApiService.getBankStatementReport(startDate: startStr, endDate: endStr, mode: 'loan');
      } else {
        res = await ApiService.getBankStatementReport(
          startDate: startStr,
          endDate: endStr,
          mode: _selectedMode == 'All' ? null : _selectedMode,
        );
      }

      if (!mounted) return;
      if (res['success'] == true) {
        setState(() {
          _summary = Map<String, dynamic>.from(res['summary'] ?? {});
          _entries = List<Map<String, dynamic>>.from(res['entries'] ?? []);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['message']?.toString() ?? 'Failed to load report.';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
    );
    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadData();
    }
  }

  double _num(dynamic v) => (v is num) ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? 0.0);

  ({List<String> headers, List<List<String>> rows, Map<String, String> summary}) _buildExportData() {
    if (widget.reportType == BusinessStatusReportType.discountReport) {
      return (
        headers: ['Date', 'Type', 'Doc No', 'Party Name', 'Gross Amount', 'Discount', 'Discount %', 'Net Amount'],
        rows: _entries
            .map((e) => [
                  '${e['date'] ?? ''}',
                  '${e['type'] ?? ''}',
                  '${e['docNo'] ?? ''}',
                  '${e['partyName'] ?? ''}',
                  _currencyFmt.format(_num(e['grossAmount'])),
                  _currencyFmt.format(_num(e['discountAmount'])),
                  '${_num(e['discountPercent']).toStringAsFixed(1)}%',
                  _currencyFmt.format(_num(e['netAmount'])),
                ])
            .toList(),
        summary: {'Total Discount': _currencyFmt.format(_num(_summary['totalDiscount']))},
      );
    }
    return (
      headers: ['Date', 'Type', 'Ref No', 'Party Name', 'Mode', 'Credit (+)', 'Debit (-)', 'Running Balance'],
      rows: _entries
          .map((e) => [
                '${e['date'] ?? ''}',
                '${e['type'] ?? ''}',
                '${e['referenceNo'] ?? ''}',
                '${e['partyName'] ?? ''}',
                '${e['paymentMode'] ?? ''}',
                _currencyFmt.format(_num(e['credit'])),
                _currencyFmt.format(_num(e['debit'])),
                _currencyFmt.format(_num(e['runningBalance'])),
              ])
          .toList(),
      summary: {
        'Total Credits': _currencyFmt.format(_num(_summary['totalCredits'])),
        'Total Debits': _currencyFmt.format(_num(_summary['totalDebits'])),
        'Net Balance': _currencyFmt.format(_num(_summary['netBalance'])),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final rangeLabel = '${DateFormat('dd MMM yy').format(_startDate)} - ${DateFormat('dd MMM yy').format(_endDate)}';
    final exportData = _buildExportData();

    return Scaffold(
      backgroundColor: JoynColors.background,
      appBar: AppBar(
        backgroundColor: JoynColors.surface,
        elevation: 0,
        title: Text(_title, style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700)),
        actions: [
          ...ReportExportService.buildAppBarActions(
            context: context,
            title: _title,
            periodLabel: rangeLabel,
            summaryStats: exportData.summary,
            tableHeaders: exportData.headers,
            tableRows: exportData.rows,
          ),
          IconButton(icon: const Icon(Icons.date_range_rounded), onPressed: _pickDateRange),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: JoynColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                        decoration: InputDecoration(
                          hintText: 'Search party, ref no, mode...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          isDense: true,
                          filled: true,
                          fillColor: JoynColors.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: _pickDateRange,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        decoration: BoxDecoration(
                          color: JoynColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          rangeLabel,
                          style: JoynTypography.caption.copyWith(
                            color: JoynColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.reportType == BusinessStatusReportType.bankStatement) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', 'Bank', 'UPI', 'Cash', 'Card', 'Cheque'].map((m) {
                        final selected = _selectedMode == m;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(m),
                            selected: selected,
                            onSelected: (_) {
                              setState(() => _selectedMode = m);
                              _loadData();
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, style: JoynTypography.bodyMedium),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadData,
                        child: _buildBody(),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final rows = _entries.where((e) {
      if (_searchQuery.isEmpty) return true;
      return (e['partyName']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
          (e['referenceNo']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
          (e['docNo']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
          (e['paymentMode']?.toString().toLowerCase() ?? '').contains(_searchQuery);
    }).toList();

    if (widget.reportType == BusinessStatusReportType.discountReport) {
      return ListView(
        children: [
          _summaryBox([
            MapEntry('Sale Discounts', _currencyFmt.format(_num(_summary['totalSaleDiscount']))),
            MapEntry('Purchase Discounts', _currencyFmt.format(_num(_summary['totalPurchaseDiscount']))),
            MapEntry('Total Discount', _currencyFmt.format(_num(_summary['totalDiscount']))),
          ]),
          if (rows.isEmpty)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No discount records found.')))
          else
            ...rows.map((e) => _card(
                  '${e['docNo']} (${e['type']}) — ${e['partyName']}',
                  '${e['date']} • Gross: ${_currencyFmt.format(_num(e['grossAmount']))} • Net: ${_currencyFmt.format(_num(e['netAmount']))}',
                  _currencyFmt.format(_num(e['discountAmount'])),
                  '${_num(e['discountPercent']).toStringAsFixed(1)}% off',
                )),
        ],
      );
    }

    return ListView(
      children: [
        _summaryBox([
          MapEntry('Total Credits (In)', _currencyFmt.format(_num(_summary['totalCredits']))),
          MapEntry('Total Debits (Out)', _currencyFmt.format(_num(_summary['totalDebits']))),
          MapEntry('Net Balance', _currencyFmt.format(_num(_summary['netBalance']))),
        ]),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(40),
            child: Center(
              child: Text(widget.reportType == BusinessStatusReportType.loanStatement
                  ? 'No loan transactions recorded in this period.'
                  : 'No bank/payment transactions found in this period.'),
            ),
          )
        else
          ...rows.map((e) {
            final isCredit = _num(e['credit']) > 0;
            final amt = isCredit ? _num(e['credit']) : _num(e['debit']);
            return _card(
              '${e['type']} • ${e['partyName']}',
              '${e['date']} • ${e['referenceNo']} • Mode: ${e['paymentMode']}',
              '${isCredit ? '+' : '-'}${_currencyFmt.format(amt)}',
              'Bal: ${_currencyFmt.format(_num(e['runningBalance']))}',
              amtColor: isCredit ? JoynColors.success : JoynColors.error,
            );
          }),
      ],
    );
  }

  Widget _summaryBox(List<MapEntry<String, String>> items) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: JoynColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JoynColors.border),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        children: items
            .map((e) => SizedBox(
                  width: 145,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.key, style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText)),
                      const SizedBox(height: 2),
                      Text(e.value, style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }

  Widget _card(String title, String sub, String rightTop, String rightBottom, {Color? amtColor}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: JoynColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JoynColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(sub, style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(rightTop,
                  style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700, color: amtColor)),
              const SizedBox(height: 2),
              Text(rightBottom, style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText)),
            ],
          ),
        ],
      ),
    );
  }
}
