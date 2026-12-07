import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import 'account_tile_color.dart';
import 'bank_logo.dart';
import 'ledger_icons.dart';

class AccountBadge extends StatelessWidget {
  const AccountBadge(
    this.account, {
    super.key,
    this.size = 20,
    this.radius,
    this.color,
  });

  final LedgerAccount account;
  final double size;
  final double? radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (bankNameForAccount(account) case final bank?) {
      return BankLogo(bank, size: size, radius: radius);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color ?? accountTileColor(account, 0),
        borderRadius: BorderRadius.circular(radius ?? size / 4),
      ),
      child: Icon(
        accountIcon(account.icon),
        size: size * .55,
        color: Colors.white,
      ),
    );
  }
}

class AccountLabel extends StatelessWidget {
  const AccountLabel(
    this.account, {
    super.key,
    this.label,
    this.maxLines = 1,
    this.style,
  });

  final LedgerAccount account;
  final String? label;
  final int maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      AccountBadge(account),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label ?? account.name,
          style: style,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

/// Keeps the existing caption text while identifying its banks by account.
class AccountCaption extends StatelessWidget {
  const AccountCaption({
    super.key,
    required this.accounts,
    required this.caption,
  });

  final Iterable<LedgerAccount> accounts;
  final Text caption;

  @override
  Widget build(BuildContext context) {
    final banks = accounts.map(bankNameForAccount).nonNulls.toSet();
    if (banks.isEmpty) return caption;
    return Row(
      children: [
        for (final bank in banks.take(2)) ...[
          BankLogo(bank, size: 16),
          const SizedBox(width: 4),
        ],
        Expanded(child: caption),
      ],
    );
  }
}

/// Resolve record accounts by posting ID, including archived accounts.
Iterable<LedgerAccount> accountsOnRecord(
  Iterable<LedgerAccount> accounts,
  LedgerTransaction record,
) {
  final ids = record.postings.map((p) => p.accountId).toSet();
  return accounts.where((a) => a.isFinancialAccount && ids.contains(a.id));
}
