import '../../domain/money.dart' show parseRupees;

/// Parses an optional amount: empty means zero, otherwise like [parseRupees].
int? optionalRupees(String input) =>
    input.trim().isEmpty || RegExp(r'^0+(\.0{1,2})?$').hasMatch(input.trim())
    ? 0
    : parseRupees(input);

String newFormId(String prefix) =>
    '$prefix${DateTime.now().microsecondsSinceEpoch}';
