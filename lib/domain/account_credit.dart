/// Optional card settings, not part of the double-entry ledger.
class CardDetails {
  const CardDetails({
    this.limitPaise,
    this.providerBank,
    this.billingDay,
    this.paymentDue,
    this.lowAvailablePaise,
    this.showAvailableFirst = false,
  });

  final int? limitPaise;
  final String? providerBank;
  final int? billingDay;
  final DateTime? paymentDue;
  final int? lowAvailablePaise;
  final bool showAvailableFirst;

  int owedPaise(int signedBalance) => signedBalance < 0 ? -signedBalance : 0;

  /// An estimate against the stated limit; extra payments don't raise the
  /// limit here, and over-limit debt remains visible under Amount owed.
  int? availablePaise(int signedBalance) {
    final limit = limitPaise;
    if (limit == null) return null;
    final remaining = limit - owedPaise(signedBalance);
    return remaining < 0 ? 0 : remaining;
  }

  bool isLowAvailable(int signedBalance) {
    final threshold = lowAvailablePaise;
    final available = availablePaise(signedBalance);
    return threshold != null && available != null && available <= threshold;
  }

  Map<String, Object?> toJson() => {
    if (limitPaise != null) 'limit': limitPaise,
    if (providerBank != null) 'providerBank': providerBank,
    if (billingDay != null) 'billingDay': billingDay,
    if (paymentDue case final date?) 'due': _dateString(date),
    if (lowAvailablePaise != null) 'low': lowAvailablePaise,
    if (showAvailableFirst) 'availableFirst': true,
  };

  static String _dateString(DateTime date) => DateTime(
    date.year,
    date.month,
    date.day,
  ).toIso8601String().split('T').first;

  static CardDetails? fromJson(Object? json) {
    if (json is! Map) return null;
    int? amount(String key, {int minimum = 0}) {
      final value = json[key];
      return value is int && value >= minimum ? value : null;
    }

    DateTime? date(String key) {
      final value = json[key];
      return value is String ? DateTime.tryParse(value) : null;
    }

    final bank = json['providerBank'];
    final day = amount('billingDay', minimum: 1);
    return CardDetails(
      limitPaise: amount('limit', minimum: 1),
      providerBank: bank is String && bank.trim().isNotEmpty
          ? bank.trim()
          : null,
      billingDay: day != null && day <= 31 ? day : null,
      paymentDue: date('due'),
      lowAvailablePaise: amount('low'),
      showAvailableFirst: json['availableFirst'] == true,
    );
  }
}

enum AccountRecordRange {
  week('7D'),
  month('30D'),
  quarter('12W'),
  halfYear('6M'),
  year('1Y'),
  all('All');

  const AccountRecordRange(this.label);
  final String label;

  /// Filters use local calendar dates, not 24-hour durations. Month-based
  /// ranges clamp at month-end; future-dated entries are shown in All only.
  bool includes(DateTime timestamp, DateTime reference) {
    if (this == all) return true;
    final now = reference.toLocal();
    final end = DateTime(now.year, now.month, now.day);
    final local = timestamp.toLocal();
    final date = DateTime(local.year, local.month, local.day);
    return !date.isBefore(startDate(end)) && !date.isAfter(end);
  }

  DateTime startDate(DateTime reference) {
    final now = reference.toLocal();
    final end = DateTime(now.year, now.month, now.day);
    return switch (this) {
      week => DateTime(end.year, end.month, end.day - 6),
      month => DateTime(end.year, end.month, end.day - 29),
      quarter => DateTime(end.year, end.month, end.day - 83),
      halfYear => _monthsBefore(end, 6),
      year => _monthsBefore(end, 12),
      all => end,
    };
  }

  static DateTime _monthsBefore(DateTime date, int months) {
    final month = DateTime(date.year, date.month - months);
    final days = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(
      month.year,
      month.month,
      date.day <= days ? date.day : days,
    );
  }
}
