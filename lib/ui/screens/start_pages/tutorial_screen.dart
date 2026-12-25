import 'package:flutter/material.dart';

import '../../../domain/budget.dart';
import '../../common/budget_line.dart';
import '../../common/header_block.dart';
import '../../common/menu_row.dart';
import '../../common/page_tint.dart';
import '../../common/soft_button.dart';
import '../../common/sub_page.dart';
import '../../common/thumb_bar.dart';
import '../../theme.dart';

class TutorialScreen extends StatefulWidget implements TintedPage {
  const TutorialScreen({super.key});

  @override
  Color pageTint(BuildContext context) => PageTint.slate;

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  static const _steps = [
    (
      'Add a payment',
      'Tap Add, enter the amount and choose the account you paid from.',
    ),
    (
      'Catch payments',
      'Payment pop-up can pick up bank texts or payment app alerts for you to review.',
    ),
    (
      'Plan budgets and goals',
      'Set a spending limit and put money aside for a goal.',
    ),
    (
      'Plan Together',
      'Invite your partner if you want to. You choose which records and monthly totals to share.',
    ),
  ];

  int _step = 0;

  void _back() => setState(() => _step--);
  void _finish() => Navigator.pop(context, true);

  @override
  Widget build(BuildContext context) {
    final (title, description) = _steps[_step];
    final last = _step == _steps.length - 1;
    return PopScope<bool>(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const PageTitle('Tutorial'),
          leading: _step == 0 ? null : BackButton(onPressed: _back),
        ),
        bottomNavigationBar: SaveBar(
          label: last ? 'Done' : 'Next',
          onSave: last ? _finish : () => setState(() => _step++),
          beside: SoftButton(label: 'Skip', onPressed: _finish),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            key: ValueKey(_step),
            padding: const EdgeInsets.all(K.s5),
            children: [
              Semantics(
                liveRegion: true,
                header: true,
                child: Text(title, style: K.h2),
              ),
              const SizedBox(height: K.s2),
              Text(description, style: K.bodyStrong),
              const SizedBox(height: K.s5),
              ExcludeSemantics(child: _TutorialExample(step: _step)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TutorialExample extends StatelessWidget {
  const _TutorialExample({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) => Material(
    color: K.soft,
    borderRadius: BorderRadius.circular(K.rMd),
    clipBehavior: Clip.antiAlias,
    child: switch (step) {
      0 => const _ExampleFigure(label: 'Expense · Lunch', paise: 18000),
      1 => MenuRow(
        icon: Icons.notifications_active_rounded,
        title: 'Payment to review',
        subtitle: 'Tea shop · ${money(6000)}',
      ),
      2 => const Column(
        children: [
          BudgetLine(
            budget: Budget(
              id: 'example',
              workspaceId: 'me',
              title: 'Groceries',
              category: 'Groceries',
              limitPaise: 600000,
            ),
            spent: 240000,
            hidden: false,
          ),
          _ExampleFigure(
            label: 'Weekend trip',
            paise: 300000,
            note: 'Saved toward ₹8,000',
          ),
        ],
      ),
      _ => const _ExampleFigure(
        label: 'Together · Shared groceries',
        paise: 85000,
      ),
    },
  );
}

class _ExampleFigure extends StatelessWidget {
  const _ExampleFigure({required this.label, required this.paise, this.note});

  final String label;
  final int paise;
  final String? note;

  @override
  Widget build(BuildContext context) => HeaderBlock(
    first: false,
    padding: const EdgeInsets.all(K.s4),
    child: HeaderFigure(
      label: label,
      figure: Text(money(paise), style: K.heroAmount),
      note: note,
    ),
  );
}
