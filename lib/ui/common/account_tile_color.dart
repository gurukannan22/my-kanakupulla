import 'package:flutter/material.dart';

import '../../domain/investment_product.dart';
import '../../domain/ledger.dart';
import 'bank_logo.dart';
import 'card_brand.dart';

const _walletTileColors = [
  Color(0xFFD9822B),
  Color(0xFF1F8A70),
  Color(0xFF1D70B8),
  Color(0xFFB83B5E),
  Color(0xFF53488D),
  Color(0xFF1E56A0),
  Color(0xFF7B3FA0),
  Color(0xFF0E7C86),
  Color(0xFF2D6A4F),
  Color(0xFFC85A32),
  Color(0xFF475569),
];

Color _ensureTileContrast(Color color, {double contrast = 4.5}) {
  var c = color;
  while (c.computeLuminance() > (1.05 / contrast) - .05) {
    c = Color.lerp(c, Colors.black, .12)!;
  }
  return c;
}

Color accountTileColor(LedgerAccount account, int index) {
  if (account.cardDetails?.colorValue case final cardColor?) {
    return Color(cardColor);
  }
  if (account.cardDetails?.coBrand case final brand? when brand.isNotEmpty) {
    return coBrandColor(brand);
  }
  if (account.colorValue != null) return Color(account.colorValue!);
  if (account.investmentProduct case final product?) {
    return switch (product) {
      InvestmentProduct.mutualFund ||
      InvestmentProduct.elss ||
      InvestmentProduct.stock ||
      InvestmentProduct.etf => const Color(0xFF1F6E5C),
      InvestmentProduct.bond ||
      InvestmentProduct.government ||
      InvestmentProduct.nsc ||
      InvestmentProduct.kvp ||
      InvestmentProduct.mis => const Color(0xFF1D5D8A),
      InvestmentProduct.reit ||
      InvestmentProduct.invit => const Color(0xFF5B4B8A),
      InvestmentProduct.ppf ||
      InvestmentProduct.epf ||
      InvestmentProduct.nps ||
      InvestmentProduct.sukanya ||
      InvestmentProduct.scss => const Color(0xFF2D6A4F),
    };
  }
  return switch (account.icon) {
    'cash' => const Color(0xFFD9822B),
    'card' => const Color(0xFF433878),
    'invest' || 'rd' || 'fd' => const Color(0xFF2D6A4F),
    'gold' ||
    'digital-gold' ||
    'physical-gold' ||
    'gold-etf' ||
    'jewellery' => const Color(0xFFCA7A22),
    'loan' => const Color(0xFFB83B5E),
    _ => _walletTileColors[index % _walletTileColors.length],
  };
}

/// Match the card finish, co-brand, or bank colour, darkened enough for the
/// Home tile's white labels.
Color homeAccountTileColor(LedgerAccount account, int index) {
  if (account.cardDetails?.colorValue case final cardColor?) {
    return _ensureTileContrast(Color(cardColor));
  }
  if (account.cardDetails?.coBrand case final brand? when brand.isNotEmpty) {
    return _ensureTileContrast(coBrandColor(brand));
  }
  final bank = bankNameForAccount(account);
  // The owner's own colour stays recognisable: only as deep as large text needs.
  if (bank == null) {
    return _ensureTileContrast(accountTileColor(account, index), contrast: 3);
  }
  return _ensureTileContrast(bankColor(bank));
}
