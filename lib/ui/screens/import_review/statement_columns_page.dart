import 'package:flutter/material.dart';

import '../../../domain/statement_columns.dart';
import '../../common/form_page.dart';
import '../../common/page_tint.dart';
import '../../common/section_title.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import '../explore/app_features.dart';

/// Asks which column of an unknown statement holds what. Pops the answer.
class StatementColumnsPage extends StatefulWidget implements TintedPage {
  const StatementColumnsPage(this.table, {super.key});
  final UnknownStatement table;

  @override
  Color pageTint(BuildContext context) => AppFeature.statementImport.color;

  @override
  State<StatementColumnsPage> createState() => _StatementColumnsPageState();
}

class _StatementColumnsPageState extends State<StatementColumnsPage> {
  final _form = GlobalKey<FormState>();
  int? _date, _description, _out, _into, _amount, _marker, _balance;
  String _error = '';

  void _done() {
    final chosen = [
      _date,
      _description,
      _out,
      _into,
      _amount,
      _marker,
      _balance,
    ].nonNulls;
    final error = _date == null || _description == null
        ? 'Choose the date and description'
        : _out == null && _into == null && _amount == null
        ? 'Choose where the amounts are'
        : _amount != null && (_out != null || _into != null)
        ? 'Use either one amount column or money out and in'
        : chosen.toSet().length != chosen.length
        ? 'Choose each column once'
        : '';
    if (error.isNotEmpty) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      StatementColumns(
        headerRow: widget.table.headerRow,
        date: _date!,
        description: _description!,
        moneyOut: _out,
        moneyIn: _into,
        amount: _amount,
        marker: _marker,
        balance: _balance,
      ),
    );
  }

  Widget _field(
    String label,
    int? value,
    ValueChanged<int?> choose, {
    bool optional = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: K.s3),
    child: SheetSelectField<int>(
      // -1 clears a choice.
      key: ValueKey('$label-$value'),
      value: value,
      labelText: label,
      hintText: optional ? 'Not in this file' : 'Choose a column',
      options: [
        if (optional)
          const SheetSelectOption(value: -1, label: 'Not in this file'),
        for (final (i, name) in widget.table.labels.indexed)
          SheetSelectOption(
            value: i,
            label: name,
            subtitle: widget.table.samples[i].isEmpty
                ? null
                : widget.table.samples[i],
          ),
      ],
      onChanged: (picked) => setState(() {
        choose(picked == -1 ? null : picked);
        _error = '';
      }),
    ),
  );

  @override
  Widget build(BuildContext context) => FormPage(
    formKey: _form,
    title: 'Name the columns',
    subtitle: 'This layout is new to the app. Say what each column holds.',
    saveLabel: 'Read statement',
    onSave: _done,
    error: _error,
    children: [
      _field('Date', _date, (v) => _date = v, optional: false),
      _field(
        'Description',
        _description,
        (v) => _description = v,
        optional: false,
      ),
      const SectionTitle(
        'Amounts',
        subtitle: 'Use money out and in, or one amount column.',
      ),
      const SizedBox(height: K.s2),
      _field('Money out (debit)', _out, (v) => _out = v),
      _field('Money in (credit)', _into, (v) => _into = v),
      _field('Amount', _amount, (v) => _amount = v),
      _field('Dr or Cr', _marker, (v) => _marker = v),
      _field('Balance', _balance, (v) => _balance = v),
    ],
  );
}
