import 'package:flutter/material.dart';

import '../../../application/app_controller.dart';
import '../../../application/dues.dart';
import '../../../domain/dues.dart';
import '../../../domain/month_plan.dart' show monthName;
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/appearance_picker.dart';
import '../../common/chosen_account.dart' show isLoanAccount;
import '../../common/page_tint.dart';
import '../../common/push_page.dart';
import '../../theme.dart' show monthYear;
import '../accounts/accounts_screen.dart';
import '../budgets/budgets_screen.dart';
import '../capture_inbox/capture_inbox_screen.dart';
import '../data_controls/data_controls.dart';
import '../debt_plan/debt_plan_screen.dart';
import '../debts/debts_screen.dart';
import '../dues/dues_screen.dart';
import '../backup_file/backup_file_screen.dart';
import '../earlier_copies/earlier_copies_screen.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../home_widgets/home_widgets_screen.dart';
import '../import_review/import_review.dart';
import '../lists/lists_screen.dart';
import '../month_plan/month_plan_screen.dart';
import '../payment_popup/payment_popup_screen.dart';
import '../planner/plan_hub.dart';
import '../planner/planner_screen.dart';
import '../reports/reports_screen.dart';
import '../setup/setup_screen.dart';
import '../start_pages/permissions_screen.dart';
import '../start_pages/tutorial_screen.dart';
import '../tag_settings/tag_settings_screen.dart';
import '../trackers/trackers_screen.dart';

/// Where a feature sits when all of them are listed.
enum FeatureGroup {
  money('Your money'),
  plan('Plan ahead'),
  owed('Borrowed and lent'),
  keep('Lists and records'),
  capture('Add automatically'),
  settings('Settings');

  const FeatureGroup(this.label);
  final String label;
}

/// One thing the app can do. Home, Plan, More and Find all read this list, so
/// a feature added here can be found everywhere and cannot be left hidden.
enum AppFeature {
  accounts(
    FeatureGroup.money,
    'Accounts',
    'Banks, cards, cash and investments',
    Icons.account_balance_outlined,
    Color(0xff3f6fc0),
    'bank card cash wallet balance investment fd rd deposit gold loan credit '
        'statement bill due minimum valuation mutual fund stock shares gain '
        'profit',
  ),
  statistics(
    FeatureGroup.money,
    'Statistics',
    'Spending, cash flow and net worth',
    Icons.bar_chart_rounded,
    Color(0xff7357b8),
    'reports charts graph trend spending income net worth outlook category',
  ),
  investments(
    FeatureGroup.money,
    'Investments',
    'What each investment earns',
    Icons.trending_up_rounded,
    Color(0xff2f8f63),
    'gain loss profit return share portfolio valuation gold fd rd deposit '
        'mutual fund sip stock graph chart',
  ),
  budgets(
    FeatureGroup.plan,
    'Budgets',
    'Set a limit for what you spend',
    Icons.pie_chart_outline_rounded,
    Color(0xffb9761a),
    'limit spending category month save overspend',
  ),
  monthPlan(
    FeatureGroup.plan,
    'Plan a month',
    'What comes in, what to pay and what is left',
    Icons.event_note_outlined,
    Color(0xff6f7d1e),
    'plan this next upcoming month salary income expected afford reminder '
        'budget money left',
  ),
  goals(
    FeatureGroup.plan,
    'Goals',
    'Save for a trip, a phone or a home',
    Icons.flag_outlined,
    Color(0xffc8456f),
    'save saving target trip gold purchase',
  ),
  dues(
    FeatureGroup.plan,
    'Dues',
    'Cards, EMIs and bills by date',
    Icons.event_available_outlined,
    Color(0xffb5533c),
    'credit card due date bill emi rent pay late overdue reminder statement '
        'renewal upcoming',
  ),
  bills(
    FeatureGroup.plan,
    'Planned payments',
    'Rent, bills and EMIs',
    Icons.event_note_outlined,
    Color(0xff2b7fb5),
    'bill rent emi due reminder schedule recurring transfer electricity',
  ),
  trackers(
    FeatureGroup.plan,
    'Subscriptions and refills',
    'Renewals, recharges and medicines',
    Icons.event_repeat_rounded,
    Color(0xff8450b5),
    'netflix ott recharge mobile internet medicine insurance renewal '
        'document gym membership supply',
  ),
  debts(
    FeatureGroup.owed,
    'Debts and loans',
    'People, EMIs and bank loans',
    Icons.handshake_outlined,
    Color(0xff2f8f63),
    'lent borrowed owe friend repay money udhaar emi home bike car vehicle '
        'personal interest principal',
  ),
  goldLoans(
    FeatureGroup.owed,
    'Gold loans',
    'Pledges, interest and renewals',
    Icons.diamond_outlined,
    Color(0xffb07a12),
    'pledge jewellery interest renewal payoff',
  ),
  debtPlan(
    FeatureGroup.owed,
    'Debt-free plan',
    'The fastest way to clear what you owe',
    Icons.trending_down_rounded,
    Color(0xff0f7a6c),
    'payoff prepay prepayment extra emi loan card interest clear close early '
        'snowball avalanche',
  ),
  lists(
    FeatureGroup.keep,
    'Lists',
    'Shopping and split bills',
    Icons.checklist_rounded,
    Color(0xff2f8f63),
    'shopping grocery split share trip group friends kitty pdf settle',
  ),
  warranties(
    FeatureGroup.keep,
    'Warranties',
    'Know when cover ends',
    Icons.verified_user_outlined,
    Color(0xff1c8c8c),
    'guarantee appliance phone cover expiry',
  ),
  receipts(
    FeatureGroup.keep,
    'Receipts',
    'Keep a photo of a bill',
    Icons.receipt_outlined,
    Color(0xffc9661c),
    'bill photo invoice proof',
  ),
  smsReview(
    FeatureGroup.capture,
    'SMS review',
    'Check payments found in bank SMS',
    Icons.mark_email_unread_outlined,
    Color(0xffb88614),
    'message bank sms detect notification scan',
  ),
  statementImport(
    FeatureGroup.capture,
    'Import bank statement',
    'Read a PDF, Excel or CSV file',
    Icons.upload_file_outlined,
    Color(0xff238a87),
    'bank statement pdf csv xlsx excel upload file',
  ),
  captureInbox(
    FeatureGroup.capture,
    'Payments to save',
    'Save caught payments in one tap',
    Icons.bolt_rounded,
    Color(0xff2f8f63),
    'upi capture inbox gpay phonepe paytm mail',
  ),
  paymentPopup(
    FeatureGroup.capture,
    'Payment pop-up',
    'Log UPI payments as they happen',
    Icons.notifications_active_outlined,
    Color(0xff5767b8),
    'upi gpay phonepe paytm notification automatic popup',
  ),
  setup(
    FeatureGroup.settings,
    'Set up accounts',
    'Tick your banks and cards, then type balances',
    Icons.checklist_rounded,
    Color(0xff3f6fc0),
    'start begin first new bank card balance onboarding many',
  ),
  tutorial(
    FeatureGroup.settings,
    'Tutorial',
    'See how to get started',
    Icons.play_circle_outline_rounded,
    PageTint.slate,
    'tour onboarding help',
  ),
  permissions(
    FeatureGroup.settings,
    'Permissions',
    'Manage bank SMS and notification access',
    Icons.phonelink_lock_rounded,
    PageTint.slate,
    'allow android settings payment alerts',
  ),
  tags(
    FeatureGroup.settings,
    'Categories & labels',
    'Make your own with an icon and colour',
    Icons.palette_outlined,
    Color(0xffb5487c),
    'category label tag custom icon colour color own rename hide',
  ),
  templates(
    FeatureGroup.settings,
    'Expense templates',
    'Add a usual expense in one tap',
    Icons.copy_all_outlined,
    Color(0xff268c88),
    'quick repeat usual tea bus favourite',
  ),
  rules(
    FeatureGroup.settings,
    'Category rules',
    'Choose the category for a shop once',
    Icons.rule_rounded,
    Color(0xff6b52b8),
    'category automatic shop merchant label',
  ),
  widgets(
    FeatureGroup.settings,
    'Home screen widgets',
    'Quick add, left to spend, dues and shopping',
    Icons.widgets_outlined,
    Color(0xff3d7d5a),
    'widget home screen launcher quick add shopping due left amounts',
  ),
  appearance(
    FeatureGroup.settings,
    'Appearance',
    'Light, dark or same as phone',
    Icons.contrast_rounded,
    Color(0xff7e57c2),
    'theme dark light mode colour',
  ),
  dataControls(
    FeatureGroup.settings,
    'Data and display',
    'App lock, Home cards and CSV export',
    Icons.lock_outline_rounded,
    Color(0xff3f6fc0),
    'lock fingerprint pin export csv delete dashboard display hide security',
  ),
  earlierCopies(
    FeatureGroup.settings,
    'Earlier copies',
    'Go back to how your records were',
    Icons.history_rounded,
    Color(0xff2f9e9a),
    'backup restore undo version history',
  ),
  backupFile(
    FeatureGroup.settings,
    'Backup file',
    'Keep your own copy, or bring one back',
    Icons.save_alt_rounded,
    Color(0xff3d7d5a),
    'backup restore export import file cloud sync save copy password',
  );

  const AppFeature(
    this.group,
    this.title,
    this.about,
    this.icon,
    this.color,
    this._words,
  );
  final FeatureGroup group;
  final String title;

  /// What it is for, shown until there is a status worth showing.
  final String about;
  final IconData icon;
  final Color color;
  final String _words;

  /// Whether every word typed starts a word that describes this feature.
  bool matches(String query) {
    final words = '$title $about ${group.label} $_words'.toLowerCase().split(
      RegExp('[^a-z0-9]+'),
    );
    return query
        .toLowerCase()
        .split(RegExp('[^a-z0-9]+'))
        .where((q) => q.isNotEmpty)
        .every((q) => words.any((w) => w.startsWith(q)));
  }

  /// False when this phone or book cannot use it.
  bool available(AppController app, {required bool onDevice}) => switch (this) {
    paymentPopup || permissions => onDevice,
    captureInbox => onDevice || app.capturesToReview.isNotEmpty,
    earlierCopies => app.earlierCopies != null,
    backupFile => app.transfer != null,
    goldLoans || debtPlan || monthPlan => app.workspace == 'me',
    _ => true,
  };

  /// What is going on there now, or [about] when nothing is.
  String status(AppController app, DateTime today) {
    String saved(PlanType type) => savedSummary(app, type) ?? about;
    return switch (this) {
      accounts => switch (app.activeAccounts.length) {
        0 => about,
        1 => '1 active',
        final n => '$n active',
      },
      budgets => budgetSummary(app, today),
      monthPlan => switch (app.monthPlans.waiting(today)) {
        null => about,
        final month => '${monthName(month.month)} isn’t planned yet',
      },
      goals => goalSummary(app),
      dues => switch (_late(app, today, everything: true)) {
        0 => switch (app.duesWithin(30, now: today).firstOrNull) {
          null => about,
          final next => 'Next: ${dueInWords(next.date, today).toLowerCase()}',
        },
        final n => '$n late',
      },
      bills => switch (_late(app, today)) {
        0 => billSummary(app),
        final n => '$n overdue',
      },
      trackers => trackerSummary(app, today),
      debts => switch (app.debts.where((d) => !d.isClosed).length +
          app.activeAccounts.where(isLoanAccount).length +
          app.items.where((i) => i.type == PlanType.loan && !i.done).length) {
        0 => about,
        final n => '$n active',
      },
      goldLoans => switch (app.goldLoans.where((l) {
        final owed = l.balance(today);
        return owed.principal + owed.interest > 0;
      }).length) {
        0 => about,
        final n => '$n active',
      },
      debtPlan => debtPlanSummary(app, today) ?? about,
      lists => listSummary(app),
      warranties => saved(PlanType.warranty),
      receipts => saved(PlanType.receipt),
      smsReview => switch (app.pendingReviewCount) {
        0 => about,
        final n => '$n waiting for you',
      },
      captureInbox => switch (app.capturesToReview.length) {
        0 => about,
        final n => '$n waiting for you',
      },
      templates => saved(PlanType.template),
      rules => saved(PlanType.rule),
      appearance => appearanceLabel(app.appearance),
      _ => about,
    };
  }

  /// [title] where a tile has half the width.
  String get shortTitle => switch (this) {
    trackers => 'Subscriptions',
    statementImport => 'Import statement',
    investments => 'Investments',
    _ => title,
  };

  /// [status] in a word or two, for the small label under a shortcut.
  String brief(AppController app, DateTime today) {
    final now = status(app, today);
    if (now != about && now.length <= 13) return now;
    return switch (this) {
      budgets => switch (app.budgets.length) {
        0 => 'Set limits',
        1 => '1 budget',
        final n => '$n budgets',
      },
      monthPlan => 'What is left',
      goals => 'Save up',
      trackers => 'Renewals',
      dues => 'By date',
      bills => 'Bills',
      debts => 'With people',
      debtPlan => 'Clear debts',
      lists => 'Shopping',
      statistics => monthYear(today),
      investments => 'Worth and holdings',
      statementImport => 'Statement',
      _ => group.label,
    };
  }

  /// Planned payments past their date. Tracked plans count in [trackers].
  /// With [everything], cards, tracked plans and renewals count too.
  static int _late(
    AppController app,
    DateTime today, {
    bool everything = false,
  }) => everything
      ? app
            .duesWithin(0, now: today, repeats: false)
            .where((d) => d.date.isBefore(DateUtils.dateOnly(today)))
            .length
      : app.items
            .where(
              (i) =>
                  i.type == PlanType.bill &&
                  !i.isTracked &&
                  !i.done &&
                  !app.planPastMaturity(i) &&
                  i.date != null &&
                  DateUtils.dateOnly(i.date!).isBefore(today),
            )
            .length;

  /// True when something there is late, over or waiting, so its tile stands out.
  bool needsYou(AppController app, DateTime today) => switch (this) {
    smsReview => app.pendingReviewCount > 0,
    captureInbox => app.capturesToReview.isNotEmpty,
    trackers => trackersWaiting(app, today) > 0,
    budgets => budgetsOver(app, today) > 0,
    monthPlan => app.monthPlans.waiting(today) != null,
    bills => _late(app, today) > 0,
    dues => _late(app, today, everything: true) > 0,
    _ => false,
  };

  void open(BuildContext context, AppController app) {
    void go(Widget page) => pushPage<void>(context, page);
    switch (this) {
      case accounts:
        go(const AccountsScreen());
      case statistics:
        go(const ReportsScreen());
      case investments:
        go(const ReportsScreen(tab: StatTab.investments));
      case budgets:
        go(const BudgetsScreen());
      case monthPlan:
        go(const MonthPlanScreen());
      case goals:
        openGoals(context);
      case dues:
        go(const DuesScreen());
      case bills:
        go(const PlannerScreen(PlanType.bill));
      case trackers:
        go(const TrackersScreen());
      case debts:
        go(const DebtsScreen());
      case goldLoans:
        go(const GoldLoansScreen());
      case debtPlan:
        go(const DebtPlanScreen());
      case lists:
        go(const ListsScreen());
      case warranties:
        go(const PlannerScreen(PlanType.warranty));
      case receipts:
        go(const PlannerScreen(PlanType.receipt));
      case smsReview:
        go(const ImportReview(sms: true));
      case statementImport:
        go(const ImportReview());
      case captureInbox:
        go(const CaptureInboxScreen());
      case paymentPopup:
        go(const PaymentPopupScreen());
      case setup:
        go(const SetupScreen());
      case tutorial:
        pushPage<bool>(context, const TutorialScreen());
      case permissions:
        pushPage<bool>(context, const PermissionsScreen());
      case tags:
        go(const TagSettingsScreen());
      case templates:
        go(const PlannerScreen(PlanType.template));
      case rules:
        go(const PlannerScreen(PlanType.rule));
      case widgets:
        go(const HomeWidgetsScreen());
      case appearance:
        showAppearancePicker(context, app);
      case dataControls:
        go(const DataControls());
      case earlierCopies:
        go(const EarlierCopiesScreen());
      case backupFile:
        go(const BackupFileScreen());
    }
  }
}

/// The feature a kind of plan belongs to.
AppFeature featureFor(PlanType type) => switch (type) {
  PlanType.bill => AppFeature.bills,
  PlanType.shopping => AppFeature.lists,
  PlanType.warranty => AppFeature.warranties,
  PlanType.investment => AppFeature.accounts,
  PlanType.loan => AppFeature.debts,
  PlanType.card => AppFeature.accounts,
  PlanType.template => AppFeature.templates,
  PlanType.rule => AppFeature.rules,
  PlanType.receipt => AppFeature.receipts,
};
