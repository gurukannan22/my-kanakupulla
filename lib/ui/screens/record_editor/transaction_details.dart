import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import '../../../domain/ledger.dart';
import '../entry_form/entry_form_screen.dart';

/// Opens a saved record on the record screen.
Future<void> showTransactionDetails(
  BuildContext context,
  LedgerTransaction t,
) =>
    Navigator.of(context)
        .push<void>(SnappyPageRoute(builder: (_) => EntryFormScreen.saved(t)));
