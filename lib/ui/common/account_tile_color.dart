import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import 'bank_logo.dart';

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

Color accountTileColor(LedgerAccount account, int index) {
  if (account.colorValue != null) return Color(account.colorValue!);
  return switch (account.icon) {
    'cash' => const Color(0xFFD9822B),
    'card' => const Color(0xFF433878),
    'invest' || 'rd' || 'fd' => const Color(0xFF2D6A4F),
    'gold' => const Color(0xFFCA7A22),
    'loan' => const Color(0xFFB83B5E),
    _ => _walletTileColors[index % _walletTileColors.length],
  };
}

/// Match the institution's brand even for accounts with a saved old colour.
/// Darken bright logos' colours enough for the Home tile's white labels.
Color homeAccountTileColor(LedgerAccount account, int index) {
  final bank = bankNameForAccount(account);
  if (bank == null) return accountTileColor(account, index);

  var color = bankColor(bank);
  while (color.computeLuminance() > (1.05 / 4.5) - .05) {
    color = Color.lerp(color, Colors.black, .12)!;
  }
  return color;
}
