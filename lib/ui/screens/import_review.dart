import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../../app_state.dart';
import '../../data/statements.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../data/sms_review.dart';

class ImportReview extends StatefulWidget {
  const ImportReview({super.key, this.sms = false});
  final bool sms;
  @override
  State<ImportReview> createState() => _ImportReviewState();
}

class _ImportReviewState extends State<ImportReview> {
  List<StatementLine> lines = [];
  String? account, error;
  String source = '';
  bool busy = false;
  Future<bool> read() async {
    setState(() {
      busy = true;
      error = null;
      lines = [];
    });
    try {
      if (widget.sms) {
        lines=await readSmsCandidates(askPermission:true);
        if(!mounted)return false;
        final app=AppScope.of(context);app.setSmsReview(app.autoSms,lines);
        source = 'SMS';
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['csv', 'xlsx', 'pdf'],
        );
        if (file == null) return false;
        if ((await file.length() ?? 8000001) > 8000000) {
          throw const FormatException('Choose a file smaller than 8 MB.');
        }
        final ext = file.extension?.toLowerCase() ?? '';
        final bytes = await file.readAsBytes();
        if (ext == 'pdf') {
          final text = await const MethodChannel('kanakupulla/pdf')
              .invokeMethod<String>('extract', bytes);
          lines = parsePdfText(text ?? '');
        } else {
          lines = await compute((data) => parseStatement(data.$1, data.$2), (
            ext,
            bytes,
          ));
        }
        source = file.name;
      }
      if (lines.isEmpty) error = 'No supported transactions found.';return true;
    } on FormatException catch (e) {
      error = e.message;
    } on PlatformException catch (e) {
      error = e.code == 'denied'
          ? 'SMS access declined. Enter transactions manually or import a statement.'
          : 'This import is unavailable on this device.';
    } catch (_) {
      error = 'Unable to read this file. Check the format and try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = app.repo.accountsFor('me');
    final selected =
        accounts.where((a) => a.id == account).firstOrNull ??
        accounts.firstOrNull;
    final entries = app.repo.transactionsFor('me');
    final shown=widget.sms?app.smsCandidates:lines;
    return SubPage(
      eyebrow: 'Personal records',
      title: widget.sms ? 'Review bank messages' : 'Review a statement',
      children: [
        Text(
          widget.sms
              ? 'Scan the last 30 days on this device. Only amounts, dates and direction appear here. Review the account before adding each payment.'
              : 'CSV and first-sheet XLSX files need Date (YYYY-MM-DD), Description and Amount columns. Use negative amounts for spending. Text PDFs need one date, description and signed amount per line.',
        ),
        DropdownButtonFormField(
          initialValue: selected?.id,
          decoration: const InputDecoration(labelText: 'Post to account'),
          items: [
            for (final a in accounts)
              DropdownMenuItem(value: a.id, child: Text(a.name)),
          ],
          onChanged: (v) => setState(() => account = v),
        ),
        FilledButton(
          onPressed: busy || selected == null ? null : read,
          child: Text(
            busy
                ? 'Reading…'
                : widget.sms
                ? 'Allow and scan messages'
                : 'Choose statement',
          ),
        ),
        if(widget.sms)SwitchListTile(title:const Text('Check for new alerts when I open the app'),value:app.autoSms,onChanged:busy?null:(on)async{if(!on){app.setSmsReview(false,[]);return;}final ok=await read();if(context.mounted&&ok)app.setSmsReview(true,lines);}),
        if (error != null) Notice(error!),
        for (final line in shown)
          Builder(
            builder: (_) {
              final tx = line.entry('me', selected!, widget.sms?'SMS':source);
              final exact =
                  (widget.sms&&app.smsRecorded(line)) || entries.any((e) => e.id == tx.id) ||
                  app.matchedImports.containsKey(tx.id);
              final candidates = entries
                  .where(
                    (e) =>
                        e.postings.first.accountId == selected.id &&
                        e.postings.first.amountPaise == line.signed &&
                        DateUtils.isSameDay(e.date, line.date),
                  )
                  .toList();
              final possible = candidates.isNotEmpty;
              return Card(
                child: ListTile(
                  title: Text(line.description),
                  subtitle: Text(
                    '${dayMonth(line.date)} · ${money(line.signed, showPaise: true)}${possible && !exact ? ' · Possible match' : ''}',
                  ),
                  onTap: !possible || exact
                      ? null
                      : () async {
                          final chosen = await showDialog<String>(
                            context: context,
                            builder: (c) => SimpleDialog(
                              title: const Text('Match existing record'),
                              children: [
                                for (final t in candidates)
                                  SimpleDialogOption(
                                    onPressed: () => Navigator.pop(c, t.id),
                                    child: Text('${t.title} · ${t.category}'),
                                  ),
                              ],
                            ),
                          );
                          final match = candidates
                              .where((e) => e.id == chosen)
                              .firstOrNull;
                          if (match != null && context.mounted) {
                            app.matchImport(tx.id, match, widget.sms?'SMS':source);
                          }
                        },
                  trailing: exact
                      ? const Icon(Icons.check)
                      : TextButton(
                          onPressed: () {
                            if (app.repo
                                .transactionsFor('me')
                                .any((e) => e.id == tx.id)) {
                              return;
                            }
                            app.addTransaction(tx);
                          },
                          child: Text(possible ? 'Add separately' : 'Approve'),
                        ),
                ),
              );
            },
          ),
      ],
    );
  }
}
