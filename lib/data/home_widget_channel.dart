import 'package:flutter/services.dart';

import '../domain/home_board.dart';

const _channel = MethodChannel('kanakupulla/app');

/// Null where there are no widgets, such as in tests.
Future<T?> _ask<T>(String method, [Object? argument]) async {
  try {
    return await _channel.invokeMethod<T>(method, argument);
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<({bool amounts, Set<HomeWidget> added, bool canAdd})>
widgetState() async {
  final state = await _ask<Map<Object?, Object?>>('widgetState');
  final added = state?['added'];
  return (
    amounts: state?['amounts'] == true,
    added: {
      for (final widget in HomeWidget.values)
        if (added is List && added.contains(widget.name)) widget,
    },
    canAdd: state?['canAdd'] == true,
  );
}

Future<void> setWidgetAmounts(bool show) => _ask<void>('widgetAmounts', show);

Future<void> showWidgetBoard(String board) => _ask<void>('widgetBoard', board);

Future<void> clearWidgets({bool keepChoice = false}) =>
    _ask<void>('widgetClear', keepChoice);

Future<List<WidgetTick>> takeWidgetTicks() async => [
  for (final tick in await _ask<List<Object?>>('widgetTicks') ?? const [])
    if (tick case {
      'list': final String list,
      'item': final String item,
      'ticked': final bool ticked,
    })
      (list: list, item: item, ticked: ticked),
];

Future<WidgetRequest?> takeWidgetRequest() async {
  final tapped = await _ask<Map<Object?, Object?>>('widgetOpened');
  final page = WidgetPage.values
      .where((p) => p.name == tapped?['page'])
      .firstOrNull;
  return page == null ? null : (page: page, value: '${tapped?['value'] ?? ''}');
}

Future<bool> addWidget(HomeWidget widget) async =>
    await _ask<bool>('widgetAdd', widget.name) ?? false;
