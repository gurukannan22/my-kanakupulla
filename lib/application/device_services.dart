import 'dart:typed_data';

import '../domain/ledger.dart';
import '../domain/planner.dart';
import '../domain/statement_line.dart';

typedef PickedStatement = ({List<StatementLine> lines, String source});
typedef PickedContact = ({String? name, bool denied});
typedef ScannedReceipt = ({Uint8List bytes, String text});

class ImportUnavailable implements Exception {
  const ImportUnavailable({this.permissionDenied = false});

  final bool permissionDenied;
}

abstract interface class DeviceServices {
  Future<bool> authenticate(String reason);
  Future<List<StatementLine>> readSms({required bool askPermission});
  Future<PickedStatement?> pickStatement();
  Future<bool> exportActivity(Iterable<LedgerTransaction> records);
  Future<PickedContact> pickContact();
  Future<ScannedReceipt?> scanReceipt();
  Future<bool> scheduleReminder(PlannerItem item);
  Future<void> cancelReminder(PlannerItem item);
}

abstract interface class BankLogoSource {
  bool hasLogo(String slug);
  Uint8List? peek(String slug);
  Future<Uint8List?> load(String slug);
}
