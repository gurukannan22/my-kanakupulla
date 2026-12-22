import 'list_split_engine.dart';
import 'lists.dart';
import 'money.dart';

class ListPdfTransferRow {
  const ListPdfTransferRow({
    required this.fromLabel,
    required this.toLabel,
    required this.amountPaise,
    required this.amountText,
    this.upiId,
    this.upiUri,
  });

  final String fromLabel;
  final String toLabel;
  final int amountPaise;
  final String amountText;
  final String? upiId;
  final String? upiUri;
}

class ListPdfMemberRow {
  const ListPdfMemberRow({
    required this.name,
    required this.paidText,
    required this.shareText,
    required this.settledText,
    required this.netText,
    required this.netPaise,
    this.tags = const [],
  });

  final String name;
  final String paidText;
  final String shareText;
  final String settledText;
  final String netText;
  final int netPaise;
  final List<String> tags;
}

class ListPdfEntryRow {
  const ListPdfEntryRow({
    required this.dateText,
    required this.title,
    required this.category,
    required this.payerName,
    required this.needsPayer,
    required this.isRefund,
    required this.inrText,
    this.foreignDetail,
    required this.sharesText,
    this.itemDetails = const [],
  });

  final String dateText;
  final String title;
  final String category;
  final String payerName;
  final bool needsPayer;
  final bool isRefund;
  final String inrText;
  final String? foreignDetail;
  final String sharesText;
  final List<String> itemDetails;
}

class ListPdfPaymentRow {
  const ListPdfPaymentRow({
    required this.dateText,
    required this.fromName,
    required this.toName,
    required this.amountText,
    required this.note,
  });

  final String dateText;
  final String fromName;
  final String toName;
  final String amountText;
  final String note;
}

class ListPdfReport {
  const ListPdfReport({
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    required this.isFinal,
    required this.generatedText,
    required this.dateRangeText,
    required this.totalSpentText,
    required this.unassignedPayerCount,
    required this.transfers,
    required this.members,
    required this.entries,
    required this.payments,
  });

  final String title;
  final String subtitle;
  final String statusLabel;
  final bool isFinal;
  final String generatedText;
  final String dateRangeText;
  final String totalSpentText;
  final int unassignedPayerCount;
  final List<ListPdfTransferRow> transfers;
  final List<ListPdfMemberRow> members;
  final List<ListPdfEntryRow> entries;
  final List<ListPdfPaymentRow> payments;
}

/// Builds a deterministic, pure-Dart PDF view model for a Split [AppList].
/// Uses UPI deep links (`upi://pay?...`) only when a receiver UPI ID exists,
/// and never includes web (`http`/`https`) links.
ListPdfReport buildSplitListPdfReport({
  required AppList list,
  required List<ListMember> members,
  required List<ListEntry> entries,
  required List<ListEntryItem> entryItems,
  required List<ListEntryShare> shares,
  required List<ListPayment> payments,
  DateTime? generatedAt,
}) {
  final now = generatedAt ?? DateTime.now();
  final summary = summarizeSplitList(
    list: list,
    members: members,
    entries: entries,
    shares: shares,
    payments: payments,
  );
  final memberMap = {for (final m in members) m.id: m};
  final itemsByEntry = <String, List<ListEntryItem>>{};
  for (final item in entryItems) {
    itemsByEntry.putIfAbsent(item.entryId, () => []).add(item);
  }
  final sharesByEntry = <String, List<ListEntryShare>>{};
  for (final share in shares) {
    sharesByEntry.putIfAbsent(share.entryId, () => []).add(share);
  }

  final sortedEntries = entries.where((e) => e.listId == list.id).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final sortedPayments = payments.where((p) => p.listId == list.id).toList()
    ..sort((a, b) => a.date.compareTo(b.date));

  final dateRange = sortedEntries.isEmpty
      ? _fmtDate(now)
      : sortedEntries.first.date.year == sortedEntries.last.date.year &&
            sortedEntries.first.date.month == sortedEntries.last.date.month &&
            sortedEntries.first.date.day == sortedEntries.last.date.day
      ? _fmtDate(sortedEntries.first.date)
      : '${_fmtDate(sortedEntries.first.date)} - ${_fmtDate(sortedEntries.last.date)}';

  final transferRows = [
    for (final t in summary.suggestedTransfers)
      ListPdfTransferRow(
        fromLabel: t.fromLabel,
        toLabel: t.toLabel,
        amountPaise: t.amountPaise,
        amountText: money(t.amountPaise),
        upiId: t.toUpiId,
        upiUri: t.toUpiId == null
            ? null
            : buildUpiPayUri(
                upiId: t.toUpiId!,
                payeeName: t.toLabel,
                amountPaise: t.amountPaise,
                note: list.name,
              ),
      ),
  ];

  final memberRows = [
    for (final b in summary.memberBalances)
      ListPdfMemberRow(
        name: b.member.name,
        paidText: money(b.paidPaise),
        shareText: money(b.sharePaise),
        settledText: money(b.settledNetPaise, signed: b.settledNetPaise != 0),
        netText: b.netPaise == 0
            ? money(0)
            : money(b.netPaise, signed: true),
        netPaise: b.netPaise,
        tags: [
          if (b.member.isMe) 'You',
          if (b.member.isKitty) 'Kitty',
          if ((b.member.coupleUnitId ?? '').trim().isNotEmpty)
            'Couple: ${b.member.coupleUnitId!.trim()}',
        ],
      ),
  ];

  final entryRows = <ListPdfEntryRow>[];
  for (final e in sortedEntries) {
    final payer = e.payerMemberId == null ? null : memberMap[e.payerMemberId!];
    final entryShares = sharesByEntry[e.id] ?? const <ListEntryShare>[];
    final shareParts = [
      for (final s in entryShares)
        if (s.sharePaise > 0)
          '${memberMap[s.memberId]?.name ?? 'Member'}:\u00A0${money(s.sharePaise)}',
    ];
    final subItems = [...(itemsByEntry[e.id] ?? const <ListEntryItem>[])]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final itemLines = <String>[
      for (final item in subItems)
        '${item.name} · ${money(item.amountPaise)} (${item.participantMemberIds.map((id) => memberMap[id]?.name ?? 'Member').join(', ')})',
      if (e.taxPaise > 0) 'Tax: ${money(e.taxPaise)}',
      if (e.tipPaise > 0) 'Tip: ${money(e.tipPaise)}',
      if (e.discountPaise > 0) 'Discount: -${money(e.discountPaise)}',
    ];

    final foreign = e.currencyCode.toUpperCase() != 'INR'
        ? '${formatCurrencyMinor(e.currencyCode, e.originalMinor)} @ ${formatExchangeRateMicros(e.rateToInrMicros)}'
        : null;

    entryRows.add(
      ListPdfEntryRow(
        dateText: _fmtDate(e.date),
        title: e.title,
        category: e.category,
        payerName: payer?.name ?? 'Payer needed',
        needsPayer: payer == null,
        isRefund: e.isRefund,
        inrText: e.isRefund
            ? '-${money(e.amountPaise)}'
            : money(e.amountPaise),
        foreignDetail: foreign,
        sharesText: shareParts.isEmpty ? 'Pending' : shareParts.join(' · '),
        itemDetails: itemLines,
      ),
    );
  }

  final paymentRows = [
    for (final p in sortedPayments)
      ListPdfPaymentRow(
        dateText: _fmtDate(p.date),
        fromName: memberMap[p.fromMemberId]?.name ?? 'Member',
        toName: memberMap[p.toMemberId]?.name ?? 'Member',
        amountText: money(p.amountPaise),
        note: p.note,
      ),
  ];

  final scopeLabel = list.isTogether ? 'Together' : 'Private';
  return ListPdfReport(
    title: list.name,
    subtitle: '$scopeLabel · Split · ${list.currency}',
    statusLabel: list.isLocked ? 'Locked · Final' : 'Not final',
    isFinal: list.isLocked,
    generatedText: _fmtDate(now),
    dateRangeText: dateRange,
    totalSpentText: money(summary.totalSpentPaise),
    unassignedPayerCount: summary.unassignedEntries.length,
    transfers: List.unmodifiable(transferRows),
    members: List.unmodifiable(memberRows),
    entries: List.unmodifiable(entryRows),
    payments: List.unmodifiable(paymentRows),
  );
}

String buildUpiPayUri({
  required String upiId,
  required String payeeName,
  required int amountPaise,
  String note = '',
}) {
  final rupees = (amountPaise / 100).toStringAsFixed(2);
  final query = <String, String>{
    'pa': upiId.trim(),
    'pn': payeeName.trim(),
    'am': rupees,
    'cu': 'INR',
    if (note.trim().isNotEmpty) 'tn': note.trim(),
  };
  return Uri(scheme: 'upi', host: 'pay', queryParameters: query).toString();
}

/// Builds a filesystem-safe, brand-prefixed Split PDF filename:
/// `kanakupulla-<slug>-<yyyy-mm-dd>.pdf`.
String buildSplitPdfFileName(String listName, {DateTime? date}) {
  final d = date ?? DateTime.now();
  final clean = listName
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final slug = clean.isEmpty ? 'split-list' : clean;
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return 'kanakupulla-$slug-$y-$m-$day.pdf';
}

/// Formats a concise plain-text settlement summary for messaging apps and
/// clipboard sharing.
String buildSplitSummaryText(ListPdfReport report) {
  final lines = <String>[
    report.title,
    '${report.subtitle} · ${report.dateRangeText} (${report.statusLabel})',
    'Total spent: ${report.totalSpentText}',
    '',
    'Settle up:',
    if (report.transfers.isEmpty)
      '• All settled · ₹0 pending'
    else
      for (final t in report.transfers)
        '• ${t.fromLabel} → ${t.toLabel}: ${t.amountText}${t.upiId != null ? ' (UPI: ${t.upiId})' : ''}',
  ];
  if (report.members.isNotEmpty) {
    lines
      ..add('')
      ..add('Balances:');
    for (final m in report.members) {
      final tags = m.tags.isEmpty ? '' : ' (${m.tags.join(', ')})';
      lines.add(
        '• ${m.name}$tags: paid ${m.paidText}, share ${m.shareText}, net ${m.netText}',
      );
    }
  }
  lines
    ..add('')
    ..add('Shared from Kanakupulla');
  return lines.join('\n');
}

String _fmtDate(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final day = d.day.toString().padLeft(2, '0');
  return '$day ${months[d.month - 1]} ${d.year}';
}
