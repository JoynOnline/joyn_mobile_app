// lib/features/transactions/presentation/transaction_details_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/transaction_models.dart';
import '../providers/transaction_providers.dart';
import '../services/transaction_receipt_pdf.dart';
import 'widgets/txn_blocks.dart';
import 'widgets/txn_style.dart';

class TransactionDetailsScreen extends ConsumerWidget {
  final String type;
  final String id;
  final String? businessId;

  const TransactionDetailsScreen({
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
      backgroundColor: TxnColors.pageBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TxnTopBar(
              title: 'Transaction Details',
              onBack: () => Navigator.of(context).maybePop(),
              trailing: detail.hasValue
                  ? PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz_rounded, color: TxnColors.text),
                      onSelected: (v) {
                        if (v == 'copy') {
                          Clipboard.setData(ClipboardData(text: detail.value!.summary.displayReference));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Reference copied')),
                          );
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'copy', child: Text('Copy reference ID')),
                      ],
                    )
                  : null,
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
                data: (d) => _DetailBody(detail: d),
              ),
            ),
            if (detail.hasValue) _BottomActions(detail: detail.value!, ref: _ref),
          ],
        ),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  final TransactionDetail detail;
  const _DetailBody({required this.detail});

  @override
  Widget build(BuildContext context) {
    final s = detail.summary;
    final kind = s.kind;
    final style = TxnKindStyle.of(kind);
    final isInvoice = kind == TransactionKind.sale || kind == TransactionKind.purchase;
    final party = detail.party;
    final biz = detail.business;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        // Hero
        TxnCard(
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: style.soft, borderRadius: BorderRadius.circular(18)),
                child: Icon(style.icon, color: style.color, size: 26),
              ),
              const SizedBox(height: 12),
              Text(detail.typeLabel, style: txnText(size: 15, weight: FontWeight.w800, color: TxnColors.textMuted)),
              const SizedBox(height: 2),
              Text(s.displayReference, style: txnText(size: 18, weight: FontWeight.w800)),
              const SizedBox(height: 14),
              Text(
                '${kind.isIncoming ? '+' : '-'} ${TxnFmt.money(s.amount)}',
                style: txnText(
                  size: 28,
                  weight: FontWeight.w800,
                  color: kind.isIncoming ? TxnColors.incoming : TxnColors.outgoing,
                ),
              ),
              const SizedBox(height: 10),
              TxnStatusChip(status: s.paymentStatus),
              const SizedBox(height: 10),
              Text(
                'Created on ${TxnFmt.dateTime(s.createdAt ?? s.date)}',
                style: txnText(size: 12, weight: FontWeight.w500, color: TxnColors.textMuted),
              ),
            ],
          ),
        ),

        if (party.name.isNotEmpty || party.phone.isNotEmpty || party.email.isNotEmpty || party.address.isNotEmpty) ...[
          const TxnSectionTitle('Party Details'),
          TxnCard(
            child: Column(
              children: [
                TxnInfoRow(icon: Icons.person_outline_rounded, title: party.name.isEmpty ? 'Party' : party.name),
                if (party.phone.isNotEmpty) TxnInfoRow(icon: Icons.call_outlined, title: party.phone),
                if (party.email.isNotEmpty) TxnInfoRow(icon: Icons.mail_outline_rounded, title: party.email),
                if (party.address.isNotEmpty) TxnInfoRow(icon: Icons.location_on_outlined, title: party.address),
                if (party.gstin.isNotEmpty) TxnInfoRow(icon: Icons.receipt_outlined, title: 'GSTIN ${party.gstin}'),
              ],
            ),
          ),
        ],

        if (biz != null) ...[
          const TxnSectionTitle('Business Details'),
          TxnCard(
            child: Column(
              children: [
                TxnBusinessHeader(biz: biz),
                if (biz.address.isNotEmpty) TxnInfoRow(icon: Icons.storefront_outlined, title: biz.address),
                if (biz.gstin.isNotEmpty) TxnInfoRow(icon: Icons.receipt_outlined, title: 'GSTIN ${biz.gstin}'),
              ],
            ),
          ),
        ],

        if (isInvoice && detail.items.isNotEmpty) ...[
          const TxnSectionTitle('Items'),
          TxnCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < detail.items.length; i++) ...[
                  TxnItemRow(item: detail.items[i]),
                  if (i < detail.items.length - 1)
                    const Divider(height: 1, color: TxnColors.border, indent: 14, endIndent: 14),
                ],
              ],
            ),
          ),
        ],

        const TxnSectionTitle('Financial Information'),
        TxnCard(
          child: Column(
            children: [
              if (isInvoice) ...[
                TxnAmountRow('Items subtotal', detail.financials.itemsSubtotal),
                if (detail.financials.discountTotal > 0)
                  TxnAmountRow('Discount', -detail.financials.discountTotal),
                if (detail.financials.taxTotal > 0) TxnAmountRow('GST / Tax', detail.financials.taxTotal),
                const Divider(height: 22, color: TxnColors.border),
              ],
              TxnAmountRow('Total amount', detail.financials.total, bold: true),
              if (isInvoice) ...[
                TxnAmountRow('Paid', detail.financials.paid),
                TxnAmountRow(
                  'Outstanding',
                  detail.financials.outstanding,
                  highlight: detail.financials.outstanding > 0,
                ),
              ],
            ],
          ),
        ),

        const TxnSectionTitle('Payment Information'),
        TxnCard(
          child: Column(
            children: [
              TxnKeyValue('Payment mode', s.paymentMode.isEmpty ? '-' : s.paymentMode),
              if (detail.paymentType != null && detail.paymentType!.isNotEmpty)
                TxnKeyValue('Payment type', detail.paymentType!),
              TxnKeyValue('Payment status', s.paymentStatus.label),
              TxnKeyValue('Date', TxnFmt.day(s.date)),
              if (detail.paymentReference != null) TxnKeyValue('Payment reference', detail.paymentReference!),
              if (kind.isPayment)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Not linked to an invoice in the records.',
                      style: TextStyle(fontSize: 11.5, color: TxnColors.textMuted),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BottomActions extends StatelessWidget {
  final TransactionDetail detail;
  final TxnRef ref;
  const _BottomActions({required this.detail, required this.ref});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: TxnColors.card,
        border: Border(top: BorderSide(color: TxnColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: TxnColors.accent,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () {
                final path = Uri(
                  path: '/transaction-receipt/${ref.type}/${ref.id}',
                  queryParameters: ref.businessId == null ? null : {'businessId': ref.businessId!},
                ).toString();
                context.push(path);
              },
              icon: const Icon(Icons.receipt_long_rounded, size: 18),
              label: Text('View Receipt', style: txnText(size: 14.5, weight: FontWeight.w800, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 50),
              side: const BorderSide(color: TxnColors.border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              foregroundColor: TxnColors.text,
            ),
            onPressed: () async {
              try {
                await TransactionReceiptPdf.share(detail);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not share this transaction.')),
                  );
                }
              }
            },
            icon: const Icon(Icons.ios_share_rounded, size: 18),
            label: Text('Share', style: txnText(size: 14, weight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

