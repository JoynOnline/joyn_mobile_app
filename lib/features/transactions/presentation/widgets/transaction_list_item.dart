// lib/features/transactions/presentation/widgets/transaction_list_item.dart
//
// Flat Google Pay-style row: initial avatar, party name, "type · date",
// signed amount and payment status. Incoming money is green with a plus sign.

import 'package:flutter/material.dart';

import '../../models/transaction_models.dart';
import 'txn_style.dart';

class TransactionListTile extends StatelessWidget {
  final TransactionListItem item;
  final VoidCallback onTap;

  const TransactionListTile({super.key, required this.item, required this.onTap});

  String get _initial {
    final name = item.partyName.trim();
    return name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final incoming = item.kind.isIncoming;
    final status = TxnStatusStyle.of(item.paymentStatus);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: const Color(0xFFF1F3F5),
              child: Text(
                _initial,
                style: txnText(size: 16, weight: FontWeight.w700, color: TxnColors.text),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.partyName.isEmpty ? item.kind.label : item.partyName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: txnText(size: 15, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.kind.label} · ${TxnFmt.dayShort(item.date)}',
                    style: txnText(size: 12.5, weight: FontWeight.w500, color: TxnColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${incoming ? '+ ' : ''}${TxnFmt.money(item.amount)}',
                  style: txnText(
                    size: 15,
                    weight: FontWeight.w600,
                    color: incoming ? TxnColors.incoming : TxnColors.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  status.label,
                  style: txnText(size: 12, weight: FontWeight.w600, color: status.color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
