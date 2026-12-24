import 'dart:convert';
import 'dart:typed_data';

const _unreadable = FormatException(
  'This Excel file could not be read. Save it as XLSX or CSV and try again.',
);

/// A locked workbook, old or new.
const lockedWorkbook = FormatException(
  'This Excel file has a password. Save a copy without one, or use the PDF.',
);

bool isOldExcel(Uint8List bytes) =>
    bytes.length > 512 &&
    bytes[0] == 0xD0 &&
    bytes[1] == 0xCF &&
    bytes[2] == 0x11 &&
    bytes[3] == 0xE0;

/// Reads the first filled sheet of an Excel 97 workbook (.xls), the format
/// HDFC and ICICI net banking still download. Dates come out as YYYY-MM-DD.
List<List<String>> readXls(Uint8List bytes) {
  try {
    return _Workbook(_workbookStream(bytes)).firstSheet();
  } on RangeError {
    throw _unreadable;
  }
}

/// Finds the workbook inside its container, a small file system of sectors.
Uint8List _workbookStream(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  int u16(int at) => data.getUint16(at, Endian.little);
  int u32(int at) => data.getUint32(at, Endian.little);
  final size = 1 << u16(30), smallSize = 1 << u16(32);
  if (size < 512 || size > 4096 || smallSize > size) throw _unreadable;
  final sectors = bytes.length ~/ size;
  const none = 0xFFFFFFFA; // this and above are not sector numbers
  int offset(int sector) => (sector + 1) * size;

  final fatSectors = <int>[
    for (var i = 0; i < 109; i++)
      if (u32(76 + i * 4) < none) u32(76 + i * 4),
  ];
  var more = u32(68);
  for (var guard = 0; more < none && guard < sectors; guard++) {
    for (var i = 0; i < size ~/ 4 - 1; i++) {
      final sector = u32(offset(more) + i * 4);
      if (sector < none) fatSectors.add(sector);
    }
    more = u32(offset(more) + size - 4);
  }
  final next = <int>[
    for (final s in fatSectors)
      for (var i = 0; i < size ~/ 4; i++)
        if (offset(s) + i * 4 + 4 <= bytes.length) u32(offset(s) + i * 4),
  ];
  Uint8List chain(int start) {
    final out = BytesBuilder(copy: false);
    var sector = start;
    for (var guard = 0; sector < none; guard++) {
      if (guard > sectors) throw _unreadable;
      final from = offset(sector);
      final to = from + size > bytes.length ? bytes.length : from + size;
      out.add(Uint8List.sublistView(bytes, from, to));
      sector = next[sector];
    }
    return out.takeBytes();
  }

  final directory = chain(u32(48));
  final entries = ByteData.sublistView(directory);
  int? root;
  ({int start, int length})? book;
  for (var at = 0; at + 128 <= directory.length; at += 128) {
    final length = entries.getUint16(at + 64, Endian.little);
    if (length < 2 || length > 64) continue;
    final name = String.fromCharCodes([
      for (var i = 0; i < length - 2; i += 2)
        entries.getUint16(at + i, Endian.little),
    ]);
    final start = entries.getUint32(at + 116, Endian.little);
    if (directory[at + 66] == 5) root = start;
    if (name == 'EncryptedPackage') throw lockedWorkbook;
    if (name == 'Workbook') {
      book = (start: start, length: entries.getUint32(at + 120, Endian.little));
    }
  }
  if (book == null) throw _unreadable;
  if (book.length >= u32(56)) {
    return Uint8List.sublistView(chain(book.start), 0, book.length);
  }
  // A small file lives in short sectors inside the root's own chain.
  final small = chain(root!);
  final links = ByteData.sublistView(chain(u32(60)));
  final out = BytesBuilder();
  var sector = book.start;
  for (var guard = 0; sector < none; guard++) {
    if (guard > small.length ~/ smallSize) throw _unreadable;
    out.add(
      Uint8List.sublistView(
        small,
        sector * smallSize,
        (sector + 1) * smallSize,
      ),
    );
    sector = links.getUint32(sector * 4, Endian.little);
  }
  return Uint8List.sublistView(out.takeBytes(), 0, book.length);
}

class _Workbook {
  _Workbook(this.bytes) : data = ByteData.sublistView(bytes);
  final Uint8List bytes;
  final ByteData data;
  final _strings = <String>[];
  final _dateFormats = <int>{for (var i = 14; i <= 22; i++) i, 45, 46, 47};
  final _formats = <int>[];
  var _from1904 = false;

  int _u16(int at) => data.getUint16(at, Endian.little);
  int _u32(int at) => data.getUint32(at, Endian.little);

  List<List<String>> firstSheet() {
    final sheets = <int>[];
    for (var at = 0; at + 4 <= bytes.length;) {
      final type = _u16(at), length = _u16(at + 2), body = at + 4;
      at = body + length;
      switch (type) {
        case 0x0809 when _u16(body) != 0x0600:
          throw _unreadable; // Excel 95 or older
        case 0x002F:
          throw lockedWorkbook;
        case 0x0022:
          _from1904 = _u16(body) == 1;
        case 0x0085:
          if (bytes[body + 5] == 0) sheets.add(_u32(body)); // a worksheet
        case 0x041E:
          final text = _text(_u16(body + 2), body + 5, bytes[body + 4]);
          final plain = text.replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '');
          if (RegExp('[dy]', caseSensitive: false).hasMatch(plain)) {
            _dateFormats.add(_u16(body));
          }
        case 0x00E0:
          _formats.add(_u16(body + 2));
        case 0x00FC:
          final parts = [(body, body + length)];
          while (at + 4 <= bytes.length && _u16(at) == 0x003C) {
            parts.add((at + 4, at + 4 + _u16(at + 2)));
            at += 4 + _u16(at + 2);
          }
          _readStrings(parts);
        case 0x000A:
          at = bytes.length;
      }
    }
    for (final sheet in sheets) {
      final rows = _sheet(sheet);
      if (rows.isNotEmpty) return rows;
    }
    return const [];
  }

  String _text(int length, int at, int flags) => String.fromCharCodes([
    for (var i = 0; i < length; i++)
      flags & 1 == 0 ? bytes[at + i] : _u16(at + i * 2),
  ]);

  /// The shared strings. One that runs into the next part of the record
  /// starts there with a new byte saying how wide its letters are.
  void _readStrings(List<(int, int)> parts) {
    final count = _u32(parts.first.$1 + 4);
    var part = 0, at = parts.first.$1 + 8, end = parts.first.$2;
    void nextPart() {
      if (++part >= parts.length) throw _unreadable;
      (at, end) = parts[part];
    }

    void skip(int length) {
      var left = length;
      while (left > end - at) {
        left -= end - at;
        nextPart();
      }
      at += left;
    }

    for (var n = 0; n < count; n++) {
      if (at >= end) nextPart();
      var left = _u16(at);
      var wide = bytes[at + 2] & 1 != 0;
      final rich = bytes[at + 2] & 8 != 0, extra = bytes[at + 2] & 4 != 0;
      at += 3;
      var tail = 0;
      if (rich) {
        tail += _u16(at) * 4;
        at += 2;
      }
      if (extra) {
        tail += _u32(at);
        at += 4;
      }
      final units = <int>[];
      while (left > 0) {
        if (at >= end) {
          nextPart();
          wide = bytes[at++] & 1 != 0;
        }
        units.add(wide ? _u16(at) : bytes[at]);
        at += wide ? 2 : 1;
        left--;
      }
      skip(tail);
      _strings.add(String.fromCharCodes(units));
    }
  }

  List<List<String>> _sheet(int start) {
    final cells = <int, Map<int, String>>{};
    void put(int row, int column, String text) {
      if (text.isNotEmpty) (cells[row] ??= {})[column] = text;
    }

    (int, int)? formula;
    var first = true;
    for (var at = start; at + 4 <= bytes.length;) {
      final type = _u16(at), length = _u16(at + 2), body = at + 4;
      if (first && type != 0x0809) throw _unreadable;
      first = false;
      at = body + length;
      if (type == 0x000A) break;
      if (length < 6) continue;
      final row = _u16(body), column = _u16(body + 2);
      switch (type) {
        case 0x00FD:
          put(row, column, _strings[_u32(body + 6)]);
        case 0x0204:
          put(row, column, _text(_u16(body + 6), body + 9, bytes[body + 8]));
        case 0x0203:
          put(
            row,
            column,
            _numberText(
              data.getFloat64(body + 6, Endian.little),
              _u16(body + 4),
            ),
          );
        case 0x027E:
          put(
            row,
            column,
            _numberText(_packed(_u32(body + 6)), _u16(body + 4)),
          );
        case 0x00BD:
          for (var i = 0; body + 4 + i * 6 + 6 <= body + length - 2; i++) {
            final cell = body + 4 + i * 6;
            put(
              row,
              column + i,
              _numberText(_packed(_u32(cell + 2)), _u16(cell)),
            );
          }
        case 0x0006:
          if (_u16(body + 12) == 0xFFFF) {
            formula = bytes[body + 6] == 0 ? (row, column) : null;
          } else {
            put(
              row,
              column,
              _numberText(
                data.getFloat64(body + 6, Endian.little),
                _u16(body + 4),
              ),
            );
          }
        case 0x0207:
          if (formula case (final r, final c)) {
            put(r, c, _text(_u16(body), body + 3, bytes[body + 2]));
          }
          formula = null;
      }
    }
    final rows = cells.keys.toList()..sort();
    return [
      for (final r in rows)
        () {
          final filled = cells[r]!;
          final last = filled.keys.reduce((a, b) => a > b ? a : b);
          return [for (var c = 0; c <= last; c++) filled[c] ?? ''];
        }(),
    ];
  }

  double _packed(int rk) {
    final double value;
    if (rk & 2 != 0) {
      value = (rk.toSigned(32) >> 2).toDouble();
    } else {
      final wide = ByteData(8)..setUint32(4, rk & 0xFFFFFFFC, Endian.little);
      value = wide.getFloat64(0, Endian.little);
    }
    return rk & 1 != 0 ? value / 100 : value;
  }

  String _numberText(double value, int format) {
    if (format < _formats.length &&
        _dateFormats.contains(_formats[format]) &&
        value >= 1) {
      final days = value.floor() + (_from1904 ? 1462 : 0);
      return DateTime.utc(
        1899,
        12,
        30 + days,
      ).toIso8601String().substring(0, 10);
    }
    return plainNumber(value);
  }
}

/// A spreadsheet number as text, without the noise of binary fractions.
String plainNumber(double value) {
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.toStringAsFixed(0);
  }
  final paise = value.toStringAsFixed(2);
  return (double.parse(paise) - value).abs() < 1e-6 ? paise : '$value';
}

/// Decodes a bank's text file: UTF-8, or the Windows letters of older ones.
String decodeStatementText(Uint8List bytes) {
  if (bytes.length > 1 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    final data = ByteData.sublistView(bytes);
    return String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2)
        data.getUint16(i, Endian.little),
    ]);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}
