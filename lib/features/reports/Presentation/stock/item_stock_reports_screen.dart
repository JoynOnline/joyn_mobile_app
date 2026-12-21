import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/report_export_service.dart';
import '../../../../core/theme/joyn_colors.dart';
import '../../../../core/theme/joyn_typography.dart';

enum ItemStockReportType {
  stockSummary,
  itemByParty,
  itemWiseProfitLoss,
  lowStockSummary,
  itemDetail,
  stockDetail,
  salePurchaseByCategory,
  stockSummaryByCategory,
  itemBatch,
  itemSerial,
  itemWiseDiscount,
}

class ItemStockReportScreen extends StatefulWidget {
  final ItemStockReportType reportType;

  const ItemStockReportScreen({super.key, required this.reportType});

  @override
  State<ItemStockReportScreen> createState() => _ItemStockReportScreenState();
}

class _ItemStockReportScreenState extends State<ItemStockReportScreen> {
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month >= 4 ? 4 : 1, 1);
  DateTime _endDate = DateTime.now();

  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _movements = [];
  List<Map<String, dynamic>> _itemByParty = [];

  final _currencyFmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

  String get _title {
    switch (widget.reportType) {
      case ItemStockReportType.stockSummary:
        return 'Stock Summary Report';
      case ItemStockReportType.itemByParty:
        return 'Item Report by Party';
      case ItemStockReportType.itemWiseProfitLoss:
        return 'Item Wise Profit & Loss';
      case ItemStockReportType.lowStockSummary:
        return 'Low Stock Summary';
      case ItemStockReportType.itemDetail:
        return 'Item Detail Report';
      case ItemStockReportType.stockDetail:
        return 'Stock Detail Report';
      case ItemStockReportType.salePurchaseByCategory:
        return 'Sale/Purchase By Category';
      case ItemStockReportType.stockSummaryByCategory:
        return 'Stock By Item Category';
      case ItemStockReportType.itemBatch:
        return 'Item Batch Report';
      case ItemStockReportType.itemSerial:
        return 'Item Serial Report';
      case ItemStockReportType.itemWiseDiscount:
        return 'Item Wise Discount';
    }
  }

  bool get _usesMovements =>
      widget.reportType == ItemStockReportType.itemByParty ||
      widget.reportType == ItemStockReportType.stockDetail ||
      widget.reportType == ItemStockReportType.itemBatch ||
      widget.reportType == ItemStockReportType.itemSerial;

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
      final res = _usesMovements
          ? await ApiService.getStockMovementsReport(startDate: startStr, endDate: endStr)
          : await ApiService.getStockSummaryReport(startDate: startStr, endDate: endStr);

      if (!mounted) return;
      if (res['success'] == true) {
        setState(() {
          _summary = Map<String, dynamic>.from(res['summary'] ?? {});
          _items = List<Map<String, dynamic>>.from(res['items'] ?? []);
          _categories = List<Map<String, dynamic>>.from(res['categories'] ?? []);
          _movements = List<Map<String, dynamic>>.from(res['movements'] ?? []);
          _itemByParty = List<Map<String, dynamic>>.from(res['itemByParty'] ?? []);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['message']?.toString() ?? 'Failed to load report from server.';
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

  String get _periodLabel =>
      '${DateFormat('dd MMM yy').format(_startDate)} - ${DateFormat('dd MMM yy').format(_endDate)}';

  ({List<String> headers, List<List<String>> rows, Map<String, String> summary}) _buildExportData() {
    switch (widget.reportType) {
      case ItemStockReportType.lowStockSummary:
        final low = _items.where((i) => i['isLowStock'] == true && _matchesItem(i)).toList();
        return (
          headers: ['Item Name', 'Category', 'Current Stock', 'Min Alert', 'Deficit', 'Status'],
          rows: low
              .map((i) => [
                    '${i['name'] ?? ''}',
                    '${i['category'] ?? ''}',
                    '${_num(i['stock']).toInt()} ${i['unit']}',
                    '${_num(i['minStockAlert']).toInt()}',
                    '${_num(i['deficitQty']).toInt()}',
                    _num(i['stock']) <= 0 ? 'OUT OF STOCK' : 'LOW STOCK',
                  ])
              .toList(),
          summary: {'Low Stock Items': '${low.length}'},
        );
      case ItemStockReportType.itemWiseProfitLoss:
        final rows = _items.where(_matchesItem).toList();
        return (
          headers: ['Item Name', 'Sold Qty', 'Sales Revenue', 'Gross Profit', 'Margin %'],
          rows: rows
              .map((i) => [
                    '${i['name'] ?? ''}',
                    '${_num(i['soldQty']).toInt()} ${i['unit']}',
                    _currencyFmt.format(_num(i['salesRevenue'])),
                    _currencyFmt.format(_num(i['grossProfit'])),
                    '${_num(i['profitMarginPercent']).toStringAsFixed(1)}%',
                  ])
              .toList(),
          summary: {
            'Sales Revenue': _currencyFmt.format(_num(_summary['totalSalesRevenue'])),
            'Gross Profit': _currencyFmt.format(_num(_summary['totalGrossProfit'])),
          },
        );
      case ItemStockReportType.itemWiseDiscount:
        final rows = _items.where(_matchesItem).toList();
        return (
          headers: ['Item Name', 'Sold Qty', 'Sales Revenue', 'Discount Given'],
          rows: rows
              .map((i) => [
                    '${i['name'] ?? ''}',
                    '${_num(i['soldQty']).toInt()}',
                    _currencyFmt.format(_num(i['salesRevenue'])),
                    _currencyFmt.format(_num(i['discountGiven'])),
                  ])
              .toList(),
          summary: {'Total Discount': _currencyFmt.format(_num(_summary['totalDiscountGiven']))},
        );
      case ItemStockReportType.salePurchaseByCategory:
      case ItemStockReportType.stockSummaryByCategory:
        return (
          headers: ['Category', 'Items', 'Stock Qty', 'Stock Value (Cost)', 'Sales Revenue', 'Purchase Cost'],
          rows: _categories
              .map((c) => [
                    '${c['category'] ?? ''}',
                    '${c['itemCount'] ?? 0}',
                    '${_num(c['totalStock']).toInt()}',
                    _currencyFmt.format(_num(c['stockValueAtCost'])),
                    _currencyFmt.format(_num(c['salesRevenue'])),
                    _currencyFmt.format(_num(c['purchaseCost'])),
                  ])
              .toList(),
          summary: {'Categories': '${_categories.length}'},
        );
      case ItemStockReportType.itemByParty:
        return (
          headers: ['Party Name', 'Item Name', 'Sale Qty', 'Sale Amount', 'Purchase Qty', 'Purchase Amount'],
          rows: _itemByParty
              .map((r) => [
                    '${r['partyName'] ?? ''}',
                    '${r['itemName'] ?? ''}',
                    '${_num(r['saleQty']).toInt()}',
                    _currencyFmt.format(_num(r['saleAmount'])),
                    '${_num(r['purchaseQty']).toInt()}',
                    _currencyFmt.format(_num(r['purchaseAmount'])),
                  ])
              .toList(),
          summary: {'Entries': '${_itemByParty.length}'},
        );
      case ItemStockReportType.stockDetail:
      case ItemStockReportType.itemBatch:
      case ItemStockReportType.itemSerial:
        return (
          headers: ['Date', 'Type', 'Order No', 'Party', 'Item', 'Batch/Serial', 'Qty', 'Total'],
          rows: _movements
              .map((m) => [
                    '${m['date'] ?? ''}',
                    '${m['type'] ?? ''}',
                    '${m['orderNo'] ?? ''}',
                    '${m['partyName'] ?? ''}',
                    '${m['itemName'] ?? ''}',
                    widget.reportType == ItemStockReportType.itemBatch
                        ? '${m['batchNo'] ?? '-'}'
                        : '${m['serialNo'] ?? '-'}',
                    '${m['type'] == 'Sale' ? '-' : '+'}${_num(m['qty']).toInt()}',
                    _currencyFmt.format(_num(m['lineTotal'])),
                  ])
              .toList(),
          summary: {'Movements': '${_movements.length}'},
        );
      case ItemStockReportType.itemDetail:
      case ItemStockReportType.stockSummary:
        final rows = _items.where(_matchesItem).toList();
        return (
          headers: ['Item Name', 'Category', 'HSN/SAC', 'Stock', 'Buy Price', 'Sell Price', 'Stock Value (Cost)'],
          rows: rows
              .map((i) => [
                    '${i['name'] ?? ''}',
                    '${i['category'] ?? ''}',
                    '${i['hsnSac'] ?? '-'}',
                    '${_num(i['stock']).toInt()} ${i['unit']}',
                    _currencyFmt.format(_num(i['purchasePrice'])),
                    _currencyFmt.format(_num(i['sellingPrice'])),
                    _currencyFmt.format(_num(i['stockValueAtCost'])),
                  ])
              .toList(),
          summary: {
            'Total Items': '${rows.length}',
            'Stock Value (Cost)': _currencyFmt.format(_num(_summary['totalStockValueAtCost'])),
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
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
            periodLabel: _periodLabel,
            summaryStats: exportData.summary,
            tableHeaders: exportData.headers,
            tableRows: exportData.rows,
          ),
          IconButton(
            icon: const Icon(Icons.date_range_rounded),
            tooltip: 'Filter Date Range',
            onPressed: _pickDateRange,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterHeader(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _buildErrorState()
                    : RefreshIndicator(
                        onRefresh: _loadData,
                        child: _buildReportBody(),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterHeader() {
    final rangeLabel = '${DateFormat('dd MMM yy').format(_startDate)} - ${DateFormat('dd MMM yy').format(_endDate)}';
    return Container(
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
                    hintText: 'Search item, party, category, SKU...',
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
                borderRadius: BorderRadius.circular(10),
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
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 48, color: JoynColors.error),
            const SizedBox(height: 12),
            Text(_error ?? 'Unable to load report', textAlign: TextAlign.center, style: JoynTypography.bodyMedium),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String msg) {
    return ListView(
      children: [
        const SizedBox(height: 80),
        Center(
          child: Column(
            children: [
              Icon(Icons.inventory_2_outlined, size: 52, color: JoynColors.secondaryText),
              const SizedBox(height: 12),
              Text(msg, style: JoynTypography.bodyMedium.copyWith(color: JoynColors.secondaryText)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryStrip(List<MapEntry<String, String>> metrics) {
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
        children: metrics
            .map((m) => SizedBox(
                  width: 145,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.key, style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText)),
                      const SizedBox(height: 2),
                      Text(m.value, style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }

  Widget _buildReportBody() {
    switch (widget.reportType) {
      case ItemStockReportType.lowStockSummary:
        final low = _items.where((i) => i['isLowStock'] == true && _matchesItem(i)).toList();
        if (low.isEmpty) return _buildEmptyState('No low stock items found.');
        return ListView(
          children: [
            _buildSummaryStrip([
              MapEntry('Low Stock Items', '${low.length}'),
              MapEntry('Out of Stock', '${low.where((i) => _num(i['stock']) <= 0).length}'),
            ]),
            ...low.map((i) => _itemCard(
                  i['name'] ?? '',
                  'Category: ${i['category']} • Min Alert: ${_num(i['minStockAlert']).toInt()} ${i['unit']}',
                  'Stock: ${_num(i['stock']).toInt()} ${i['unit']}',
                  'Deficit: ${_num(i['deficitQty']).toInt()} ${i['unit']}',
                  badgeColor: _num(i['stock']) <= 0 ? JoynColors.error : Colors.orange,
                  badgeText: _num(i['stock']) <= 0 ? 'OUT OF STOCK' : 'LOW STOCK',
                )),
          ],
        );

      case ItemStockReportType.itemWiseProfitLoss:
        final rows = _items.where(_matchesItem).toList();
        if (rows.isEmpty) return _buildEmptyState('No items found.');
        return ListView(
          children: [
            _buildSummaryStrip([
              MapEntry('Sales Revenue', _currencyFmt.format(_num(_summary['totalSalesRevenue']))),
              MapEntry('Gross Profit', _currencyFmt.format(_num(_summary['totalGrossProfit']))),
            ]),
            ...rows.map((i) {
              final gp = _num(i['grossProfit']);
              return _itemCard(
                i['name'] ?? '',
                'Sold: ${_num(i['soldQty']).toInt()} ${i['unit']} • Revenue: ${_currencyFmt.format(_num(i['salesRevenue']))}',
                _currencyFmt.format(gp),
                'Margin: ${_num(i['profitMarginPercent']).toStringAsFixed(1)}%',
                badgeColor: gp >= 0 ? JoynColors.success : JoynColors.error,
                badgeText: gp >= 0 ? 'PROFIT' : 'LOSS',
              );
            }),
          ],
        );

      case ItemStockReportType.itemWiseDiscount:
        final rows = _items.where((i) => _matchesItem(i)).toList()
          ..sort((a, b) => _num(b['discountGiven']).compareTo(_num(a['discountGiven'])));
        if (rows.isEmpty) return _buildEmptyState('No item discount records found.');
        return ListView(
          children: [
            _buildSummaryStrip([
              MapEntry('Total Discount Given', _currencyFmt.format(_num(_summary['totalDiscountGiven']))),
              MapEntry('Total Items', '${rows.length}'),
            ]),
            ...rows.map((i) => _itemCard(
                  i['name'] ?? '',
                  'Sold Qty: ${_num(i['soldQty']).toInt()} • Sales: ${_currencyFmt.format(_num(i['salesRevenue']))}',
                  _currencyFmt.format(_num(i['discountGiven'])),
                  'Discount',
                )),
          ],
        );

      case ItemStockReportType.salePurchaseByCategory:
      case ItemStockReportType.stockSummaryByCategory:
        final cats = _categories.where((c) {
          if (_searchQuery.isEmpty) return true;
          return (c['category']?.toString().toLowerCase() ?? '').contains(_searchQuery);
        }).toList();
        if (cats.isEmpty) return _buildEmptyState('No categories found.');
        return ListView(
          children: [
            _buildSummaryStrip([
              MapEntry('Categories', '${cats.length}'),
              MapEntry('Stock Value (Cost)', _currencyFmt.format(_num(_summary['totalStockValueAtCost']))),
              MapEntry('Stock Value (Sale)', _currencyFmt.format(_num(_summary['totalStockValueAtSale']))),
            ]),
            ...cats.map((c) => _itemCard(
                  c['category'] ?? 'Uncategorized',
                  widget.reportType == ItemStockReportType.salePurchaseByCategory
                      ? 'Sold: ${_num(c['soldQty']).toInt()} (${_currencyFmt.format(_num(c['salesRevenue']))}) • Purchased: ${_num(c['purchasedQty']).toInt()}'
                      : 'Items: ${c['itemCount']} • Stock Qty: ${_num(c['totalStock']).toInt()} • Low Stock: ${c['lowStockCount']}',
                  _currencyFmt.format(
                    widget.reportType == ItemStockReportType.salePurchaseByCategory
                        ? _num(c['salesRevenue'])
                        : _num(c['stockValueAtSale']),
                  ),
                  widget.reportType == ItemStockReportType.salePurchaseByCategory
                      ? 'Purchase: ${_currencyFmt.format(_num(c['purchaseCost']))}'
                      : 'Cost: ${_currencyFmt.format(_num(c['stockValueAtCost']))}',
                )),
          ],
        );

      case ItemStockReportType.itemByParty:
        final rows = _itemByParty.where((r) {
          if (_searchQuery.isEmpty) return true;
          return (r['partyName']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
              (r['itemName']?.toString().toLowerCase() ?? '').contains(_searchQuery);
        }).toList();
        if (rows.isEmpty) return _buildEmptyState('No party-wise item transactions found.');
        return ListView(
          children: rows
              .map((r) => _itemCard(
                    '${r['itemName']} — ${r['partyName']}',
                    'Sold: ${_num(r['saleQty']).toInt()} (${_currencyFmt.format(_num(r['saleAmount']))}) • Purchased: ${_num(r['purchaseQty']).toInt()}',
                    _currencyFmt.format(_num(r['saleAmount'])),
                    'Pur: ${_currencyFmt.format(_num(r['purchaseAmount']))}',
                  ))
              .toList(),
        );

      case ItemStockReportType.stockDetail:
      case ItemStockReportType.itemBatch:
      case ItemStockReportType.itemSerial:
        final rows = _movements.where((m) {
          if (_searchQuery.isEmpty) return true;
          return (m['itemName']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
              (m['partyName']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
              (m['batchNo']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
              (m['serialNo']?.toString().toLowerCase() ?? '').contains(_searchQuery);
        }).toList();
        if (rows.isEmpty) return _buildEmptyState('No stock movements recorded in this period.');
        return ListView(
          children: rows.map((m) {
            final isSale = m['type'] == 'Sale';
            final extra = widget.reportType == ItemStockReportType.itemBatch
                ? 'Batch: ${(m['batchNo']?.toString().isNotEmpty == true) ? m['batchNo'] : 'N/A'}'
                : widget.reportType == ItemStockReportType.itemSerial
                    ? 'Serial/Barcode: ${(m['serialNo']?.toString().isNotEmpty == true) ? m['serialNo'] : 'N/A'}'
                    : '${m['orderNo']} • ${m['date']}';
            return _itemCard(
              m['itemName'] ?? '',
              '${m['partyName']} • $extra',
              '${isSale ? '-' : '+'}${_num(m['qty']).toInt()} qty',
              _currencyFmt.format(_num(m['lineTotal'])),
              badgeColor: isSale ? JoynColors.error : JoynColors.success,
              badgeText: isSale ? 'OUT' : 'IN',
            );
          }).toList(),
        );

      case ItemStockReportType.itemDetail:
      case ItemStockReportType.stockSummary:
        final rows = _items.where(_matchesItem).toList();
        if (rows.isEmpty) return _buildEmptyState('No items found in inventory.');
        return ListView(
          children: [
            _buildSummaryStrip([
              MapEntry('Total Items', '${_summary['totalItems'] ?? rows.length}'),
              MapEntry('Total Stock Qty', '${_num(_summary['totalStockQty']).toInt()}'),
              MapEntry('Value (Cost)', _currencyFmt.format(_num(_summary['totalStockValueAtCost']))),
              MapEntry('Value (Sale)', _currencyFmt.format(_num(_summary['totalStockValueAtSale']))),
            ]),
            ...rows.map((i) {
              final subtitle = widget.reportType == ItemStockReportType.itemDetail
                  ? 'HSN: ${i['hsnSac'] ?? '-'} • SKU: ${i['sku'] ?? '-'} • Tax: ${_num(i['taxRatePercent'])}% • Loc: ${i['location'] ?? '-'}'
                  : 'Buy: ${_currencyFmt.format(_num(i['purchasePrice']))} • Sell: ${_currencyFmt.format(_num(i['sellingPrice']))} • Cat: ${i['category']}';
              return _itemCard(
                i['name'] ?? '',
                subtitle,
                '${_num(i['stock']).toInt()} ${i['unit']}',
                'Val: ${_currencyFmt.format(_num(i['stockValueAtCost']))}',
              );
            }),
          ],
        );
    }
  }

  bool _matchesItem(Map<String, dynamic> i) {
    if (_searchQuery.isEmpty) return true;
    return (i['name']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
        (i['category']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
        (i['sku']?.toString().toLowerCase() ?? '').contains(_searchQuery) ||
        (i['hsnSac']?.toString().toLowerCase() ?? '').contains(_searchQuery);
  }

  Widget _itemCard(
    String title,
    String subtitle,
    String trailingTop,
    String trailingBottom, {
    Color? badgeColor,
    String? badgeText,
  }) {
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
                Row(
                  children: [
                    Flexible(
                      child: Text(title, style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    if (badgeText != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: (badgeColor ?? JoynColors.primary).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badgeText,
                          style: JoynTypography.caption.copyWith(
                            color: badgeColor ?? JoynColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(subtitle, style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(trailingTop, style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(trailingBottom, style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText)),
            ],
          ),
        ],
      ),
    );
  }
}
