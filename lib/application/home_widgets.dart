import 'dart:convert';

import '../domain/categories.dart';
import '../domain/home_board.dart';
import '../domain/ledger.dart';
import '../domain/lists.dart';
import 'app_controller.dart';
import 'device_services.dart';
import 'dues.dart';

extension HomeWidgetsBook on AppController {
  /// What the widgets show: always the private book, whichever one is open.
  Map<String, Object?> homeWidgetBoard(DateTime now, {required bool amounts}) {
    final records = ledger.transactionsFor('me');
    return homeBoard(
      now: now,
      amounts: amounts && showBalance,
      categories: [
        for (final name in usedCategories(
          records,
          TransactionKind.expense,
          now: now,
        ))
          if (!tags.hidesCategory(name)) name,
      ],
      repeat: lastExpense,
      budgets: budgetsFor('me'),
      records: records,
      dues: duesWithin(60, now: now, repeats: false, space: 'me'),
      lists: listsFor('me'),
      itemsOf: itemsForList,
    );
  }

  /// The latest expense that can be added again.
  LedgerTransaction? get lastExpense {
    LedgerTransaction? last;
    for (final t in ledger.transactionsFor('me')) {
      if (t.kind == TransactionKind.expense &&
          t.refundOf == null &&
          t.split == null &&
          t.balanceAdjustmentPaise == null &&
          t.postings.length == 2 &&
          t.status == RecordStatus.verified &&
          (last == null || t.date.isAfter(last.date))) {
        last = t;
      }
    }
    return last;
  }

  void applyWidgetTicks(Iterable<WidgetTick> ticks) {
    for (final tick in ticks) {
      final found = itemsForList(tick.list).where((i) => i.id == tick.item);
      final state = tick.ticked
          ? ShoppingItemState.picked
          : ShoppingItemState.pending;
      if (found.isEmpty || found.first.state == state) continue;
      setShoppingItemState(tick.list, tick.item, state);
    }
  }
}

/// Keeps the widgets the owner has added in step with the book.
class HomeWidgets {
  HomeWidgets(this._device);
  final DeviceServices _device;
  String? _sent;
  bool _busy = false, _again = false;

  /// Takes ticks made on a widget, then sends what changed. Nothing is sent
  /// while no widget is on the home screen.
  Future<void> sync(AppController app) async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        final state = await _device.widgetState();
        if (state.added.isEmpty) {
          if (_sent != '') await _device.clearWidgets(keepChoice: true);
          _sent = '';
          continue;
        }
        app.applyWidgetTicks(await _device.takeWidgetTicks());
        final board = jsonEncode(
          app.homeWidgetBoard(DateTime.now(), amounts: state.amounts),
        );
        if (board != _sent) await _device.showWidgetBoard(board);
        _sent = board;
      } while (_again);
    } finally {
      _busy = false;
    }
  }
}
