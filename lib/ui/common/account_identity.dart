import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger.dart';
import '../../domain/planned_payment.dart';
import '../theme.dart';
import 'book_scope.dart';
import 'account_tile_color.dart';
import 'bank_logo.dart';
import 'card_brand.dart';
import 'ledger_icons.dart';

class AccountBadge extends ConsumerWidget {
  const AccountBadge(
    this.account, {
    super.key,
    this.size = 20,
    this.radius,
    this.color,
    this.preset,
  });

  final LedgerAccount account;
  final double size;
  final double? radius;
  final Color? color;
  final PaymentPreset? preset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (account.icon == 'loan') {
      final loan = ref
          .watch(bookStateProvider)
          .controller
          .goldLoans
          .where((l) => l.id == account.id)
          .firstOrNull;
      if (loan != null) return ProductBadge.pledge(loan.lender, size: size);
    }
    final defaultIcon =
        (account.kind == AccountKind.liability || account.cardDetails != null) &&
            account.icon == 'bank'
        ? 'card'
        : account.icon;
    final product = switch (preset) {
      PaymentPreset.digitalGold => 'digital-gold',
      PaymentPreset.jewellery => 'jewellery',
      PaymentPreset.goldEtf => 'gold-etf',
      PaymentPreset.rd => 'rd',
      PaymentPreset.fd => 'fd',
      PaymentPreset.creditCardEmi => 'card',
      _ => defaultIcon,
    };
    return ProductBadge.forType(
      product,
      bank: bankNameForAccount(account),
      coBrand: preset == null ? account.cardDetails?.coBrand : null,
      size: size,
      radius: radius,
      color: color ?? accountTileColor(account, 0),
    );
  }
}

/// A bank logo (or co-brand mark / monogram) carries the same product symbol in
/// every view. Accounts without a bank use the symbol as their main badge.
class ProductBadge extends StatelessWidget {
  const ProductBadge({
    super.key,
    this.bank,
    this.coBrand,
    required this.marker,
    required this.size,
    this.radius,
    required this.color,
    required this.markerColor,
  });
  factory ProductBadge.forType(
    String type, {
    String? bank,
    String? coBrand,
    double size = 28,
    double? radius,
    Color? color,
  }) {
    final gold = accountIcon(type) == Icons.diamond_outlined;
    return ProductBadge(
      bank: bank,
      coBrand: coBrand,
      marker: accountIcon(type),
      size: size,
      radius: radius,
      color: color ?? (gold ? K.badgeAmber.fg : K.button),
      markerColor: gold ? K.badgeAmber.fg : K.text,
    );
  }
  factory ProductBadge.pledge(String lender, {double size = 36}) =>
      ProductBadge.forType('gold', bank: lender, size: size);
  final String? bank;
  final String? coBrand;
  final IconData marker;
  final double size;
  final double? radius;
  final Color color, markerColor;
  @override
  Widget build(BuildContext context) {
    final brand = coBrand?.trim();
    final name = bank?.trim();
    final hasCoBrand = brand != null && brand.isNotEmpty;
    final hasBank = name != null && name.isNotEmpty;
    final markSize = (size * .53).clamp(10.0, 21.0);
    if (!hasCoBrand && !hasBank) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius ?? size / 4),
        ),
        child: Icon(marker, size: size * .65, color: Colors.white),
      );
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: hasCoBrand
                ? CoBrandLogo(brand, size: size * .85, radius: radius)
                : BankLogo(name!, size: size * .85, radius: radius),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: K.surface,
              ),
              child: SizedBox.square(
                dimension: markSize,
                child: Icon(marker, size: markSize * .85, color: markerColor),
              ),
            ),
          ),
        ],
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

/// Identify each side of a transfer, including accounts at the same bank.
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
    final represented = {for (final a in accounts) a.id: a}.values;
    if (represented.isEmpty) return caption;
    return Row(
      children: [
        for (final account in represented.take(2)) ...[
          AccountBadge(account, size: 18),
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
