// lib/features/transactions/models/transaction_models.dart
//
// Typed models for the unified Transaction History API
// (GET /transactions/history and GET /transactions/:type/:id).

enum TransactionKind { sale, purchase, paymentIn, paymentOut }

extension TransactionKindX on TransactionKind {
  String get apiValue => switch (this) {
        TransactionKind.sale => 'sale',
        TransactionKind.purchase => 'purchase',
        TransactionKind.paymentIn => 'payment_in',
        TransactionKind.paymentOut => 'payment_out',
      };

  String get label => switch (this) {
        TransactionKind.sale => 'Sale',
        TransactionKind.purchase => 'Purchase',
        TransactionKind.paymentIn => 'Payment In',
        TransactionKind.paymentOut => 'Payment Out',
      };

  /// Money coming in (sale, payment in). Drives the +/- sign and colour.
  bool get isIncoming =>
      this == TransactionKind.sale || this == TransactionKind.paymentIn;

  bool get isPayment =>
      this == TransactionKind.paymentIn || this == TransactionKind.paymentOut;

  static TransactionKind? parse(String? raw) {
    if (raw == null) return null;
    final v = raw.trim().toLowerCase().replaceAll('-', '_');
    for (final k in TransactionKind.values) {
      if (k.apiValue == v) return k;
    }
    return null;
  }
}

enum TxnPaymentStatus { paid, partial, unpaid, completed, unknown }

extension TxnPaymentStatusX on TxnPaymentStatus {
  String get label => switch (this) {
        TxnPaymentStatus.paid => 'Paid',
        TxnPaymentStatus.partial => 'Partially Paid',
        TxnPaymentStatus.unpaid => 'Unpaid',
        TxnPaymentStatus.completed => 'Completed',
        TxnPaymentStatus.unknown => 'Unknown',
      };

  /// True only when money has actually been settled. Used to decide whether
  /// a receipt may show a success state.
  bool get isSettled =>
      this == TxnPaymentStatus.paid || this == TxnPaymentStatus.completed;

  static TxnPaymentStatus parse(String? raw) {
    switch (raw) {
      case 'paid':
        return TxnPaymentStatus.paid;
      case 'partial':
        return TxnPaymentStatus.partial;
      case 'unpaid':
        return TxnPaymentStatus.unpaid;
      case 'completed':
        return TxnPaymentStatus.completed;
      default:
        return TxnPaymentStatus.unknown;
    }
  }
}

double _num(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? 0}') ?? 0;
}

/// Parses "yyyy-MM-dd" as a local date (no timezone shift).
DateTime _parseDay(dynamic v) {
  final parsed = DateTime.tryParse('${v ?? ''}');
  return parsed == null
      ? DateTime.fromMillisecondsSinceEpoch(0)
      : DateTime(parsed.year, parsed.month, parsed.day);
}

class TransactionListItem {
  final String id;
  final TransactionKind kind;
  final String reference;
  final DateTime date;
  final DateTime? createdAt;
  final String partyId;
  final String partyName;
  final String partyPhone;
  final double amount;
  final double paidAmount;
  final double outstandingAmount;
  final TxnPaymentStatus paymentStatus;
  final String paymentMode;

  const TransactionListItem({
    required this.id,
    required this.kind,
    required this.reference,
    required this.date,
    required this.createdAt,
    required this.partyId,
    required this.partyName,
    required this.partyPhone,
    required this.amount,
    required this.paidAmount,
    required this.outstandingAmount,
    required this.paymentStatus,
    required this.paymentMode,
  });

  factory TransactionListItem.fromJson(Map<String, dynamic> j) {
    final kind = TransactionKindX.parse(j['type']?.toString()) ??
        TransactionKind.sale;
    return TransactionListItem(
      id: '${j['id'] ?? ''}',
      kind: kind,
      reference: '${j['reference'] ?? ''}',
      date: _parseDay(j['date']),
      createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}')?.toLocal(),
      partyId: '${j['partyId'] ?? ''}',
      partyName: '${j['partyName'] ?? ''}',
      partyPhone: '${j['partyPhone'] ?? ''}',
      amount: _num(j['amount']),
      paidAmount: _num(j['paidAmount']),
      outstandingAmount: _num(j['outstandingAmount']),
      paymentStatus: TxnPaymentStatusX.parse(j['paymentStatus']?.toString()),
      paymentMode: '${j['paymentMode'] ?? ''}',
    );
  }

  /// Display title for the list row, e.g. "INV-1021" or "Receipt #501".
  String get displayReference => switch (kind) {
        TransactionKind.sale => 'INV-$reference',
        TransactionKind.purchase => 'PUR-$reference',
        TransactionKind.paymentIn => 'PIN-$reference',
        TransactionKind.paymentOut => 'POU-$reference',
      };
}

class TransactionPage {
  final List<TransactionListItem> items;
  final int page;
  final int total;
  final int totalPages;
  final bool hasMore;

  const TransactionPage({
    required this.items,
    required this.page,
    required this.total,
    required this.totalPages,
    required this.hasMore,
  });

  factory TransactionPage.fromJson(Map<String, dynamic> j) {
    final list = (j['transactions'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => TransactionListItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final p = (j['pagination'] as Map?) ?? const {};
    return TransactionPage(
      items: list,
      page: (p['page'] as num?)?.toInt() ?? 1,
      total: (p['total'] as num?)?.toInt() ?? list.length,
      totalPages: (p['totalPages'] as num?)?.toInt() ?? 1,
      hasMore: p['hasMore'] == true,
    );
  }
}

class TransactionItemLine {
  final String name;
  final String hsnSac;
  final String unit;
  final double qty;
  final double rate;
  final double discount;
  final double taxRate;
  final double taxAmount;
  final double lineTotal;

  const TransactionItemLine({
    required this.name,
    required this.hsnSac,
    required this.unit,
    required this.qty,
    required this.rate,
    required this.discount,
    required this.taxRate,
    required this.taxAmount,
    required this.lineTotal,
  });

  factory TransactionItemLine.fromJson(Map<String, dynamic> j) =>
      TransactionItemLine(
        name: '${j['name'] ?? 'Item'}',
        hsnSac: '${j['hsnSac'] ?? ''}',
        unit: '${j['unit'] ?? ''}',
        qty: _num(j['qty']),
        rate: _num(j['rate']),
        discount: _num(j['discount']),
        taxRate: _num(j['taxRate']),
        taxAmount: _num(j['taxAmount']),
        lineTotal: _num(j['lineTotal']),
      );
}

class TransactionParty {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String address;
  final String gstin;

  const TransactionParty({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.address,
    required this.gstin,
  });

  factory TransactionParty.fromJson(Map<String, dynamic> j) => TransactionParty(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        email: '${j['email'] ?? ''}',
        address: '${j['address'] ?? ''}',
        gstin: '${j['gstin'] ?? ''}',
      );
}

class TransactionBusiness {
  final String name;
  final String address;
  final String gstin;
  final String phone;
  final String email;
  final String logoUrl;
  final String bankName;
  final String accountNumber;
  final String ifscCode;
  final String upiId;

  const TransactionBusiness({
    required this.name,
    required this.address,
    required this.gstin,
    required this.phone,
    required this.email,
    required this.logoUrl,
    required this.bankName,
    required this.accountNumber,
    required this.ifscCode,
    required this.upiId,
  });

  factory TransactionBusiness.fromJson(Map<String, dynamic> j) =>
      TransactionBusiness(
        name: '${j['name'] ?? ''}',
        address: '${j['address'] ?? ''}',
        gstin: '${j['gstin'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        email: '${j['email'] ?? ''}',
        logoUrl: '${j['logoUrl'] ?? ''}',
        bankName: '${j['bankName'] ?? ''}',
        accountNumber: '${j['accountNumber'] ?? ''}',
        ifscCode: '${j['ifscCode'] ?? ''}',
        upiId: '${j['upiId'] ?? ''}',
      );
}

class TransactionFinancials {
  final double itemsSubtotal;
  final double discountTotal;
  final double taxTotal;
  final double total;
  final double paid;
  final double outstanding;

  const TransactionFinancials({
    required this.itemsSubtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.paid,
    required this.outstanding,
  });

  factory TransactionFinancials.fromJson(Map<String, dynamic> j) =>
      TransactionFinancials(
        itemsSubtotal: _num(j['itemsSubtotal']),
        discountTotal: _num(j['discountTotal']),
        taxTotal: _num(j['taxTotal']),
        total: _num(j['total']),
        paid: _num(j['paid']),
        outstanding: _num(j['outstanding']),
      );
}

class TransactionDetail {
  final TransactionListItem summary;
  final String typeLabel;
  final String? paymentType;
  final String? paymentReference;
  final String stateOfSupply;
  final String description;
  final TransactionParty party;
  final TransactionBusiness? business;
  final List<TransactionItemLine> items;
  final TransactionFinancials financials;

  const TransactionDetail({
    required this.summary,
    required this.typeLabel,
    required this.paymentType,
    required this.paymentReference,
    required this.stateOfSupply,
    required this.description,
    required this.party,
    required this.business,
    required this.items,
    required this.financials,
  });

  factory TransactionDetail.fromJson(Map<String, dynamic> j) {
    final t = Map<String, dynamic>.from(j['transaction'] as Map);
    final biz = t['business'];
    final party = Map<String, dynamic>.from((t['party'] as Map?) ?? const {});
    return TransactionDetail(
      summary: TransactionListItem.fromJson(t),
      typeLabel: '${t['typeLabel'] ?? ''}',
      paymentType: t['paymentType']?.toString(),
      paymentReference: t['paymentReference']?.toString(),
      stateOfSupply: '${t['stateOfSupply'] ?? ''}',
      description: '${t['description'] ?? ''}',
      party: TransactionParty.fromJson(party),
      business: biz is Map
          ? TransactionBusiness.fromJson(Map<String, dynamic>.from(biz))
          : null,
      items: (t['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => TransactionItemLine.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      financials: TransactionFinancials.fromJson(
        Map<String, dynamic>.from((t['financials'] as Map?) ?? const {}),
      ),
    );
  }
}
