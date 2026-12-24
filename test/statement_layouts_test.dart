import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finance_app/data/statement_values.dart';
import 'package:finance_app/data/statements.dart';
import 'package:flutter_test/flutter_test.dart';

// Every statement here is made up. The column names follow each bank's own.

ReadStatement _file(String text, {bool card = false}) =>
    readStatementRows(readStatementCells(utf8.encode(text)), card: card);

List<Object> _rows(ReadStatement read) => [
  for (final l in read.lines) (l.date.day, l.description, l.signed),
];

Matcher _refuses(String reason) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(reason)),
);

typedef _Col = ({double x, bool right});
_Col _l(double x) => (x: x, right: false);
_Col _r(double x) => (x: x, right: true);

/// Places [rows] on pages as a PDF would: 8 pt text, 4 pt a letter. A cell
/// can have several lines.
List<PageWord> _pages(List<_Col> cols, List<List<List<String>>> pages) {
  final words = <PageWord>[];
  for (final (page, rows) in pages.indexed) {
    var y = 100.0;
    for (final row in rows) {
      var tallest = 1;
      for (final (c, cell) in row.indexed) {
        final lines = cell.split('\n');
        if (lines.length > tallest) tallest = lines.length;
        for (final (i, line) in lines.indexed) {
          var x = cols[c].right ? cols[c].x - line.length * 4 : cols[c].x;
          for (final word in line.split(' ')) {
            if (word.isNotEmpty) {
              words.add((
                page: page,
                left: x,
                right: x + word.length * 4,
                middle: y + i * 10,
                height: 8,
                text: word,
              ));
            }
            x += word.length * 4 + 2.2;
          }
        }
      }
      y += tallest * 10 + 8;
    }
  }
  return words;
}

void main() {
  group('values', () {
    test('dates are read day first and must exist', () {
      for (final text in [
        '05/11/2026',
        '05-11-26',
        '5.11.2026',
        '5 Nov 2026',
        '05-NOV-26',
        "05 Nov'26",
        'Nov 5, 2026',
        '2026-11-05',
        '05/11/2026 10:33:10',
        '05/11/2026| 10:33',
      ]) {
        expect(parseStatementDate(text), DateTime(2026, 11, 5), reason: text);
      }
      for (final text in ['31/02/2026', '11/25/2026', '1,234.00', '5 Nov']) {
        expect(parseStatementDate(text), isNull, reason: text);
      }
    });

    test('amounts keep their paise, sign and mark', () {
      const read = {
        '1,23,456.78': (12345678, null),
        '₹ 500': (50000, null),
        '-20.5': (-2050, -1),
        '(20.00)': (-2000, -1),
        '500.00(Dr)': (-50000, -1),
        '1,000.00 Cr': (100000, 1),
        '250.00 D': (-25000, -1),
        '+ C 5,000.00': (500000, 1),
        'Rs. 10': (1000, null),
      };
      for (final MapEntry(key: text, value: (paise, sign)) in read.entries) {
        final money = parseStatementMoney(text)!;
        expect(money.paise * (money.sign ?? 1), paise, reason: text);
        expect(money.sign, sign, reason: text);
      }
      for (final text in ['', '-', '1,23.00', '1.234', 'UPI', '-5.00 Cr']) {
        expect(parseStatementMoney(text), isNull, reason: text);
      }
    });
  });

  group('downloads', () {
    test('HDFC delimited text', () {
      final read = _file(
        '\n  Date     ,Narration      ,Value Dat,Debit Amount ,Credit Amount ,Chq/Ref Number ,Closing Balance\n'
        ' 03/11/26 ,UPI-TEA SHOP-tea@okaxis ,03/11/26 , 120.00 , 0.00 ,0000630000000001 , 880.00 \n'
        ' 04/11/26 ,SALARY ,04/11/26 , 0.00 , 5000.00 ,000000000000000 , 5880.00 \n',
      );
      expect(_rows(read), [
        (3, 'UPI-TEA SHOP-tea@okaxis 630000000001', -12000),
        (4, 'SALARY', 500000),
      ]);
      expect(read.lines.map((l) => l.hasStatementReference), [true, false]);
      expect(read.note, isNull);
    });

    test('SBI text saved as .xls', () {
      final read = _file(
        'Account Name\t:SAMPLE, PERSON\nAddress\t:1, A, B, C, D, E, F\n\n'
        'Txn Date\tValue Date\tDescription\tRef No./Cheque No.\t        Debit\tCredit\tBalance\t\n'
        '3 Nov 2026\t3 Nov 2026\tTO TRANSFER-UPI--\tTRANSFER TO 4897\t1,250.00\t \t8,750.00\t\n'
        '5 Nov 2026\t5 Nov 2026\tBY TRANSFER--\t\t \t250.00\t9,000.00\t\n'
        '**This is a computer generated statement\n',
      );
      expect(_rows(read), [
        (3, 'TO TRANSFER-UPI--', -125000),
        (5, 'BY TRANSFER--', 25000),
      ]);
    });

    test('Kotak CSV with a Dr or Cr beside the amount and the balance', () {
      final read = _file(
        'Account Statement\n\nSl. No.,Transaction Date,Value Date,Description,Chq / Ref No.,Amount,Dr / Cr,Balance,Dr / Cr\n'
        '1,03-11-2026 09:10:11,03-11-2026,"UPI/TEA, SNACKS",UPI-630000000001,"1,200.00",DR,"8,800.00",CR\n'
        '2,04-11-2026 09:10:11,04-11-2026,UPI/RETURN,UPI-630000000002,200.00,CR,"9,000.00",CR\n'
        '\nOpening balance,,"10,000.00"\nClosing balance,,"9,000.00"\n',
      );
      expect(_rows(read), [
        (3, 'UPI/TEA, SNACKS 630000000001', -120000),
        (4, 'UPI/RETURN 630000000002', 20000),
      ]);
    });

    test('card files list spending without a sign', () {
      final hdfc = _file(
        'Transaction type~|~Primary / Addon Customer Name~|~DATE~|~Description~|~AMT~|~Debit / Credit\n'
        'Domestic~|~SAMPLE~|~03/11/2026 00:00:00~|~SHOP, CHENNAI~|~1,250.00~|~\n'
        'Domestic~|~SAMPLE~|~04/11/2026 00:00:00~|~PAYMENT~|~5,000.00~|~Cr\n',
        card: true,
      );
      expect(hdfc.lines.map((l) => l.signed), [-125000, 500000]);
      final icici = _file(
        '"Accountno:","0000"\n"Date","Sr.No.","Transaction Details","Reward Point Header","Intl.Amount","Amount(in Rs)","BillingAmountSign"\n'
        '"03/11/2026","1001","SHOP","10","0","1250.00",""\n',
        card: true,
      );
      expect(icici.lines.single.signed, -125000);
      final minus = _file(
        'Date,Details,Amount\n03/11/2026,SHOP,100.00\n04/11/2026,REFUND,-40.00\n',
        card: true,
      );
      expect(minus.lines.map((l) => l.signed), [-10000, 4000]);
    });

    test('an Excel 97 workbook', () {
      final read = readStatementRows(
        readStatementCells(
          File('test/fixtures/made_up_statement.xls').readAsBytesSync(),
        ),
      );
      expect(read.note, isNull);
      expect(_rows(read), [
        (3, 'UPI-SHOP 0-shop0@okaxis-UTIB0000001 ₹ கடை 630000000000', 129900),
        (3, 'UPI-SHOP 1-shop1@okaxis-UTIB0000001 630000000001', -9900000),
        (5, 'UPI-SHOP 2-shop2@okaxis-UTIB0000001 630000000002', 25000),
      ]);
    });

    test('a damaged workbook gives a message, not a crash', () {
      final whole = File('test/fixtures/made_up_statement.xls')
          .readAsBytesSync();
      for (var length = 600; length < whole.length; length += 97) {
        expect(
          () => readStatementRows(
            readStatementCells(Uint8List.sublistView(whole, 0, length)),
          ),
          anyOf(returnsNormally, throwsFormatException),
        );
      }
      expect(
        () => readStatementCells(
          Uint8List.fromList([0x50, 0x4B, 3, 4, ...List.filled(40, 0)]),
        ),
        _refuses('Save it as CSV'),
      );
      expect(
        () => readStatementCells(utf8.encode('<html><table>')),
        _refuses('web page'),
      );
    });

    test('a plain amount for a bank needs a balance that proves it', () {
      expect(
        () => _file('Date,Details,Amount\n03/11/2026,A,100\n04/11/2026,B,50\n'),
        _refuses('money in or money out'),
      );
      final read = _file(
        'Date,Details,Amount,Balance\n,Opening balance,,1000\n'
        '03/11/2026,A,100,900\n04/11/2026,B,50,950\n',
      );
      expect(read.lines.map((l) => l.signed), [-10000, 5000]);
    });

    test('problems are pointed out instead of skipped', () {
      const head = 'Date,Particulars,Debit,Credit,Balance\n';
      expect(
        _file('${head}03/11/2026,A,100,,900\n04/11/2026,B,50,,700\n').note,
        contains("don't add up"),
      );
      expect(
        _file('${head}03/11/2026,A,100,,\n04/11/2026,B,,,\n').note,
        '1 dated row without an amount left out.',
      );
      expect(
        () => _file('${head}03/11/2026,A,100,,900\nsoon,B,50,,850\n'),
        _refuses('date on row 3'),
      );
      expect(
        () => _file('${head}03/11/2026,A,1OO.5,,900\n'),
        _refuses('amount on row 2'),
      );
      expect(
        () => _file('${head}03/11/2026,A,100,100,900\n'),
        _refuses('amount on row 2'),
      );
    });

    test(
      'a reference keeps its key across downloads, but not twice in one',
      () {
        const head = 'Date,Particulars,Ref No,Debit,Credit\n';
        const row = '03/11/2026,A,630000000001,100,\n';
        final one = _file('$head$row').lines.single;
        expect(
          _file('$head${row}04/11/2026,B,630000000002,5,\n').lines.first.key,
          one.key,
        );
        // A refund with the same reference is another payment.
        final refund = _file('${head}03/11/2026,A,630000000001,,100\n').lines;
        expect(refund.single.key, isNot(one.key));
        expect(
          _file('$head$row$row').lines.any((l) => l.hasStatementReference),
          isFalse,
        );
      },
    );

    test('an unknown layout is read once its columns are named', () {
      const text =
          'Grama Bank\nTarikh,Vivaram,Selavu,Varavu\n03/11/2026,TEA,20.00,\n04/11/2026,SALARY,,500.00\n';
      final cells = readStatementCells(utf8.encode(text));
      late UnknownStatement table;
      try {
        readStatementRows(cells);
        fail('should not know these columns');
      } on UnknownStatementLayout catch (e) {
        table = e.table;
      }
      expect(table.labels, ['Tarikh', 'Vivaram', 'Selavu', 'Varavu']);
      expect(table.samples, ['03/11/2026', 'TEA', '20.00', '500.00']);
      final read = readStatementRows(
        cells,
        columns: StatementColumns(
          headerRow: table.headerRow,
          date: 0,
          description: 1,
          moneyOut: 2,
          moneyIn: 3,
        ),
      );
      expect(read.lines.map((l) => l.signed), [-2000, 50000]);
      expect(() => _file('hello\nworld\n'), _refuses('No supported'));
    });
  });

  group('PDF pages', () {
    const hdfcColumns = [
      'Date',
      'Narration',
      'Chq./Ref.No.',
      'Value Dt',
      'Withdrawal Amt.',
      'Deposit Amt.',
      'Closing Balance',
    ];
    final hdfcAt = [
      _l(30),
      _l(80),
      _l(270),
      _l(350),
      _r(455),
      _r(515),
      _r(590),
    ];
    List<List<List<String>>> hdfc({String second = '49.00'}) => [
      [
        ['Statement of account'],
        hdfcColumns,
        [
          '03/11/26',
          'UPI-TEA SHOP-\ntea@okaxis\nMIN 12.50 OFF',
          '0000630000000001',
          '03/11/26',
          '1,200.00',
          '',
          '8,800.00',
        ],
        ['04/11/26', 'REFUND', '', '04/11/26', '', '200.00', '9,000.00'],
      ],
      [
        hdfcColumns,
        ['05/11/26', 'FEE', '', '05/11/26', second, '', '8,951.00'],
        ['STATEMENT SUMMARY :-'],
        ['10,000.00', '2', '1', '1,249.00', '200.00', '8,951.00'],
      ],
    ];

    test('wrapped narrations over two pages, checked by the balance', () {
      final read = readStatementPages(_pages(hdfcAt, hdfc()));
      expect(_rows(read), [
        (3, 'UPI-TEA SHOP- tea@okaxis MIN 12.50 OFF 630000000001', -120000),
        (4, 'REFUND', 20000),
        (5, 'FEE', -4900),
      ]);
      expect(read.note, isNull);
    });

    test('nothing is read when the balance disagrees or a digit is lost', () {
      for (final wrong in ['48.00', '4900', '']) {
        expect(
          () => readStatementPages(_pages(hdfcAt, hdfc(second: wrong))),
          _refuses('nothing was imported'),
          reason: wrong,
        );
      }
    });

    test('SBI prints the year under the day', () {
      final read = readStatementPages(
        _pages(
          [_l(30), _l(75), _l(120), _l(300), _r(420), _r(490), _r(560)],
          [
            [
              [
                'Txn Date',
                'Value\nDate',
                'Description',
                'Ref No./Cheque\nNo.',
                'Debit',
                'Credit',
                'Balance',
              ],
              [
                '10 Nov\n2026',
                '10 Nov\n2026',
                'TO TRANSFER-\nUPI/TEA',
                'TRANSFER TO\n4897',
                '20.00',
                '',
                '80.00',
              ],
              [
                '11 Nov\n2026',
                '11 Nov\n2026',
                'BY TRANSFER',
                '',
                '',
                '5.00',
                '85.00',
              ],
            ],
          ],
        ),
      );
      expect(_rows(read), [
        (10, 'TO TRANSFER- UPI/TEA', -2000),
        (11, 'BY TRANSFER', 500),
      ]);
      expect(read.lines.map((l) => l.date.year), [2026, 2026]);
    });

    test('Kotak puts Dr and Cr after one amount', () {
      final read = readStatementPages(
        _pages(
          [_l(30), _l(90), _r(460), _r(570)],
          [
            [
              ['Date', 'Narration', 'Withdrawal (Dr)/ Deposit (Cr)', 'Balance'],
              ['03-11-2026', 'TEA', '20.00(Dr)', '80.00(Cr)'],
              ['04-11-2026', 'BACK', '5.00(Cr)', '85.00(Cr)'],
              ['Total Withdrawal Amount', '', '20.00(Dr)', ''],
            ],
          ],
        ),
      );
      expect(_rows(read), [(3, 'TEA', -2000), (4, 'BACK', 500)]);
    });

    test('a card statement counts plain amounts as spending', () {
      final read = readStatementPages(
        _pages(
          [_l(30), _l(150), _r(430), _r(530)],
          [
            [
              ['DATE & TIME', 'TRANSACTION DESCRIPTION', 'REWARDS', 'AMOUNT'],
              ['03/11/2026| 10:33', 'CAFE 24 CHENNAI', '+ 12', 'C 1,250.00'],
              ['04/11/2026| 11:00', 'PAYMENT', '', '+ C 5,000.00'],
            ],
          ],
        ),
        card: true,
      );
      expect(_rows(read), [
        (3, 'CAFE 24 CHENNAI', -125000),
        (4, 'PAYMENT', 500000),
      ]);
      expect(read.note, contains('no running balance'));
    });

    test('a page without column names is refused', () {
      expect(
        () => readStatementPages(
          _pages(
            [_l(30), _l(90), _r(460)],
            [
              [
                ['03/11/2026', 'TEA', '20.00'],
              ],
            ],
          ),
        ),
        _refuses('No transaction table'),
      );
    });
  });
}
