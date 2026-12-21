import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/report_export_service.dart';
import '../../../../core/theme/joyn_colors.dart';
import '../../../../core/theme/joyn_typography.dart';

enum OrderReportType {
  orderTransactions,
  orderItems,
}

class OrderSummaryReportScreen extends StatefulWidget {
  final OrderReportType reportType;

  const OrderSummaryReportScreen({super.key, required this.reportType});

  @override
  State<OrderSummaryReportScreen> createState() => _OrderSummaryReportScreenState();
}

class _OrderSummaryReportScreenState extends State<OrderSummaryReportScreen> {
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _typeFilter = 'All';
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month >= 4 ? 4 : 1, 1);
  DateTime _endDate = DateTime.now();

  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _orderItems = [];

  final _currencyFmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

  String get _title => widget.reportType == OrderReportType.orderTransactions
      ? 'Order Transaction Report'
      : 'Order Item Report';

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
      final res = await ApiService.getOrdersSummaryReport(startDate: startStr, endDate: endStr);
      if (!mounted) return;
      if (res['success'] == true) {
        setState(() {
          _summary = Map<String, dynamic>.from(res['summary'] ?? {});
          _orders = List<Map<String, dynamic>>.from(res['orders'] ?? []);
          _orderItems = List<Map<String, dynamic>>.from(res['orderItems'] ?? []);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['message']?.toString() ?? 'Failed to load order report.';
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
    if (widget.reportType == OrderReportType.orderItems) {
      return (
        headers: ['Item Name', 'Sale Qty', 'Sale Value', 'Purchase Qty', 'Purchase Value'],
        rows: _orderItems
            .map((i) => [
                  '${i['itemName'] ?? ''}',
                  '${_num(i['saleQty']).toInt()}',
                  _currencyFmt.format(_num(i['saleValue'])),
                  '${_num(i['purchaseQty']).toInt()}',
                  _currencyFmt.format(_num(i['purchaseValue'])),
                ])
            .toList(),
        summary: {
          'Total Sale Value': _currencyFmt.format(_num(_summary['totalSaleValue'])),
          'Total Purchase Value': _currencyFmt.format(_num(_summary['totalPurchaseValue'])),
        },
      );
    }
    return (
      headers: ['Date', 'Type', 'Order No', 'Party Name', 'Items', 'Total Amount', 'Balance', 'Status'],
      rows: _orders
          .map((o) => [
                '${o['date'] ?? ''}',
                '${o['orderType'] ?? ''}',
                '${o['orderNo'] ?? ''}',
                '${o['partyName'] ?? ''}',
                '${o['itemCount'] ?? 0}',
                _currencyFmt.format(_num(o['totalAmount'])),
                _currencyFmt.format(_num(o['balanceAmount'])),
                '${o['status'] ?? ''}',
              ])
          .toList(),
      summary: {
        'Sale Orders': '${_summary['saleOrdersCount'] ?? 0}',
        'Purchase Orders': '${_summary['purchaseOrdersCount'] ?? 0}',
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
                          hintText: 'Search order no, party, item...',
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
                if (widget.reportType == OrderReportType.orderTransactions) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: ['All', 'Sale', 'Purchase'].map((t) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(t),
                          selected: _typeFilter == t,
                          onSelected: (_) => setState(() => _typeFilter = t),
                        ),
                      );
                    }).toList(),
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
    if (widget.reportType == OrderReportType.orderItems) {
      final rows = _orderItems.where((i) {
        if (_searchQuery.isEmpty) return true;
        return (i['itemName']?.toString().toLowerCase() ?? '').contains(_searchQuery);
      }).toList();

      return ListView(
        children: [
          _summaryBox([
            MapEntry('Total Sale Value', _currencyFmt.format(_num(_summary['totalSaleValue']))),
            MapEntry('Total Purchase Value', _currencyFmt.format(_num(_summary['totalPurchaseValue']))),
            MapEntry('Unique Items', '${rows.length}'),
          ]),
          if (rows.isEmpty)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No ordered items found.')))
          else
            ...rows.map((i) => _card(
                  i['itemName'] ?? '',
                  'Sale Qty: ${_num(i['saleQty']).toInt()} • Purchase Qty: ${_num(i['purchaseQty']).toInt()}',
                  _currencyFmt.format(_num(i['saleValue'])),
                  'Pur: ${_currencyFmt.format(_num(i['purchaseValue']))}',
                )),
        ],
      );
    }

    final rows = _orders.where((o) {
      if (_typeFilter != 'All' && o['orderType'] != _typeFilter) return false;
      if (_searchQuery.isEmpty) return true;
      return (o['partyName']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
          (o['orderNo']?.toString().toLowerCase() ?? '').contains(_searchQuery);
    }).toList();

    return ListView(
      children: [
        _summaryBox([
          MapEntry('Sale Orders', '${_summary['saleOrdersCount'] ?? 0} (${_currencyFmt.format(_num(_summary['totalSaleValue']))})'),
          MapEntry('Purchase Orders', '${_summary['purchaseOrdersCount'] ?? 0} (${_currencyFmt.format(_num(_summary['totalPurchaseValue']))})'),
        ]),
        if (rows.isEmpty)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No orders found in this period.')))
        else
          ...rows.map((o) => _card(
                '${o['orderNo']} (${o['orderType']}) — ${o['partyName']}',
                '${o['date']} • ${o['itemCount']} items • Status: ${o['status']}',
                _currencyFmt.format(_num(o['totalAmount'])),
                'Bal: ${_currencyFmt.format(_num(o['balanceAmount']))}',
              )),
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
                  width: 155,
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

  Widget _card(String title, String sub, String rightTop, String rightBottom) {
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
}
