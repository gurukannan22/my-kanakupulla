import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/investment_product.dart';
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
    this.cornerMarker = true,
  });

  final LedgerAccount account;
  final double size;
  final double? radius;
  final Color? color;
  final PaymentPreset? preset;

  /// False in rows that show the type at their right end with [TypeMarker].
  final bool cornerMarker;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (account.icon == 'loan') {
      final loan = ref
          .watch(bookStateProvider)
          .controller
          .goldLoans
          .where((l) => l.id == account.id)
          .firstOrNull;
      if (loan != null) {
        return ProductBadge.pledge(
          loan.lender,
          size: size,
          cornerMarker: cornerMarker,
        );
      }
    }
    final defaultIcon = accountProductType(account);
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
      bank: account.icon == 'jewellery'
          ? ref
                .watch(bookStateProvider)
                .controller
                .offlineGoldPlanDetails(account)
                ?.jeweller
          : bankNameForAccount(account),
      coBrand: preset == null ? account.cardDetails?.coBrand : null,
      size: size,
      radius: radius,
      color: color ?? accountTileColor(account, 0),
      icon:
          preset == null &&
              (account.loanType != null || account.investmentProduct != null)
          ? ledgerAccountIcon(account)
          : null,
      cornerMarker: cornerMarker,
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
    this.cornerMarker = true,
  });
  factory ProductBadge.forType(
    String type, {
    String? bank,
    String? coBrand,
    double size = 28,
    double? radius,
    Color? color,
    IconData? icon,
    bool cornerMarker = true,
  }) {
    final gold = accountIcon(type) == Icons.diamond_outlined;
    return ProductBadge(
      bank: bank,
      coBrand: coBrand,
      marker: icon ?? accountIcon(type),
      size: size,
      radius: radius,
      color: color ?? (gold ? K.badgeAmber.fg : K.transfer),
      markerColor: gold ? K.badgeAmber.fg : K.text,
      cornerMarker: cornerMarker,
    );
  }
  factory ProductBadge.pledge(
    String lender, {
    double size = 36,
    bool cornerMarker = true,
  }) => ProductBadge.forType(
    'gold',
    bank: lender,
    size: size,
    cornerMarker: cornerMarker,
  );
  final String? bank;
  final String? coBrand;
  final IconData marker;
  final double size;
  final double? radius;
  final Color color, markerColor;

  /// Marks a logo with its product type in the bottom-right corner. Lists
  /// turn it off and put a [TypeMarker] at the right end instead.
  final bool cornerMarker;
  @override
  Widget build(BuildContext context) {
    final brand = coBrand?.trim();
    final name = bank?.trim();
    final hasCoBrand = brand != null && brand.isNotEmpty;
    final hasBank = name != null && name.isNotEmpty;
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
    if (!cornerMarker) {
      return SizedBox.square(
        dimension: size,
        child: hasCoBrand
            ? CoBrandLogo(brand, size: size, radius: radius)
            : BankLogo(name!, size: size, radius: radius),
      );
    }
    final markSize = (size * .53).clamp(10.0, 21.0);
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

/// The product key an account's badge and marker use.
String accountProductType(LedgerAccount account) =>
    (account.kind == AccountKind.liability || account.cardDetails != null) &&
        account.icon == 'bank'
    ? 'card'
    : account.icon;

/// Whether the account's badge is a bank or co-brand logo rather than its
/// type symbol, so a row needs a [TypeMarker] to say what it is.
bool accountShowsLogo(LedgerAccount account) =>
    (account.cardDetails?.coBrand?.trim().isNotEmpty ?? false) ||
    (bankNameForAccount(account)?.trim().isNotEmpty ?? false);

/// An account's type as a small tonal mark for the right end of a row.
class TypeMarker extends StatelessWidget {
  const TypeMarker(
    this.type, {
    super.key,
    this.size = 22,
    this.icon,
    this.label,
  });
  TypeMarker.forAccount(LedgerAccount account, {Key? key, double size = 22})
    : this(
        accountProductType(account),
        key: key,
        size: size,
        icon: account.loanType == null && account.investmentProduct == null
            ? null
            : ledgerAccountIcon(account),
        label: account.loanType?.label ?? account.investmentProduct?.label,
      );

  final String type;
  final double size;

  /// Overrides the type's icon and name, as loan types and investment products do.
  final IconData? icon;
  final String? label;

  static String labelFor(String type) => switch (type) {
    'cash' => 'Cash',
    'card' => 'Credit card',
    'invest' => 'Investment',
    'rd' => 'Recurring deposit',
    'fd' => 'Fixed deposit',
    'gold' ||
    'digital-gold' ||
    'physical-gold' ||
    'gold-etf' ||
    'jewellery' => 'Gold',
    'loan' => 'Loan',
    _ => InvestmentProduct.fromKey(type)?.label ?? 'Bank account',
  };

  @override
  Widget build(BuildContext context) {
    final icon = this.icon ?? accountIcon(type);
    final name = label ?? labelFor(type);
    final gold = icon == Icons.diamond_outlined;
    final fg = gold ? K.badgeAmber.fg : K.muted;
    return Tooltip(
      message: name,
      excludeFromSemantics: true,
      child: Semantics(
        label: name,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: fg.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(K.rXs),
          ),
          child: Icon(icon, size: size * .64, color: fg),
        ),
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
    this.marker = true,
  });

  final LedgerAccount account;
  final String? label;
  final int maxLines;
  final TextStyle? style;

  /// Shows the account type at the right end when the badge is a logo.
  final bool marker;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      AccountBadge(account, cornerMarker: !marker),
      const SizedBox(width: K.s2),
      Expanded(
        child: Text(
          label ?? account.name,
          style: style,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      if (marker && accountShowsLogo(account)) ...[
        const SizedBox(width: K.s2),
        TypeMarker.forAccount(account, size: 20),
      ],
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
