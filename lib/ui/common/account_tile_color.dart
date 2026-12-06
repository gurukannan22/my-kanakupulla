import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/ledger.dart';

const walletTileColors = [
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
    'invest' => const Color(0xFF2D6A4F),
    'gold' => const Color(0xFFCA7A22),
    'loan' => const Color(0xFFB83B5E),
    _ => walletTileColors[index % walletTileColors.length],
  };
}
