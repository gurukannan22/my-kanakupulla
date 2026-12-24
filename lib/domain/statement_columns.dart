/// Which column of a statement table holds what. Money is either in a pair of
/// columns ([moneyOut], [moneyIn]) or in one [amount] column, whose direction
/// comes from its sign, from [marker] (Dr or Cr) or from [balance].
class StatementColumns {
  const StatementColumns({
    required this.headerRow,
    required this.date,
    required this.description,
    this.valueDate,
    this.moneyOut,
    this.moneyIn,
    this.amount,
    this.marker,
    this.balance,
    this.balanceMarker,
    this.reference,
  });

  /// The row with the column names, or -1 when the table starts at once.
  final int headerRow;
  final int date, description;
  final int? valueDate, moneyOut, moneyIn, amount;
  final int? marker, balance, balanceMarker, reference;
}

/// A table whose column names the app does not know. The owner can say which
/// column is which.
class UnknownStatement {
  const UnknownStatement({
    required this.headerRow,
    required this.labels,
    required this.samples,
  });

  final int headerRow;

  /// One name for each column, and what its first filled row says.
  final List<String> labels, samples;
}
