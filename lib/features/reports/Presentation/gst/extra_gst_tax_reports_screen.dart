import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/report_export_service.dart';
import '../../../../core/theme/joyn_colors.dart';
import '../../../../core/theme/joyn_typography.dart';

enum ExtraTaxReportType {
  gstTransaction,
  gstConsolidated,
  gstRateBreakup,
  sacReport,
  form27Eq,
  tcsReceivable,
  tdsPayable,
  tdsReceivable,
}

class ExtraGstTaxReportScreen extends StatefulWidget {
  final ExtraTaxReportType reportType;

  const ExtraGstTaxReportScreen({super.key, required this.reportType});

  @override
  State<ExtraGstTaxReportScreen> createState() => _ExtraGstTaxReportScreenState();
}

class _ExtraGstTaxReportScreenState extends State<ExtraGstTaxReportScreen> {
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month >= 4 ? 4 : 1, 1);
  DateTime _endDate = DateTime.now();

  String _businessGstin = '';
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _rateSummary = [];
  List<Map<String, dynamic>> _sacSummary = [];
  List<Map<String, dynamic>> _tdsTcsEntries = [];

  final _currencyFmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

  String get _title {
    switch (widget.reportType) {
      case ExtraTaxReportType.gstTransaction:
        return 'GST Transaction Report';
      case ExtraTaxReportType.gstConsolidated:
        return 'GST Report';
      case ExtraTaxReportType.gstRateBreakup:
        return 'GST Rate Report';
      case ExtraTaxReportType.sacReport:
        return 'SAC Report';
      case ExtraTaxReportType.form27Eq:
        return 'Form No. 27EQ (TCS)';
      case ExtraTaxReportType.tcsReceivable:
        return 'TCS Receivable';
      case ExtraTaxReportType.tdsPayable:
        return 'TDS Payable';
      case ExtraTaxReportType.tdsReceivable:
        return 'TDS Receivable';
    }
  }

  bool get _isTdsTcs =>
      widget.reportType == ExtraTaxReportType.form27Eq ||
      widget.reportType == ExtraTaxReportType.tcsReceivable ||
      widget.reportType == ExtraTaxReportType.tdsPayable ||
      widget.reportType == ExtraTaxReportType.tdsReceivable;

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
      final res = _isTdsTcs
          ? await ApiService.getTdsTcsReport(startDate: startStr, endDate: endStr)
          : await ApiService.getGstTransactionsReport(startDate: startStr, endDate: endStr);

      if (!mounted) return;
      if (res['success'] == true) {
        setState(() {
          _businessGstin = res['businessGstin']?.toString() ?? '';
          _summary = Map<String, dynamic>.from(res['summary'] ?? {});
          _transactions = List<Map<String, dynamic>>.from(res['transactions'] ?? []);
          _rateSummary = List<Map<String, dynamic>>.from(res['rateSummary'] ?? []);
          _sacSummary = List<Map<String, dynamic>>.from(res['sacSummary'] ?? []);
          _tdsTcsEntries = List<Map<String, dynamic>>.from(res['entries'] ?? []);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['message']?.toString() ?? 'Failed to load tax report.';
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
    if (widget.reportType == ExtraTaxReportType.gstRateBreakup) {
      return (
        headers: ['GST Slab', 'Lines', 'CGST', 'SGST', 'IGST', 'Output Tax', 'Input Tax'],
        rows: _rateSummary
            .map((r) => [
                  '${r['label'] ?? ''}',
                  '${r['count'] ?? 0}',
                  _currencyFmt.format(_num(r['cgst'])),
                  _currencyFmt.format(_num(r['sgst'])),
                  _currencyFmt.format(_num(r['igst'])),
                  _currencyFmt.format(_num(r['outputTax'])),
                  _currencyFmt.format(_num(r['inputTax'])),
                ])
            .toList(),
        summary: {
          if (_businessGstin.isNotEmpty) 'GSTIN': _businessGstin,
          'Output GST': _currencyFmt.format(_num(_summary['outputTax'])),
          'Input GST': _currencyFmt.format(_num(_summary['inputTax'])),
        },
      );
    }
    if (widget.reportType == ExtraTaxReportType.sacReport) {
      return (
        headers: ['SAC Code', 'Description', 'Taxable Value', 'CGST', 'SGST', 'IGST', 'Total Value'],
        rows: _sacSummary
            .map((s) => [
                  '${s['sacCode'] ?? ''}',
                  '${s['description'] ?? ''}',
                  _currencyFmt.format(_num(s['taxableValue'])),
                  _currencyFmt.format(_num(s['cgst'])),
                  _currencyFmt.format(_num(s['sgst'])),
                  _currencyFmt.format(_num(s['igst'])),
                  _currencyFmt.format(_num(s['totalValue'])),
                ])
            .toList(),
        summary: {if (_businessGstin.isNotEmpty) 'GSTIN': _businessGstin, 'SAC Entries': '${_sacSummary.length}'},
      );
    }
    if (_isTdsTcs) {
      return (
        headers: ['Doc No', 'Date', 'Party Name', 'Party GSTIN', 'Section', 'Gross Amount', 'TDS', 'TCS'],
        rows: _tdsTcsEntries
            .map((e) => [
                  '${e['docNo'] ?? ''}',
                  '${e['date'] ?? ''}',
                  '${e['partyName'] ?? ''}',
                  '${e['partyGstin'] ?? '-'}',
                  '${e['section'] ?? '-'}',
                  _currencyFmt.format(_num(e['grossAmount'])),
                  _currencyFmt.format(_num(e['tdsAmount'])),
                  _currencyFmt.format(_num(e['tcsAmount'])),
                ])
            .toList(),
        summary: {
          if (_businessGstin.isNotEmpty) 'GSTIN': _businessGstin,
          'TCS Collected': _currencyFmt.format(_num(_summary['totalTcsCollected'])),
          'TDS Payable': _currencyFmt.format(_num(_summary['totalTdsPayable'])),
        },
      );
    }
    return (
      headers: ['Date', 'Type', 'Doc No', 'Party Name', 'Party GSTIN', 'Taxable', 'CGST', 'SGST', 'IGST', 'Total'],
      rows: _transactions
          .map((t) => [
                '${t['date'] ?? ''}',
                '${t['type'] ?? ''}',
                '${t['docNo'] ?? ''}',
                '${t['partyName'] ?? ''}',
                '${t['partyGstin'] ?? '-'}',
                _currencyFmt.format(_num(t['taxableValue'])),
                _currencyFmt.format(_num(t['cgst'])),
                _currencyFmt.format(_num(t['sgst'])),
                _currencyFmt.format(_num(t['igst'])),
                _currencyFmt.format(_num(t['invoiceTotal'])),
              ])
          .toList(),
      summary: {
        if (_businessGstin.isNotEmpty) 'GSTIN': _businessGstin,
        'Output GST': _currencyFmt.format(_num(_summary['outputTax'])),
        'Input GST': _currencyFmt.format(_num(_summary['inputTax'])),
        'Net Payable': _currencyFmt.format(_num(_summary['netGstPayable'])),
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
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      hintText: 'Search invoice, party, GSTIN, SAC...',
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

  Widget _summaryCard(List<MapEntry<String, String>> items) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: JoynColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JoynColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_businessGstin.isNotEmpty) ...[
            Text('GSTIN: $_businessGstin',
                style: JoynTypography.caption.copyWith(color: JoynColors.primary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
          ],
          Wrap(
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
        ],
      ),
    );
  }

  Widget _rowCard(String title, String sub, String rightTop, String rightBottom) {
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
              Text(rightTop, style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(rightBottom, style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (widget.reportType == ExtraTaxReportType.gstRateBreakup) {
      if (_rateSummary.isEmpty) {
        return ListView(children: const [SizedBox(height: 80), Center(child: Text('No GST rate slabs found.'))]);
      }
      return ListView(
        children: [
          _summaryCard([
            MapEntry('Output GST', _currencyFmt.format(_num(_summary['outputTax']))),
            MapEntry('Input GST', _currencyFmt.format(_num(_summary['inputTax']))),
            MapEntry('Net Payable', _currencyFmt.format(_num(_summary['netGstPayable']))),
          ]),
          ..._rateSummary.map((r) => _rowCard(
                '${r['label']} (${r['count']} lines)',
                'CGST: ${_currencyFmt.format(_num(r['cgst']))} • SGST: ${_currencyFmt.format(_num(r['sgst']))} • IGST: ${_currencyFmt.format(_num(r['igst']))}',
                _currencyFmt.format(_num(r['outputTax'])),
                'Input: ${_currencyFmt.format(_num(r['inputTax']))}',
              )),
        ],
      );
    }

    if (widget.reportType == ExtraTaxReportType.sacReport) {
      final rows = _sacSummary.where((s) {
        if (_searchQuery.isEmpty) return true;
        return (s['sacCode']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
            (s['description']?.toString().toLowerCase() ?? '').contains(_searchQuery);
      }).toList();
      if (rows.isEmpty) {
        return ListView(children: const [SizedBox(height: 80), Center(child: Text('No SAC (99xxxx) service items found.'))]);
      }
      return ListView(
        children: rows
            .map((s) => _rowCard(
                  'SAC ${s['sacCode']} — ${s['description']}',
                  'Taxable: ${_currencyFmt.format(_num(s['taxableValue']))} • CGST: ${_currencyFmt.format(_num(s['cgst']))} • SGST: ${_currencyFmt.format(_num(s['sgst']))}',
                  _currencyFmt.format(_num(s['totalValue'])),
                  'GST ${_num(s['taxRate'])}%: ${_currencyFmt.format(_num(s['totalTax']))}',
                ))
            .toList(),
      );
    }

    if (_isTdsTcs) {
      final isSaleSide = widget.reportType == ExtraTaxReportType.form27Eq ||
          widget.reportType == ExtraTaxReportType.tdsReceivable;
      final rows = _tdsTcsEntries.where((e) {
        if (isSaleSide && e['category'] != 'Sale') return false;
        if (!isSaleSide && e['category'] != 'Purchase') return false;
        if (_searchQuery.isEmpty) return true;
        return (e['partyName']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
            (e['docNo']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
            (e['partyGstin']?.toString().toLowerCase() ?? '').contains(_searchQuery);
      }).toList();

      return ListView(
        children: [
          _summaryCard([
            MapEntry('TCS Collected (27EQ)', _currencyFmt.format(_num(_summary['totalTcsCollected']))),
            MapEntry('TCS Receivable', _currencyFmt.format(_num(_summary['totalTcsReceivable']))),
            MapEntry('TDS Payable', _currencyFmt.format(_num(_summary['totalTdsPayable']))),
            MapEntry('TDS Receivable', _currencyFmt.format(_num(_summary['totalTdsReceivable']))),
          ]),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No transactions in this period.')),
            )
          else
            ...rows.map((e) {
              final taxAmt = (widget.reportType == ExtraTaxReportType.form27Eq ||
                      widget.reportType == ExtraTaxReportType.tcsReceivable)
                  ? _num(e['tcsAmount'])
                  : _num(e['tdsAmount']);
              return _rowCard(
                '${e['docNo']} • ${e['partyName']}',
                '${e['date']} • Sec: ${e['section']} • GSTIN: ${(e['partyGstin']?.toString().isNotEmpty == true) ? e['partyGstin'] : 'N/A'}',
                _currencyFmt.format(taxAmt),
                'Gross: ${_currencyFmt.format(_num(e['grossAmount']))}',
              );
            }),
        ],
      );
    }

    // GST Transaction & Consolidated GST Report
    final txns = _transactions.where((t) {
      if (_searchQuery.isEmpty) return true;
      return (t['partyName']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
          (t['docNo']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
          (t['partyGstin']?.toString().toLowerCase() ?? '').contains(_searchQuery);
    }).toList();

    return ListView(
      children: [
        _summaryCard([
          MapEntry('Taxable Sales', _currencyFmt.format(_num(_summary['totalTaxableSales']))),
          MapEntry('Output GST', _currencyFmt.format(_num(_summary['outputTax']))),
          MapEntry('Taxable Purchases', _currencyFmt.format(_num(_summary['totalTaxablePurchases']))),
          MapEntry('Input GST', _currencyFmt.format(_num(_summary['inputTax']))),
          MapEntry('Net GST Payable', _currencyFmt.format(_num(_summary['netGstPayable']))),
        ]),
        if (txns.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('No GST transactions found in this period.')),
          )
        else
          ...txns.map((t) => _rowCard(
                '${t['docNo']} (${t['type']}) — ${t['partyName']}',
                '${t['date']} • Taxable: ${_currencyFmt.format(_num(t['taxableValue']))} • CGST: ${_currencyFmt.format(_num(t['cgst']))} • SGST: ${_currencyFmt.format(_num(t['sgst']))} • IGST: ${_currencyFmt.format(_num(t['igst']))}',
                _currencyFmt.format(_num(t['invoiceTotal'])),
                'GST: ${_currencyFmt.format(_num(t['totalTax']))}',
              )),
      ],
    );
  }
}
