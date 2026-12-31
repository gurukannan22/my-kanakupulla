import 'package:flutter/material.dart';

import '../../../application/app_controller.dart';
import '../../../domain/payday.dart';
import '../../theme.dart';

/// The money left till payday in words. [title] is the figure and its date,
/// [note] what it leaves out or what to look at. Pass [accountShort] false
/// where a shortfall card for the same account is already on the page.
({String title, String note}) paydayWords(
  TillPayday till, {
  bool accountShort = true,
}) {
  final day = dayMonth(till.until);
  final figure = money(till.left.abs());
  final when = till.waiting
      ? 'today'
      : till.payday
      ? day
      : '30 days';
  final title = till.left < 0
      ? '$figure short ${till.payday
            ? till.waiting
                  ? 'today'
                  : 'before $day'
            : 'in 30 days'}'
      : till.payday
      ? '$figure after dues till $when'
      : '$figure after 30 days of dues';
  final short = till.short;
  final notes = [
    if (short != null && accountShort && till.left >= 0)
      '${short.account.name} is ${money(short.amount)} short on '
          '${dayMonth(short.day)}. Your other accounts can cover it.'
    else if (till.missing.isEmpty)
      till.waiting ? 'Pay not in yet' : 'Before everyday spending',
    if (till.missing.length == 1)
      'Missing: ${till.missing.single}'
    else if (till.missing.isNotEmpty)
      'Missing: ${till.missing.first} and ${till.missing.length - 1} more',
  ];
  return (title: title, note: notes.join(' '));
}

/// Whether [warning]'s card already tells what [till] would say about an
/// account that runs out. Late payments count as today.
bool sameShortfall(TillPayday till, PaymentShortfall? warning, DateTime now) {
  final short = till.short;
  if (short == null || warning == null) return false;
  final today = DateUtils.dateOnly(now);
  return short.account.id == warning.item.account &&
      DateUtils.isSameDay(
        short.day,
        warning.day.isBefore(today) ? today : warning.day,
      );
}
