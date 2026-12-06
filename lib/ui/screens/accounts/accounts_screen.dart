import 'package:flutter/material.dart';

import '../../../domain/ledger.dart';
import '../../common/account_tile_color.dart';
import '../../common/app_scope.dart';
import '../../common/bank_logo.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../add_account/add_account_screen.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final groups = [
      (
        'Personal',
        'me',
        app.ledger.accountsFor('me'),
        app.ledger.transactionsFor('me'),
      ),
      if (app.linked)
        (
          'Together',
          'together',
          app.ledger.accountsFor('together'),
          app.ledger.transactionsFor('together'),
        ),
    ];
    return SubPage(
      title: 'Accounts',
      children: [
        for (final (name, workspaceId, accounts, tx) in groups)
          for (final (label, selected) in [
            (name, accounts.where((a) => !a.archived && !app.isMatured(a))),
            ('Matured', accounts.where((a) => !a.archived && app.isMatured(a))),
            ('$name · Archived', accounts.where((a) => a.archived)),
          ])
            if (label == name || selected.isNotEmpty) ...[
              MenuGroup(
                title: label,
                children: [
                  for (final a in selected)
                    MenuRow(
                      icon: accountIcon(a.icon),
                      color: accountTileColor(a, accounts.indexOf(a)),
                      leading: switch (a.bankDetails?.bankName) {
                        final bank? => BankLogo(bank, size: 34, radius: 10),
                        null => null,
                      },
                      title: a.name,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AccountDetailScreen(
                            accountId: a.id,
                            workspaceId: workspaceId,
                          ),
                        ),
                      ),
                      value: MoneyLabel(
                        app.showBalance
                            ? money(accountBalance(a, tx))
                            : '₹ ••••',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
            ],
        OutlinedButton.icon(
          onPressed: () => openAddAccount(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add account'),
        ),
        const SizedBox(height: 14),
        const Notice(
          'Balances come from what you enter. No bank is connected.',
          icon: Icons.link_off_rounded,
        ),
      ],
    );
  }
}
