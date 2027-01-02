// lib/features/transactions/presentation/widgets/txn_blocks.dart
//
// Shared building blocks for the transaction details and receipt screens.

import 'package:flutter/material.dart';

import '../../models/transaction_models.dart';
import 'txn_style.dart';


class TxnTopBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final Widget? trailing;
  const TxnTopBar({super.key, required this.title, required this.onBack, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, color: TxnColors.text),
          ),
          Expanded(
            child: Text(title, textAlign: TextAlign.center, style: txnText(size: 17, weight: FontWeight.w800)),
          ),
          SizedBox(width: 48, child: trailing ?? const SizedBox.shrink()),
        ],
      ),
    );
  }
}

class TxnCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const TxnCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: TxnColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TxnColors.border),
        boxShadow: const [BoxShadow(color: TxnColors.shadow, blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: child,
    );
  }
}

class TxnSectionTitle extends StatelessWidget {
  final String text;
  const TxnSectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 0, 8),
        child: Text(text, style: txnText(size: 13, weight: FontWeight.w800, color: TxnColors.textMuted)),
      );
}

class TxnInfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  const TxnInfoRow({super.key, required this.icon, required this.title});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: TxnColors.textMuted),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: txnText(size: 13.5, weight: FontWeight.w600))),
          ],
        ),
      );
}

class TxnBusinessHeader extends StatelessWidget {
  final TransactionBusiness biz;
  const TxnBusinessHeader({super.key, required this.biz});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: TxnColors.pageBg, borderRadius: BorderRadius.circular(14)),
          child: biz.logoUrl.isNotEmpty
              ? Image.network(biz.logoUrl, fit: BoxFit.cover, errorBuilder: (_, _, _) => _fallback())
              : _fallback(),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(biz.name, style: txnText(size: 15, weight: FontWeight.w800))),
      ],
    );
  }

  Widget _fallback() => const Icon(Icons.storefront_outlined, color: TxnColors.accent);
}

class TxnItemRow extends StatelessWidget {
  final TransactionItemLine item;
  const TxnItemRow({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final qty = item.qty == item.qty.roundToDouble() ? item.qty.toStringAsFixed(0) : item.qty.toStringAsFixed(2);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: txnText(size: 14, weight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(
                  '$qty${item.unit.isNotEmpty ? ' ${item.unit}' : ''} × ${TxnFmt.money(item.rate)}'
                  '${item.discount > 0 ? ' · Disc ${TxnFmt.money(item.discount)}' : ''}'
                  '${item.taxRate > 0 ? ' · GST ${item.taxRate.toStringAsFixed(item.taxRate == item.taxRate.roundToDouble() ? 0 : 2)}%' : ''}',
                  style: txnText(size: 11.5, weight: FontWeight.w500, color: TxnColors.textMuted),
                ),
                if (item.hsnSac.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('HSN/SAC ${item.hsnSac}', style: txnText(size: 11, weight: FontWeight.w500, color: TxnColors.textMuted)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(TxnFmt.money(item.lineTotal), style: txnText(size: 14, weight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class TxnAmountRow extends StatelessWidget {
  final String label;
  final double value;
  final bool bold;
  final bool highlight;
  const TxnAmountRow(this.label, this.value, {super.key, this.bold = false, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final neg = value < 0;
    final color = highlight ? TxnColors.unpaid : TxnColors.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: txnText(size: bold ? 14.5 : 13, weight: bold ? FontWeight.w800 : FontWeight.w600, color: bold ? TxnColors.text : TxnColors.textMuted),
            ),
          ),
          Text(
            '${neg ? '- ' : ''}${TxnFmt.money(value.abs())}',
            style: txnText(size: bold ? 15 : 13.5, weight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }
}

class TxnKeyValue extends StatelessWidget {
  final String k;
  final String v;
  const TxnKeyValue(this.k, this.v, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(child: Text(k, style: txnText(size: 13, weight: FontWeight.w600, color: TxnColors.textMuted))),
            Flexible(
              child: Text(v, textAlign: TextAlign.right, style: txnText(size: 13.5, weight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

class TxnErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const TxnErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 44, color: TxnColors.unpaid),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center, style: txnText(size: 14, weight: FontWeight.w600)),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: TxnColors.accent),
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
}

