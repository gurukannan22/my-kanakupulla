import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../theme.dart';
import 'add_sheet.dart' show parseRupees;
import 'planner.dart' show confirmRemoval;

class RecordEditor extends StatefulWidget {
  const RecordEditor(this.record, {super.key});
  final LedgerTransaction record;
  @override
  State<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<RecordEditor> {
  late final t = widget.record;
  late final title = TextEditingController(text: t.title);
  late final category = TextEditingController(text: t.category);
  late final amount = TextEditingController(
    text:
        '${t.amountPaise ~/ 100}.${(t.amountPaise % 100).toString().padLeft(2, '0')}',
  );
  late DateTime date = t.date;
  late final labels = TextEditingController(text: t.labels.join(", "));
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    labels.dispose();
    title.dispose();
    category.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit transaction')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Description'),
              validator: (s) =>
                  (s ?? '').trim().isEmpty ? 'Enter a description' : null,
            ),
            TextFormField(
              controller: labels,
              decoration: const InputDecoration(
                labelText: "Labels, separated by commas",
              ),
            ),
            TextFormField(
              controller: category,
              decoration: const InputDecoration(labelText: 'Category'),
            ),
            TextFormField(
              controller: amount,
              enabled: t.postings.length == 2,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Amount (₹)'),
              validator: (s) {
                if (t.postings.length != 2) return null;
                return parseRupees(s ?? '') == null
                    ? 'Enter a positive amount'
                    : null;
              },
            ),
            ListTile(
              title: const Text('Date'),
              subtitle: Text('${dayMonth(date)} ${date.year}'),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: date.isBefore(DateTime(1900))
                      ? date
                      : DateTime(1900),
                  lastDate: date.isAfter(DateTime(2200))
                      ? date
                      : DateTime(2200),
                );
                if (d != null && mounted) setState(() => date = d);
              },
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                try {
                  app.revise(
                    t,
                    t.revised(
                      title: title.text.trim(),
                      category: category.text.trim(),
                      labels: labels.text
                          .split(",")
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toSet()
                          .toList(),
                      amount: t.postings.length == 2
                          ? parseRupees(amount.text)
                          : null,
                      date: date,
                      status: RecordStatus.verified,
                    ),
                  );
                } on StateError catch (e) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(e.message)));
                  return;
                }
                Navigator.pop(context);
              },
              child: const Text('Save transaction'),
            ),
            TextButton(
              onPressed: () async {
                if (await confirmRemoval(context) && context.mounted) {
                  try {
                    app.revise(t, null);
                  } on StateError catch (e) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(e.message)));
                    return;
                  }
                  Navigator.pop(context);
                }
              },
              child: const Text('Delete transaction'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<int?> amountDialog(
  BuildContext context,
  String title, {
  int? maximum,
  int? initial,
  String label = 'Amount (₹)',
  bool allowZero = false,
}) {
  if (maximum != null && maximum <= 0 && !allowZero) {
    return Future.value(null);
  }
  String value = initial == null
      ? ''
      : '${initial ~/ 100}.${(initial % 100).toString().padLeft(2, '0')}';
  String error = '';
  return showDialog<int>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (ctx, set) {
        void submit() {
          final parsed = allowZero && value.trim() == '0'
              ? 0
              : parseRupees(value);
          if (parsed == null || (maximum != null && parsed > maximum)) {
            set(
              () => error = maximum == null
                  ? 'Enter a positive amount'
                  : 'Enter up to ${money(maximum, showPaise: true)}',
            );
            return;
          }
          Navigator.pop(ctx, parsed);
        }

        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 20,
          ),
          title: Text(title),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (s) => value = s,
            onFieldSubmitted: (_) => submit(),
            decoration: InputDecoration(
              labelText: label,
              errorText: error.isEmpty ? null : error,
              errorMaxLines: 3,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Record')),
          ],
        );
      },
    ),
  );
}
