import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../../domain/tracked_services.dart';
import '../../common/account_identity.dart';
import '../../common/amount_field.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/form_page.dart';
import '../../common/full_date.dart';
import '../../common/notice.dart';
import '../../common/pill_choices.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import 'tracker_presentation.dart';
import '../../common/page_tint.dart';
import '../../common/adaptive_pair.dart';
import '../../common/section_title.dart';

const _cadences = {
  'Every month': (1, 0),
  'Every 28 days': (0, 28),
  'Every 84 days': (0, 84),
  'Every 3 months': (3, 0),
  'Every year': (12, 0),
  'Other days': (0, -1),
  'One time': (0, 0),
};

const _reminders = {
  'No reminder': null,
  'On the day': 0,
  '1 day before': 1,
  '3 days before': 3,
  '7 days before': 7,
  '30 days before': 30,
};

/// Adds or edits one tracked subscription, recharge, refill or renewal.
class TrackerForm extends ConsumerStatefulWidget implements TintedPage {
  const TrackerForm({super.key, this.existing, this.service, this.found});
  final PlannerItem? existing;
  final TrackedService? service;
  final FoundPayment? found;

  @override
  Color pageTint(BuildContext context) => AppFeature.trackers.color;

  @override
  ConsumerState<TrackerForm> createState() => _TrackerFormState();
}

class _TrackerFormState extends ConsumerState<TrackerForm> {
  final _form = GlobalKey<FormState>();
  late final PlannerItem? old = widget.existing;
  late final SupplyStock? _oldStock = old?.payment.stock;
  late var preset =
      old?.payment.preset ??
      widget.service?.preset ??
      PaymentPreset.subscription;
  late final _title = TextEditingController(
    text: old?.title ?? widget.found?.title ?? widget.service?.name,
  );
  late final _amount = TextEditingController(
    text: switch (old?.amount ?? widget.found?.amount ?? 0) {
      0 => '',
      final value => rupeeInput(value),
    },
  );
  late var _account = old?.account ?? widget.found?.account ?? '';
  late final _days = TextEditingController(
    text: _startDays > 0 ? '$_startDays' : '',
  );
  late String _cadence = _startCadence();
  late DateTime? _date = old != null
      ? (old!.payment.dateUnknown ? null : old!.date)
      : widget.found?.next;
  late final _logo = TextEditingController(
    text: old?.payment.logoUrl?.replaceFirst('https://', ''),
  );
  late var _autoPay = old?.payment.autoPay ?? false;
  late int? _remind = old == null ? 3 : old!.payment.remindDays;
  late final _left = TextEditingController(
    text: _oldStock == null
        ? ''
        : quantityText(_oldStock.leftOn(DateTime.now())),
  );
  late final _use = TextEditingController(
    text: _oldStock == null ? '1' : quantityText(_oldStock.perDay),
  );
  late final _pack = TextEditingController(
    text: _oldStock == null ? '' : quantityText(_oldStock.pack),
  );
  late final _unit = TextEditingController(
    text: _oldStock?.unit ?? widget.service?.unit,
  );

  int get _startDays =>
      old?.payment.everyDays ??
      widget.found?.everyDays ??
      widget.service?.everyDays ??
      0;

  String _startCadence() {
    final months =
        old?.interval ??
        widget.found?.interval ??
        widget.service?.interval ??
        1;
    if (_startDays > 0) {
      return switch (_startDays) {
        28 => 'Every 28 days',
        84 => 'Every 84 days',
        _ => 'Other days',
      };
    }
    return _cadences.entries
            .where((e) => e.value == (months, 0))
            .firstOrNull
            ?.key ??
        'Every month';
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _amount,
      _days,
      _logo,
      _left,
      _use,
      _pack,
      _unit,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  TrackerKind get _kind => trackerKindOf(preset) ?? TrackerKind.subscription;
  bool get _refill => _kind == TrackerKind.refill;
  int get _interval => _cadences[_cadence]!.$1;
  int get _everyDays => switch (_cadences[_cadence]!.$2) {
    -1 => int.tryParse(_days.text.trim()) ?? 0,
    final days => days,
  };

  bool _edited = false;

  /// The brand picked or saved, unless the name now says another one.
  TrackedService? get _brand {
    final picked = widget.service;
    return serviceForTitle(_title.text) ??
        serviceByKey(old?.payment.service) ??
        (picked != null && picked.isBrand ? picked : null);
  }

  /// The link whose logo is on screen. It follows the field only when typing
  /// ends, so half a website address is never looked up.
  late String? _shownLink = old?.payment.logoUrl;
  void _showLink() => setState(() => _shownLink = parseLogoLink(_logo.text));

  SupplyStock? get _stock {
    final left = parseQuantity(_left.text),
        use = parseQuantity(_use.text),
        pack = parseQuantity(_pack.text);
    if (left == null || use == null || pack == null || use == 0 || pack == 0) {
      return null;
    }
    // An unchanged count keeps its own start day, so reopening and saving
    // cannot move the finish date.
    final unchanged =
        _oldStock != null && left == _oldStock.leftOn(DateTime.now());
    final now = DateTime.now();
    return SupplyStock(
      left: unchanged ? _oldStock.left : left,
      perDay: use,
      pack: pack,
      countedOn: unchanged && use == _oldStock.perDay
          ? _oldStock.countedOn
          : DateTime(now.year, now.month, now.day),
      unit: _unit.text.trim(),
      reorderDays: _remind ?? 0,
      refills: _oldStock?.refills ?? 0,
    );
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = ref.read(bookStateProvider).controller;
    final stock = _refill ? _stock : null;
    final today = DateUtils.dateOnly(DateTime.now());
    final date = _refill ? stock!.reorderOn : _date;
    final unknown = date == null;
    final due = date ?? today;
    final note = old?.note ?? widget.found?.category ?? '';
    final item = PlannerItem(
      id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      workspace: old?.workspace ?? app.workspace,
      type: PlanType.bill,
      title: _title.text.trim(),
      amount: parseRupees(_amount.text) ?? 0,
      date: due,
      note: note.isEmpty || note == 'Other'
          ? preset.category ?? 'Subscriptions'
          : note,
      account: _account,
      interval: _refill ? 0 : _interval,
      anchorDay: old != null && old!.date == due ? old!.anchorDay : due.day,
      // A plan without a date stays closed until the date is known, so it
      // cannot enter the forecast or post by itself.
      done: unknown || (old != null && old!.done && !old!.payment.dateUnknown),
      payment: PlannedPayment(
        preset: preset,
        everyDays: _refill ? 0 : _everyDays,
        paymentsLeft: old?.payment.paymentsLeft,
        endDate: old?.payment.endDate,
        linkedListId: old?.payment.linkedListId,
        autoPay: !_refill && _autoPay,
        remindDays: _remind,
        dateUnknown: unknown,
        stock: stock,
        service: _brand?.key,
        logoUrl: parseLogoLink(_logo.text),
      ),
    );
    app.saveItem(item);
    final device = ref.read(deviceServicesProvider);
    if (_remind != null && !item.done) {
      device?.scheduleReminder(item).ignore();
    } else {
      device?.cancelReminder(item).ignore();
    }
    Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = app
        .paymentAccountsFor(old?.workspace ?? app.workspace, paying: true)
        .toList();
    final today = DateUtils.dateOnly(DateTime.now());
    final guess = _refill || _date != null
        ? null
        : guessRenewal(
            _title.text,
            app.transactions,
            interval: _interval,
            everyDays: _everyDays,
            today: today,
          );
    final stock = _refill ? _stock : null;
    final expires = _kind == TrackerKind.renewal || _cadence == 'One time';
    return FormPage(
      formKey: _form,
      title: old == null ? 'Track ${_title.text}'.trim() : 'Edit',
      subtitle: null,
      saveLabel: 'Save',
      onSave: _save,
      hasEdits: _edited,
      onChanged: () => setState(() => _edited = true),
      children: [
        Row(
          children: [
            ServiceLogo(
              preset: preset,
              service: _brand,
              logoUrl: _shownLink,
              size: 52,
            ),
            const SizedBox(width: K.s3),
            Expanded(
              child: TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.words,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  counterText: '',
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Enter a name.' : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: K.s3),
        AdaptivePair(
          top: true,
          primary: SheetSelectField<PaymentPreset>(
            value: preset,
            labelText: 'Type',
            options: [
              for (final p in PaymentPreset.values)
                if (trackerKindOf(p) case final kind?)
                  SheetSelectOption(
                    value: p,
                    label: p == PaymentPreset.ott ? 'Video or music' : p.label,
                    category: kind.label,
                  ),
            ],
            onChanged: (v) => setState(() {
              _edited = true;
              preset = v ?? preset;
            }),
          ),
          secondary: AmountField(
            controller: _amount,
            labelText: _refill ? 'Cost of one refill' : 'Amount',
            helperText: _kind == TrackerKind.renewal
                ? 'Leave empty if it is free'
                : null,
            validator: (v) {
              final value = parseRupees(
                v ?? '',
                allowZero: _kind == TrackerKind.renewal,
              );
              if ((v ?? '').trim().isEmpty) {
                return _kind == TrackerKind.renewal || _refill
                    ? null
                    : 'Enter the amount.';
              }
              return value == null || value < 0
                  ? 'Enter a valid amount.'
                  : null;
            },
          ),
        ),
        const SizedBox(height: K.s3),
        SheetSelectField<String>(
          value: accounts.any((a) => a.id == _account) ? _account : '',
          labelText: 'Paid from',
          options: [
            const SheetSelectOption(value: '', label: 'Decide when paying'),
            for (final LedgerAccount a in accounts)
              SheetSelectOption(
                value: a.id,
                label: a.name,
                searchText: a.bankDetails?.bankName,
                child: AccountLabel(a),
              ),
          ],
          onChanged: (v) => setState(() {
            _edited = true;
            _account = v ?? '';
          }),
        ),
        const SizedBox(height: K.s2),
        if (_refill) ...[
          const SectionTitle('Stock'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _quantity(_left, 'Left now', zero: true)),
              const SizedBox(width: K.s3),
              Expanded(
                child: TextFormField(
                  controller: _unit,
                  maxLength: 20,
                  decoration: const InputDecoration(
                    labelText: 'Unit',
                    hintText: 'tablets',
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: K.s3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _quantity(_use, 'Used each day')),
              const SizedBox(width: K.s3),
              Expanded(child: _quantity(_pack, 'One refill adds')),
            ],
          ),
          if (stock != null) ...[
            const SizedBox(height: K.s3),
            Notice(
              'Lasts until ${fullDate(stock.finishesOn)}. '
              'Buy more by ${fullDate(stock.reorderOn)}.',
              icon: Icons.event_available_outlined,
            ),
          ],
        ] else ...[
          const SectionTitle('How often you pay'),
          PillChoices(
            options: _cadences.keys.toList(),
            selected: _cadence,
            onSelected: (v) => setState(() {
              _edited = true;
              _cadence = v;
            }),
          ),
          if (_cadence == 'Other days') ...[
            const SizedBox(height: K.s3),
            TextFormField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Number of days',
                hintText: '56',
              ),
              validator: (v) {
                final days = int.tryParse((v ?? '').trim()) ?? 0;
                return days < 1 || days > 3650 ? 'Enter 1 to 3650 days.' : null;
              },
            ),
          ],
          const SizedBox(height: K.s5),
          CalendarDateField(
            label: expires ? 'Expires on' : 'Next payment',
            value: _date,
            initialDate: _date ?? guess?.next ?? today,
            clearTooltip: 'I don’t know the date',
            onClear: _date == null
                ? null
                : () => setState(() {
                    _edited = true;
                    _date = null;
                  }),
            onSelected: (v) => setState(() {
              _edited = true;
              _date = v;
            }),
          ),
          if (_date == null) ...[
            const SizedBox(height: K.s2),
            if (guess != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _edited = true;
                    _date = guess.next;
                  }),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: Text(
                    'Last paid ${fullDate(guess.lastPaid)}. '
                    'Use ${fullDate(guess.next)}',
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
                child: Text(
                  'Not sure? Save without it and add the date later.',
                  style: K.small,
                ),
              ),
          ],
          const SizedBox(height: K.s3),
          SwitchListTile(
            title: const Text('Charged automatically'),
            subtitle: const Text('UPI AutoPay, card or bank mandate'),
            value: _autoPay,
            onChanged: (v) => setState(() {
              _edited = true;
              _autoPay = v;
            }),
          ),
        ],
        const SizedBox(height: K.s4),
        SheetSelectField<int>(
          value: _remind ?? -1,
          labelText: _refill ? 'Remind me to buy' : 'Remind me',
          searchable: false,
          options: [
            for (final MapEntry(key: label, value: days) in _reminders.entries)
              SheetSelectOption(value: days ?? -1, label: label),
            if (!_reminders.containsValue(_remind))
              SheetSelectOption(value: _remind!, label: '$_remind days before'),
          ],
          onChanged: (v) => setState(() {
            _edited = true;
            _remind = v == null || v < 0 ? null : v;
          }),
        ),
        const SizedBox(height: K.s3),
        TextFormField(
          controller: _logo,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: 'Website or logo link',
            suffixIcon: Icon(Icons.link_rounded, color: K.muted),
            hintText: 'example.com',
            helperText: _brand == null
                ? 'Optional. Shows its logo here. The website address is '
                      'sent to a logo service once.'
                : 'Optional. Leave empty to use the ${_brand!.name} logo.',
          ),
          onFieldSubmitted: (_) => _showLink(),
          onTapOutside: (_) {
            FocusManager.instance.primaryFocus?.unfocus();
            _showLink();
          },
          validator: (v) =>
              (v ?? '').trim().isEmpty || parseLogoLink(v!) != null
              ? null
              : 'Enter a website such as example.com.',
        ),
      ],
    );
  }

  Widget _quantity(
    TextEditingController controller,
    String label, {
    bool zero = false,
  }) => TextFormField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label),
    validator: (v) {
      final value = parseQuantity(v ?? '');
      return value == null || value == 0 && !zero ? 'Enter a number.' : null;
    },
  );
}
