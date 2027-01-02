// lib/features/transactions/presentation/transaction_receipt_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/transaction_models.dart';
import '../providers/transaction_providers.dart';
import '../services/transaction_receipt_pdf.dart';
import 'widgets/txn_blocks.dart';
import 'widgets/txn_style.dart';

class TransactionReceiptScreen extends ConsumerWidget {
  final String type;
  final String id;
  final String? businessId;

  const TransactionReceiptScreen({
    super.key,
    required this.type,
    required this.id,
    this.businessId,
  });

  TxnRef get _ref => (type: type, id: id, businessId: businessId);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(transactionDetailProvider(_ref));

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TxnTopBar(
              title: 'Transaction Receipt',
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: detail.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: TxnColors.accent),
                ),
                error: (e, _) => TxnErrorState(
                  message: '$e',
                  onRetry: () => ref.invalidate(transactionDetailProvider(_ref)),
                ),
                data: (d) => _ReceiptBody(detail: d),
              ),
            ),
            if (detail.hasValue) _ReceiptActions(detail: detail.value!),
          ],
        ),
      ),
    );
  }
}

class _Headline {
  final String title;
  final IconData icon;
  final Color color;
  const _Headline(this.title, this.icon, this.color);

  /// The success tick appears only when money has actually settled.
  static _Headline of(TransactionDetail d) {
    final kind = d.summary.kind;
    final status = d.summary.paymentStatus;
    switch (status) {
      case TxnPaymentStatus.paid:
        return kind == TransactionKind.purchase
            ? const _Headline('Purchase Settled', Icons.check_circle_rounded, TxnColors.paid)
            : const _Headline('Sale Completed', Icons.check_circle_rounded, TxnColors.paid);
      case TxnPaymentStatus.completed:
        return kind == TransactionKind.paymentOut
            ? const _Headline('Payment Made', Icons.check_circle_rounded, TxnColors.paid)
            : const _Headline('Payment Received', Icons.check_circle_rounded, TxnColors.paid);
      case TxnPaymentStatus.partial:
        return const _Headline('Partially Paid', Icons.timelapse_rounded, TxnColors.partial);
      case TxnPaymentStatus.unpaid:
        return kind == TransactionKind.purchase
            ? const _Headline('Payment Due', Icons.schedule_rounded, TxnColors.unpaid)
            : const _Headline('Unpaid', Icons.schedule_rounded, TxnColors.unpaid);
      case TxnPaymentStatus.unknown:
        return const _Headline('Status not tracked', Icons.help_outline_rounded, TxnColors.neutral);
    }
  }
}

class _ReceiptBody extends StatelessWidget {
  final TransactionDetail detail;
  const _ReceiptBody({required this.detail});

  @override
  Widget build(BuildContext context) {
    final s = detail.summary;
    final kind = s.kind;
    final isInvoice = kind == TransactionKind.sale || kind == TransactionKind.purchase;
    final head = _Headline.of(detail);
    final when = s.createdAt ?? s.date;
    final f = detail.financials;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: head.color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(head.icon, color: head.color, size: 36),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            TxnFmt.money(s.amount),
            style: txnText(size: 30, weight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            head.title,
            style: txnText(size: 14.5, weight: FontWeight.w800, color: head.color),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            TxnFmt.dateTime(when),
            style: txnText(size: 12.5, weight: FontWeight.w500, color: TxnColors.textMuted),
          ),
        ),
        const SizedBox(height: 22),
        const _Dashed(),
        const SizedBox(height: 10),

        TxnSectionTitle('Transaction Details'),
        TxnCard(
          child: Column(
            children: [
              TxnKeyValue('Transaction type', detail.typeLabel),
              TxnKeyValue(
                isInvoice ? 'Invoice number' : 'Receipt number',
                s.displayReference,
              ),
              TxnKeyValue('Payment status', s.paymentStatus.label),
              TxnKeyValue('Total amount', TxnFmt.money(s.amount)),
            ],
          ),
        ),

        if (detail.party.name.isNotEmpty) ...[
          TxnSectionTitle('Party Details'),
          TxnCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(detail.party.name, style: txnText(size: 15, weight: FontWeight.w800)),
                if (detail.party.phone.isNotEmpty) TxnKeyValue('Phone', detail.party.phone),
                if (detail.party.email.isNotEmpty) TxnKeyValue('Email', detail.party.email),
                if (detail.party.address.isNotEmpty) TxnKeyValue('Address', detail.party.address),
                if (detail.party.gstin.isNotEmpty) TxnKeyValue('GSTIN', detail.party.gstin),
              ],
            ),
          ),
        ],

        if (detail.business != null) ...[
          TxnSectionTitle('Business Details'),
          TxnCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(detail.business!.name, style: txnText(size: 15, weight: FontWeight.w800)),
                if (detail.business!.address.isNotEmpty) TxnKeyValue('Address', detail.business!.address),
                if (detail.business!.gstin.isNotEmpty) TxnKeyValue('GSTIN', detail.business!.gstin),
                if (detail.business!.phone.isNotEmpty) TxnKeyValue('Phone', detail.business!.phone),
              ],
            ),
          ),
        ],

        TxnSectionTitle('Payment Details'),
        TxnCard(
          child: Column(
            children: [
              TxnKeyValue('Payment mode', s.paymentMode.isEmpty ? '-' : s.paymentMode),
              if (detail.paymentType != null && detail.paymentType!.isNotEmpty)
                TxnKeyValue('Payment type', detail.paymentType!),
              if (detail.paymentReference != null)
                TxnKeyValue('Payment reference', detail.paymentReference!),
              TxnKeyValue('Date', TxnFmt.day(s.date)),
            ],
          ),
        ),

        TxnSectionTitle('Financial Breakdown'),
        TxnCard(
          child: Column(
            children: [
              if (isInvoice) ...[
                TxnAmountRow('Items subtotal', f.itemsSubtotal),
                if (f.discountTotal > 0) TxnAmountRow('Discount', -f.discountTotal),
                if (f.taxTotal > 0) TxnAmountRow('GST / Tax', f.taxTotal),
                const Divider(height: 22, color: TxnColors.border),
              ],
              TxnAmountRow('Total', f.total, bold: true),
              if (isInvoice) ...[
                TxnAmountRow('Paid', f.paid),
                TxnAmountRow('Outstanding', f.outstanding, highlight: f.outstanding > 0),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Dashed extends StatelessWidget {
  const _Dashed();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) {
          final n = (c.maxWidth / 8).floor();
          return Row(
            children: List.generate(
              n,
              (i) => Expanded(
                child: Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  color: i.isEven ? TxnColors.border : Colors.transparent,
                ),
              ),
            ),
          );
        },
      );
}

class _ReceiptActions extends StatelessWidget {
  final TransactionDetail detail;
  const _ReceiptActions({required this.detail});

  Future<void> _run(BuildContext context, Future<void> Function() action, String failMsg) async {
    try {
      await action();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failMsg)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 14 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: TxnColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                side: const BorderSide(color: TxnColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                foregroundColor: TxnColors.text,
              ),
              onPressed: () => _run(
                context,
                () => TransactionReceiptPdf.share(detail),
                'Could not share the receipt.',
              ),
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: Text('Share', style: txnText(size: 14.5, weight: FontWeight.w700)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: TxnColors.accent,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => _run(
                context,
                () => TransactionReceiptPdf.download(detail),
                'Could not generate the PDF.',
              ),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text('Download PDF', style: txnText(size: 14.5, weight: FontWeight.w800, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}
