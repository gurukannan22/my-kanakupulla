import 'statement_values.dart';

/// A word on a page of a PDF or a scan. Positions grow to the right and down,
/// in any unit: every distance is judged against the height of the text.
typedef PageWord = ({
  int page,
  double left,
  double right,
  double middle,
  double height,
  String text,
});

typedef _Line = List<PageWord>;

/// The words as plain lines of text.
String pageText(List<PageWord> words) =>
    _linesOf(words).map((line) => line.map((w) => w.text).join(' ')).join('\n');

const _order = [
  (StatementRole.date, 'Date'),
  (StatementRole.valueDate, 'Value Date'),
  (StatementRole.description, 'Description'),
  (StatementRole.reference, 'Ref No'),
  (StatementRole.moneyOut, 'Debit'),
  (StatementRole.moneyIn, 'Credit'),
  (StatementRole.amount, 'Amount'),
  (StatementRole.marker, 'Dr / Cr'),
  (StatementRole.balance, 'Balance'),
];

/// Rebuilds the transaction table from where the words stand, with one row for
/// each dated line. Null when no line names the columns.
List<List<String>>? layoutTable(List<PageWord> words) {
  final lines = _linesOf(words);
  final rows = <_Cells>[];
  List<_Column>? columns;
  var sawHeader = false;
  _Cells? current;
  PageWord? last; // of the line that belongs to [current]
  for (var i = 0; i < lines.length; i++) {
    final header = _headerAt(lines, i);
    if (header != null) {
      columns = header.columns;
      sawHeader = true;
      current = null;
      i += header.lines - 1;
      last = lines[i].first;
      continue;
    }
    if (columns == null) continue;
    final line = lines[i], head = line.first;
    final date = _dateIn(line, columns);
    if (date != null) {
      final cells = _Cells(partialDate: date.partial);
      cells.add(StatementRole.date, date.text);
      // A cell of several lines can be centred on the line with its date.
      if (i > 0 && last != null && lines[i - 1].first.page == head.page) {
        final above = lines[i - 1].first;
        final gap = head.middle - above.middle;
        if (!identical(above, last) &&
            gap < head.height * 1.6 &&
            gap < (above.middle - last.middle) * 0.85) {
          _fill(cells, lines[i - 1], columns, continued: true);
        }
      }
      _fill(cells, [
        for (final (j, w) in line.indexed)
          if (j < date.from || j >= date.to) w,
      ], columns);
      rows.add(cells);
      current = cells;
      last = head;
      continue;
    }
    final text = line.map((w) => w.text).join(' ');
    if (statementSummary.hasMatch(text)) {
      final cells = _Cells();
      _fill(cells, line, columns);
      cells.add(StatementRole.description, text);
      rows.add(cells);
      current = null;
      last = head;
      continue;
    }
    if (current == null || last == null || last.page != head.page) continue;
    final gap = head.middle - last.middle;
    if (gap > head.height * 2.4) {
      current = null; // a footer, not a wrapped cell
      continue;
    }
    // Leave a line that sits closer to the next date for that row.
    if (i + 1 < lines.length &&
        lines[i + 1].first.page == head.page &&
        lines[i + 1].first.middle - head.middle < gap * 0.85 &&
        _dateIn(lines[i + 1], columns) != null) {
      continue;
    }
    _fill(current, line, columns, continued: true);
    last = head;
  }
  if (!sawHeader) return null;
  final used = [
    for (final (role, name) in _order)
      if (role == StatementRole.date ||
          role == StatementRole.description ||
          rows.any((r) => r.text(role).isNotEmpty))
        (role, name),
  ];
  return [
    [for (final (_, name) in used) name],
    for (final row in rows) [for (final (role, _) in used) row.text(role)],
  ];
}

class _Cells {
  _Cells({this.partialDate = false});
  bool partialDate;
  final _parts = <StatementRole, List<String>>{};
  void add(StatementRole role, String text) => (_parts[role] ??= []).add(text);
  bool has(StatementRole role) => _parts.containsKey(role);
  String text(StatementRole role) => _parts[role]?.join(' ') ?? '';
}

class _Column {
  _Column(this.role, this.left, this.right);
  final StatementRole? role;
  final double left, right;
  bool covers(PageWord w) => w.left < right && w.right > left;

  /// Amounts line up with an edge or the middle of their heading.
  double distance(double l, double r) => [
    (r - right).abs(),
    (l - left).abs(),
    ((l + r) - (left + right)).abs() / 2,
  ].reduce((a, b) => a < b ? a : b);
}

List<_Line> _linesOf(List<PageWord> words) {
  final sorted = [
    for (final w in words)
      if (w.text.trim().isNotEmpty) w,
  ];
  sorted.sort((a, b) {
    final page = a.page.compareTo(b.page);
    return page != 0 ? page : a.middle.compareTo(b.middle);
  });
  final lines = <_Line>[];
  for (final word in sorted) {
    final first = lines.isEmpty ? null : lines.last.first;
    final smaller = first == null || word.height < first.height
        ? word.height
        : first.height;
    if (first != null &&
        first.page == word.page &&
        word.middle - first.middle <= smaller * 0.45) {
      lines.last.add(word);
    } else {
      lines.add([word]);
    }
  }
  for (final line in lines) {
    line.sort((a, b) => a.left.compareTo(b.left));
  }
  return lines;
}

/// Reads up to three lines from [at] as column names. One name can be printed
/// over two lines.
({List<_Column> columns, int lines})? _headerAt(List<_Line> lines, int at) {
  ({List<_Column> columns, int lines})? best;
  var bestScore = 0;
  for (var count = 1; count <= 3 && at + count <= lines.length; count++) {
    final added = lines[at + count - 1];
    if (added.first.page != lines[at].first.page) break;
    if (count > 1 &&
        added.first.middle - lines[at + count - 2].first.middle >
            added.first.height * 2.2) {
      break;
    }
    final phrases = <({double left, double right, String text})>[];
    var dated = false;
    for (final line in lines.sublist(at, at + count)) {
      for (final phrase in _phrases(line)) {
        if (parseStatementDate(phrase.text) != null) dated = true;
        final over = phrases.indexWhere(
          (p) => phrase.left < p.right && phrase.right > p.left,
        );
        if (over < 0) {
          phrases.add(phrase);
        } else {
          final p = phrases[over];
          phrases[over] = (
            left: p.left < phrase.left ? p.left : phrase.left,
            right: p.right > phrase.right ? p.right : phrase.right,
            text: '${p.text} ${phrase.text}',
          );
        }
      }
    }
    if (dated) break;
    phrases.sort((a, b) => a.left.compareTo(b.left));
    final columns = <_Column>[];
    final seen = <StatementRole>{};
    for (final p in phrases) {
      final role = roleOfColumn(p.text);
      // Only the first of a repeated name counts, as in a spreadsheet.
      columns.add(
        _Column(role != null && seen.add(role) ? role : null, p.left, p.right),
      );
    }
    if (isStatementHeader(seen) && seen.length > bestScore) {
      best = (columns: columns, lines: count);
      bestScore = seen.length;
    }
  }
  if (best == null) return null;
  // Without another money column, "Debit / Credit" holds the amounts.
  if (!best.columns.any(
    (c) =>
        c.role == StatementRole.amount ||
        c.role == StatementRole.moneyOut ||
        c.role == StatementRole.moneyIn,
  )) {
    return (
      lines: best.lines,
      columns: [
        for (final c in best.columns)
          c.role == StatementRole.marker
              ? _Column(StatementRole.amount, c.left, c.right)
              : c,
      ],
    );
  }
  return best;
}

/// The words of [line] grouped into names of columns.
Iterable<({double left, double right, String text})> _phrases(
  _Line line,
) sync* {
  var from = 0;
  for (var i = 1; i <= line.length; i++) {
    if (i < line.length &&
        line[i].left - line[i - 1].right < line[i].height * 0.6) {
      continue;
    }
    for (final words in _splitNames(line.sublist(from, i))) {
      yield (
        left: words.first.left,
        right: words.last.right,
        text: words.map((w) => w.text).join(' '),
      );
    }
    from = i;
  }
}

/// Splits names printed almost together, as in "Deposit Amt. Closing
/// Balance", where the gap between two names is wider than a space.
List<_Line> _splitNames(_Line words) {
  if (words.length < 3) return [words];
  double gap(int i) => words[i].left - words[i - 1].right;
  final space = [for (var i = 1; i < words.length; i++) gap(i)]
      .reduce((a, b) => a < b ? a : b);
  final names = <_Line>[
    [words.first],
  ];
  for (var i = 1; i < words.length; i++) {
    if (gap(i) > space * 1.15) {
      names.add([words[i]]);
    } else {
      names.last.add(words[i]);
    }
  }
  final roles = [
    for (final name in names) roleOfColumn(name.map((w) => w.text).join(' ')),
  ];
  for (var i = 0; i < roles.length; i++) {
    if (roles[i] == null || (i > 0 && roles[i] == roles[i - 1])) return [words];
  }
  return names;
}

/// Whether the words [from] up to [to] belong to one cell. "10 Nov" beside
/// another "10 Nov" must not read as the year 2010.
bool _together(_Line line, int from, int to) {
  for (var i = from + 1; i < to; i++) {
    if (line[i].left - line[i - 1].right > line[i].height * 0.8) return false;
  }
  return true;
}

/// The date that starts a row, if [line] has one under the date column.
({int from, int to, String text, bool partial})? _dateIn(
  _Line line,
  List<_Column> columns,
) {
  final column =
      columns.where((c) => c.role == StatementRole.date).firstOrNull ??
      columns.firstWhere((c) => c.role == StatementRole.valueDate);
  final reach = line.first.height * 4;
  for (var from = 0; from < line.length && from < 3; from++) {
    final word = line[from];
    // Only a serial number stands before a row's date. Words mean a note.
    if (from > 0 && !RegExp(r'^\d{1,5}\.?$').hasMatch(line[from - 1].text)) {
      break;
    }
    if (word.right < column.left - reach || word.left > column.right + reach) {
      continue;
    }
    for (var to = from + 1; to <= from + 4 && to <= line.length; to++) {
      if (!_together(line, from, to)) break;
      final text = line.sublist(from, to).map((w) => w.text).join(' ');
      if (parseStatementDate(text) != null) {
        // Drop a time printed after it.
        var end = to;
        while (end < line.length &&
            RegExp(
              r'^\|?$|^\|?\d{1,2}:\d{2}(:\d{2})?$|^[ap]m$',
              caseSensitive: false,
            ).hasMatch(line[end].text)) {
          end++;
        }
        return (from: from, to: end, text: text, partial: false);
      }
    }
    for (var to = from + 1; to <= from + 2 && to <= line.length; to++) {
      if (!_together(line, from, to)) break;
      final text = line.sublist(from, to).map((w) => w.text).join(' ');
      if (isDateWithoutYear(text)) {
        return (from: from, to: to, text: text, partial: true);
      }
    }
  }
  return null;
}

final _printedMoney = RegExp(
  r'^(?:₹|rs\.?|inr)?[+\-−(]?(?:₹|rs\.?|inr)?[\d,]*\d\.\d{2}\)?(?:\(?(?:cr|dr|c|d)\.?\)?)?$',
  caseSensitive: false,
);
final _before = RegExp(
  r'^(?:[+\-−]?(?:₹|rs\.?|inr|c)|[+\-−])$',
  caseSensitive: false,
);
final _after = RegExp(r'^\(?(?:cr|dr|c|d)\.?\)?$', caseSensitive: false);

/// Puts each word of [line] in the cell it stands under.
void _fill(
  _Cells cells,
  _Line line,
  List<_Column> columns, {
  bool continued = false,
}) {
  _Column? of(StatementRole role) =>
      columns.where((c) => c.role == role).firstOrNull;
  final marker = of(StatementRole.marker),
      reference = of(StatementRole.reference);
  final description = of(StatementRole.description)!;
  final money = columns.where((c) => c.role?.isMoney ?? false).toList();
  final taken = List.filled(line.length, false);

  // Amounts first: a sign, a rupee sign and Cr or Dr go with their number.
  final amounts = <({int from, int to, double left, double right})>[];
  for (var i = 0; i < line.length; i++) {
    if (!_printedMoney.hasMatch(line[i].text)) continue;
    var from = i, to = i + 1;
    final near = line[i].height * 1.2;
    while (from > 0 &&
        !taken[from - 1] &&
        i - from < 2 &&
        _before.hasMatch(line[from - 1].text) &&
        line[from].left - line[from - 1].right < near) {
      from--;
    }
    if (to < line.length &&
        _after.hasMatch(line[to].text) &&
        line[to].left - line[i].right < near &&
        !(marker?.covers(line[to]) ?? false)) {
      to++;
    }
    amounts.add((from: from, to: to, left: line[i].left, right: line[i].right));
    taken.fillRange(from, to, true);
  }
  final free = [
    for (final c in money)
      if (!cells.has(c.role!)) c,
  ];
  final pairs = [
    for (final a in amounts)
      for (final c in free)
        (amount: a, column: c, distance: c.distance(a.left, a.right)),
  ]..sort((a, b) => a.distance.compareTo(b.distance));
  final placed = <int>{};
  for (final p in pairs) {
    if (placed.contains(p.amount.from) || cells.has(p.column.role!)) continue;
    final overlaps =
        p.amount.left < p.column.right && p.amount.right > p.column.left;
    if (!overlaps && p.distance > line.first.height * 5) continue;
    placed.add(p.amount.from);
    cells.add(
      p.column.role!,
      line.sublist(p.amount.from, p.amount.to).map((w) => w.text).join(' '),
    );
  }
  for (final a in amounts) {
    if (!placed.contains(a.from)) taken.fillRange(a.from, a.to, false);
  }

  final lastMoney = money.fold(
    0.0,
    (most, c) => c.right > most ? c.right : most,
  );
  for (var i = 0; i < line.length; i++) {
    if (taken[i]) continue;
    final word = line[i];
    if (cells.partialDate &&
        RegExp(r'^\d{4}$').hasMatch(word.text) &&
        columns
                .where((c) => c.role == StatementRole.date)
                .firstOrNull
                ?.covers(word) !=
            false) {
      cells.partialDate = false;
      cells.add(StatementRole.date, word.text);
      continue;
    }
    if (marker != null &&
        marker.covers(word) &&
        parseMarker(word.text) != null) {
      if (!cells.has(StatementRole.marker)) {
        cells.add(StatementRole.marker, word.text);
      }
      continue;
    }
    // A second date on the line is the value date.
    var dated = false;
    for (var to = i + 1; to <= i + 3 && to <= line.length; to++) {
      if (taken.sublist(i, to).contains(true) || !_together(line, i, to)) break;
      if (parseStatementDate(
            line.sublist(i, to).map((w) => w.text).join(' '),
          ) !=
          null) {
        dated = of(StatementRole.valueDate)?.covers(word) ?? false;
        if (dated) taken.fillRange(i, to, true);
        break;
      }
    }
    if (dated) continue;
    final under = columns.where((c) => c.covers(word)).toList();
    final inDescription = under.contains(description);
    if (!inDescription && under.any((c) => c.role?.isMoney ?? false)) {
      // A smudged amount must stop the import, not vanish.
      final column = under.firstWhere((c) => c.role?.isMoney ?? false);
      if (!continued && word.text.contains(RegExp(r'\d'))) {
        cells.add(column.role!, word.text);
      }
      continue;
    }
    if (!inDescription && reference != null && reference.covers(word)) {
      cells.add(StatementRole.reference, word.text);
      continue;
    }
    if (!inDescription &&
        under.isNotEmpty &&
        under.every(
          (c) =>
              c.role == null ||
              c.role == StatementRole.date ||
              c.role == StatementRole.valueDate,
        )) {
      continue; // a time, or a column the app has no use for
    }
    if (word.left > lastMoney && description.left < lastMoney) continue;
    cells.add(StatementRole.description, word.text);
  }
}
