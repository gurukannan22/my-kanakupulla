enum DebtKind { lent, borrowed }

enum DebtStatus { active, repaid, forgiven }

class Debt {
  const Debt({
    required this.id,
    required this.workspaceId,
    required this.kind,
    required this.person,
    required this.amountPaise,
    this.repaidPaise = 0,
    required this.date,
    this.dueDate,
    this.closedDate,
    this.note = '',
    this.accountId,
    this.status = DebtStatus.active,
  }) : assert(amountPaise > 0 && repaidPaise >= 0);

  final String id, workspaceId, person, note;
  final String? accountId;
  final DebtKind kind;
  final DebtStatus status;
  final int amountPaise, repaidPaise;
  final DateTime date;
  final DateTime? dueDate, closedDate;

  bool get isClosed => status != DebtStatus.active;
  int get remainingPaise =>
      (amountPaise - repaidPaise).clamp(0, amountPaise).toInt();

  Debt copyWith({
    int? repaidPaise,
    DebtStatus? status,
    DateTime? closedDate,
    bool clearClosedDate = false,
    String? note,
    DateTime? dueDate,
  }) => Debt(
    id: id,
    workspaceId: workspaceId,
    kind: kind,
    person: person,
    amountPaise: amountPaise,
    repaidPaise: repaidPaise ?? this.repaidPaise,
    date: date,
    dueDate: dueDate ?? this.dueDate,
    closedDate: clearClosedDate ? null : closedDate ?? this.closedDate,
    note: note ?? this.note,
    accountId: accountId,
    status: status ?? this.status,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'space': workspaceId,
    'kind': kind.name,
    'person': person,
    'amount': amountPaise,
    'repaid': repaidPaise,
    'date': date.toIso8601String(),
    'dueDate': dueDate?.toIso8601String(),
    'closedDate': closedDate?.toIso8601String(),
    'note': note,
    'accountId': accountId,
    'status': status.name,
  };

  factory Debt.fromJson(Map<String, dynamic> j) {
    final amount = (j['amount'] as num?)?.toInt() ?? 0;
    final repaid = (j['repaid'] as num?)?.toInt() ?? 0;
    if (amount <= 0 || repaid < 0) {
      throw const FormatException('Invalid debt amounts');
    }
    return Debt(
      id: (j['id'] ?? '').toString(),
      workspaceId: (j['space'] ?? 'me').toString(),
      kind: DebtKind.values.firstWhere(
        (k) => k.name == j['kind'],
        orElse: () => DebtKind.lent,
      ),
      person: (j['person'] ?? '').toString(),
      amountPaise: amount,
      repaidPaise: repaid,
      date: DateTime.tryParse((j['date'] ?? '').toString()) ?? DateTime.now(),
      dueDate: DateTime.tryParse((j['dueDate'] ?? '').toString()),
      closedDate: DateTime.tryParse((j['closedDate'] ?? '').toString()),
      note: (j['note'] ?? '').toString(),
      accountId: j['accountId'] as String?,
      status: DebtStatus.values.firstWhere(
        (s) => s.name == j['status'],
        orElse: () => DebtStatus.active,
      ),
    );
  }
}
