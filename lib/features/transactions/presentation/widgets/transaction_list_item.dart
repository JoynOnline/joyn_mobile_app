// lib/features/transactions/presentation/widgets/transaction_list_item.dart
//
// Flat Google Pay-style row: party avatar, party name, "type · date",
// signed amount and payment status. Incoming money is green with a plus sign.

import 'package:flutter/material.dart';
import 'package:joyn/features/Inventory/widgets/avatar.dart';

import '../../models/transaction_models.dart';
import 'txn_style.dart';

class TransactionListTile extends StatelessWidget {
  final TransactionListItem item;
  final VoidCallback onTap;

  const TransactionListTile({super.key, required this.item, required this.onTap});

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
            ProfileAvatar(item.partyName, size: 44),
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
