import 'dart:convert';

import 'package:cryptography/dart.dart';
import 'package:flutter/services.dart';

import '../domain/money.dart';
import '../domain/statement_line.dart';

DateTime? _hdfcBankDate(Object? value) {
  if (value is! String) return null;
  final parts = RegExp(r'^(\d{2})([/\-])(\d{2})\2(\d{2}|\d{4})$')
      .firstMatch(value);
  if (parts == null) return null;
  final day = int.parse(parts[1]!);
  final month = int.parse(parts[3]!);
  final y = parts[4]!;
  final year = int.parse(y) + (y.length == 2 ? 2000 : 0);
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day
      ? date
      : null;
}

Future<List<StatementLine>> readSmsCandidates({
  required bool askPermission,
}) async {
  final rows =
      await const MethodChannel(
        'kanakupulla/sms',
      ).invokeListMethod<dynamic>(askPermission ? 'review' : 'scanIfAllowed') ??
      [];
  final candidates = <StatementLine>[];
  for (final row in rows) {
    if (row is! Map) continue;
    final id = row['id'],
        millis = row['date'],
        amount = row['amount'],
        income = row['income'];
    if (id is! String ||
        id.isEmpty ||
        millis is! int ||
        amount is! String ||
        income is! bool) {
      continue;
    }
    final paise = parseRupees(amount);
    if (paise == null) continue;
    final receivedAt = DateTime.fromMillisecondsSinceEpoch(millis);
    final signed = income ? paise : -paise;
    final suffix = row['hdfcLastFour'];
    final lastFour = suffix is String && RegExp(r'^\d{4}$').hasMatch(suffix)
        ? suffix
        : null;
    final date = _hdfcBankDate(row['hdfcDate']);
    final ref = row['hdfcRef'];
    String? deliveryKey;
    if (lastFour != null &&
        date != null &&
        ref is String &&
        RegExp(r'^\d{8,24}$').hasMatch(ref)) {
      final identity = jsonEncode([
        'hdfc',
        lastFour,
        ref,
        signed,
        date.toIso8601String().split('T').first,
      ]);
      deliveryKey =
          'sms-ref-${base64Url.encode(const DartSha256().hashSync(utf8.encode(identity)).bytes)}';
    }
    candidates.add(
      StatementLine(
        'sms-$millis-$id',
        date ?? receivedAt,
        lastFour == null
            ? (income ? 'SMS credit' : 'SMS debit')
            : (income ? 'HDFC credit' : 'HDFC payment'),
        signed,
        hdfcLastFour: lastFour,
        smsDeliveryKey: deliveryKey,
        smsReceivedAt: receivedAt,
      ),
    );
  }
  return candidates;
}
