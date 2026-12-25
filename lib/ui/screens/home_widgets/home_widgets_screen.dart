import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../application/device_services.dart';
import '../../../application/home_widgets.dart';
import '../../../domain/home_board.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/menu_row.dart';
import '../../common/notice.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';

/// Adds a home screen widget and decides whether widgets may show amounts.
class HomeWidgetsScreen extends ConsumerStatefulWidget {
  const HomeWidgetsScreen({super.key});

  @override
  ConsumerState<HomeWidgetsScreen> createState() => _HomeWidgetsScreenState();
}

class _HomeWidgetsScreenState extends ConsumerState<HomeWidgetsScreen>
    with WidgetsBindingObserver {
  bool _amounts = false, _canAdd = false, _asked = false;
  Set<HomeWidget> _added = const {};

  DeviceServices? get _device => ref.read(deviceServicesProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_read());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android's own question about a new widget has just closed.
    if (state == AppLifecycleState.resumed) unawaited(_read());
  }

  Future<void> _read() async {
    final state = await _device?.widgetState();
    if (!mounted) return;
    setState(() {
      _asked = true;
      _amounts = state?.amounts ?? false;
      _canAdd = state?.canAdd ?? false;
      _added = state?.added ?? const {};
    });
  }

  Future<void> _setAmounts(bool on) async {
    setState(() => _amounts = on);
    await _device?.setWidgetAmounts(on);
    await _redraw();
  }

  Future<void> _redraw() async {
    final device = _device;
    if (device == null || !mounted) return;
    await HomeWidgets(device).sync(ref.read(bookControllerProvider));
  }

  Future<void> _add(HomeWidget widget) async {
    final messenger = ScaffoldMessenger.of(context);
    final asked = await _device?.addWidget(widget) ?? false;
    if (asked) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Hold an empty part of your home screen, then choose Widgets.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppController app = ref.watch(bookStateProvider).controller;
    return SubPage(
      title: 'Home screen widgets',
      subtitle: 'See and add things without opening the app.',
      children: [
        for (final (widget, icon, color, title, about) in const [
          (
            HomeWidget.add,
            Icons.add_rounded,
            Color(0xffa3300f),
            'Quick add',
            'Your most used categories, and repeat the last expense',
          ),
          (
            HomeWidget.left,
            Icons.pie_chart_outline_rounded,
            Color(0xffa8660c),
            'Left to spend',
            'What is left of the monthly budget, and for each day',
          ),
          (
            HomeWidget.due,
            Icons.event_outlined,
            Color(0xff2f78b0),
            'Due next',
            'Cards, EMIs, bills and gold loan renewals',
          ),
          (
            HomeWidget.shopping,
            Icons.checklist_rounded,
            Color(0xff2f8559),
            'Shopping list',
            'Tick items from the list you used last',
          ),
        ])
          MenuRow(
            icon: icon,
            color: color,
            title: title,
            subtitle: _added.contains(widget) ? 'On your home screen' : about,
            onTap: () => _add(widget),
          ),
        if (_asked && !_canAdd)
          const Padding(
            padding: EdgeInsets.only(top: K.s2),
            child: Notice(
              'To add one, hold an empty part of your home screen and choose '
              'Widgets.',
              icon: Icons.touch_app_outlined,
            ),
          ),
        const SizedBox(height: K.s4),
        const SectionTitle('Privacy'),
        SwitchListTile(
          title: const Text('Show amounts'),
          subtitle: Text(
            app.showBalance
                ? 'Anyone who sees your home screen can read them'
                : 'Hidden while balances are hidden in the app',
          ),
          value: _amounts,
          onChanged: _setAmounts,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Text(
            'Widgets always show names, such as a card or a shopping item.',
            style: K.small,
          ),
        ),
      ],
    );
  }
}
