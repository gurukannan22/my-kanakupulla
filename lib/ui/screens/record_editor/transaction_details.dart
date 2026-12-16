import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import '../../../domain/ledger.dart';
import 'record_editor.dart';

/// Opens the full Record detail screen.
Future<void> showTransactionDetails(
  BuildContext context,
  LedgerTransaction t,
) =>
    Navigator.of(context)
        .push<void>(SnappyPageRoute(builder: (_) => RecordEditor(t)));
