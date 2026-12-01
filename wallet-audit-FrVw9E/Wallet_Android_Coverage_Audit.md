# Wallet Android screen and flow audit

**Result: full manifest and packaged UI resource inventory for this build, with partial live coverage.**

The package identifies itself as Wallet 9.3.11 (version code 90176). The uploaded filename says 9.3.13. The two passes used Android APK metadata and the signed-in emulator. No transaction, account, budget, goal, or setting was saved or changed.

- APK SHA-256: `d127fe994587153a1fdae0d280a4a9522ac7e43f47c0f746c99ea5ec6cf12d48`
- Manifest activity and alias declarations: **187**. **167** use the Wallet package prefix.
- Compiled layout names: **871**. Menu names: **60**. XML names: **26**.
- Activities, layouts, and menus include SDK code, reusable components, and alternate states. They cannot serve as a denominator for user-facing flow coverage. The APK cannot enumerate every screen supplied by a server or conditionally enabled for a different account.

## Flow coverage

| Area | Live evidence | Additional APK evidence or unverified outcome |
| --- | --- | --- |
| Onboarding and profile | Welcome and sign-in before login; signed-in Home and profile settings after login | Email verification, setup variants, sign-out and recovery outcomes |
| Home and drawer | Accounts and Budgets & Goals; account grid, Records shortcut; drawer labels and switches | Dashboard card picker and arrangement, notifications actions, alternative account states |
| Transaction entry | Floating actions; calculator; account, category, currency and templates entry points; details form | Full template selection, receipt capture, record save, merge, split, and delete outcomes |
| Records | List, Search, account selection entry point, five period controls | Advanced filter editor, saved filters, bulk edit, grouped records, empty versus populated states |
| Accounts | Account list from Home and drawer, Cash detail, and add-account subtype picker | Account creation and subtypes, bank versus manual account branches, adjustments and archive outcomes |
| Budgets | Weekly, Monthly, Yearly, One-Time available in the overview | Budget create/editor, overview/records drilldown, forecasts, alerts and closed budgets |
| Goals | Active, Paused, Reached; reached list and paused empty state | Create/edit, distribute/remove savings, mark reached and deletion outcomes |
| Planned payments | List, search and sort entry points; All, Income, Expense and Transfer filters | Detail menu includes confirm, postpone and delete; standing orders and record binding |
| Debts | Overview, active state, and search entry point | Borrow/lend chooser, create from record, repayment records, record selection, balancer and save outcomes |
| Shopping and warranties | Shopping-list and warranty overviews | Item editor, reminder/share/create record; warranty linkage and expiry actions |
| Loyalty and rates | Loyalty cards and Currency rates overviews | Barcode capture/create/edit, shortcut creation, currency editing and live rate updates |
| Investments | Investment overview with account and period selectors | Holdings, cash and transaction variants; adding shares and external market data |
| Statistics | Drawer exposes Balance, Outlook, Cash-flow, Spending, Credit and Reports. Opened in the follow-up: Balance, Cash-flow, Credit, Outlook, Reports, Spending | Filters and alternate charts, data-dependent cases, and export outcomes |
| Group sharing and bank sync | Group overview and bank-selection entry point | Invite acceptance, member permissions, bank authorization, consent, KYC, provider errors and syncing |
| Settings | Settings landing, profile, accounts, categories, labels, templates and automatic rules listed | Options inventory below; each toggle, permission and persistence outcome remains a separate test |
| Other modules | Drawer exposes Help, Others, invite and external links | Import setup, export formats, invoice/order editors, Pay & Track permissions, widgets, subscriptions and external routes |

## Verification boundary

- Backend-dependent states include provider availability, paywalls, entitlement and consent, authentication and recovery, notification deep links, imports, rate updates, and account-role differences.
- Completing the write paths requires disposable data and a test account. Record mutations, bank links, checkout, invites, and permissions were left as unverified outcomes.
- This audit covers the Android package supplied here. It provides no evidence about iOS, web, or a different release.

## Observed navigation evidence

Verified section entries from the first pass: Bank Sync, Budgets, Currency rates, Debts, Goals, Group sharing, Home, Investments, Loyalty cards, Planned payments, Records, Settings, Shopping lists, Warranties.

The following excerpts contain Android view identifiers and allowlisted feature labels. They omit all account data.

```text
Home > account display settings com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, action_account_settings, fragment_portrait, vAccountsRecyclerView, vSectionTitle, vSectionCount, vChevron, vAccountIcon, vAccountIconImage, vTitle, vBalance, divider, vAddAccountLink
  Accounts
  Cash
  Add account
  Credit card
Home > Budgets & Goals com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, tab_layout, fragment_portrait, view_pager, vScroll, vSections, card, vBackground, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, image_3dot, frame_content, content_layout, text_header, text_budget_name, text_budget_amount, progress, arrow, legend, legend_in_limit, cta_flow, btn_cta_left, btn_cta_right, layout, vImageIcon, text_name, vTextAmount, text_percentage, vArrowIcon, vProgress
  Home
  Accounts
  Goals
Records > Search com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, action_search, search_bar, search_edit_frame, search_plate, search_src_text, fragment_portrait, vRecordListHeader, vTextDate, vTextAmount, vCanvasScrollView, vRecyclerView, vEmptyState, vLayoutWrapper, vIcon, vTextTitle, vTextSubtitle, bottomSheetCard, layoutBottomSheet, drag_handle, layoutBottomSheetContent, bottomSheetContentWrapper, view_pager_swipe, toggleGroup, button_7_days, button_30_days, button_12_weeks, button_6_months, button_1_year, indicator, button_account_wrapper, button_account_select, vTextTitleName, compose_view
  Accounts
Goals > Paused com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, tab_layout, fragment_portrait, vViewPager, vCanvas, vRecyclerView, vEmptyState, vLayoutWrapper, vIcon, vTextTitle, vTextSubtitle, compose_view
  Goals
  Active
  Paused
  Reached
Goals > Reached com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, tab_layout, fragment_portrait, vViewPager, vCanvas, vRecyclerView, vImageViewIcon, vTitleContainer, vName, vTextViewReached, vTextViewAmount, compose_view
  Goals
  Active
  Paused
  Reached
Drawer labels: ['Goals', 'Try our new app ShareCost', 'Shopping lists', 'Warranties', 'Loyalty cards', 'Currency rates', 'Group sharing', 'Others', 'Dark mode', 'Hide Amounts', 'Invite friends', 'Follow us', 'Help', 'Settings', 'Active plan', 'Bank Sync', 'Home', 'Accounts', 'Records', 'Investments', 'Statistics', 'Balance', 'Outlook', 'Cash-flow', 'Spending', 'Credit', 'Reports', 'Debts']
```

```text
Statistics > Balance com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, fragment_portrait, tab_layout, view_pager, vRecyclerView, card, vBackground, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, divider, button_img_share, frame_content, left_view, text_period, total_amount, vLayoutChange, vTextChangeTitle, vTextChange, chart, label, amount, card_view_progress, progress, bottomSheetCard, layoutBottomSheet, drag_handle, layoutBottomSheetContent, bottomSheetContentWrapper, view_pager_swipe, toggleGroup, button_7_days, button_30_days, button_12_weeks, button_6_months, button_1_year, indicator, button_account_wrapper, button_account_select, vTextTitleName
  Statistics
  Balance
  Accounts
Statistics > Outlook com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, fragment_portrait, tab_layout, view_pager, vRecyclerView, card, vBackground, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, divider, button_img_share, frame_content, left_view, text_period, total_amount, chart, label, amount, card_view_progress, progress, bottomSheetCard, layoutBottomSheet, drag_handle, layoutBottomSheetContent, bottomSheetContentWrapper, view_pager_swipe, toggleGroup, button_7_days, button_30_days, button_12_weeks, button_6_months, button_1_year, indicator, button_account_wrapper, button_account_select, vTextTitleName
  Statistics
  Balance
  Savings
  Accounts
Statistics > Cash-flow com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, fragment_portrait, tab_layout, view_pager, vRecyclerView, card, vBackground, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, divider, button_img_share, frame_content, left_view, text_period, total_amount, vLayoutChange, vTextChangeTitle, vTextChange, chart, label, amount, card_view_progress, vSpendingToggleGroup, bottomSheetCard, layoutBottomSheet, drag_handle, layoutBottomSheetContent, bottomSheetContentWrapper, view_pager_swipe, toggleGroup, button_7_days, button_30_days, button_12_weeks, button_6_months, button_1_year, indicator, button_account_wrapper, button_account_select, vTextTitleName
  Statistics
  Balance
  Income
  Expenses
  Accounts
Statistics > Spending com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, fragment_portrait, tab_layout, view_pager, vRecyclerView, card, vBackground, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, divider, button_img_share, frame_content, left_view, text_period, total_amount, vLayoutChange, vTextChangeTitle, vTextChange, vSpendingToggleGroup, pieChartView, trendText, legendLayout, firstLabelText, bottomSheetCard, layoutBottomSheet, drag_handle, layoutBottomSheetContent, bottomSheetContentWrapper, view_pager_swipe, toggleGroup, button_7_days, button_30_days, button_12_weeks, button_6_months, button_1_year, indicator, button_account_wrapper, button_account_select, vTextTitleName
  Statistics
  Categories
  Labels
  Accounts
Statistics > Credit com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, fragment_portrait, tab_layout, view_pager, vRecyclerView, card, vBackground, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, divider, button_img_share, frame_content, left_view, text_period, vTextRatio, vProgressBar, vTextFractionLabel, vTextFractionAmount, vTextTotalLabel, vTextTotalAmount, chart, label, amount, view_mark_top, view_mark_bottom, card_view_progress, text_legend_left, text_legend_right, bottomSheetCard, layoutBottomSheet, drag_handle, layoutBottomSheetContent, bottomSheetContentWrapper, view_pager_swipe, toggleGroup, button_7_days, button_30_days, button_12_weeks, button_6_months, button_1_year, indicator, button_account_wrapper, button_account_select, vTextTitleName
  Statistics
  Accounts
Statistics > Reports com.droid4you.application.wallet/.activity.MainActivity
UI IDs: action_bar_root, content, main_root, drawer_layout, coord_layout, appbar, collapsingToolbarLayout, vToolbar, fragment_portrait, tab_layout, view_pager, vRecyclerView, card, vBackground, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, divider, button_img_share, frame_content, left_view, text_period, layout_report, text_reports_incomecount, text_reports_expensecount, text_reports_avgdayincome, text_reports_avgdayexpense, text_reports_avgincome, text_reports_avgexpense, text_reports_sumincome, text_reports_sumexpense, cash_flow, total_amount, vLayoutChange, vTextChangeTitle, vTextChange, view_report_envelope, textLabelIncome, text_income_amount, text_income_diff, layout_report_content_income, layout_super_envelope_row, vIconEnvelope, text_envelope_name, text_envelope_amount, text_envelope_amount_diff, textLabelExpenses, text_expenses_amount, text_expenses_diff, layout_report_content_expenses, bottomSheetCard, layoutBottomSheet, drag_handle, layoutBottomSheetContent, bottomSheetContentWrapper, view_pager_swipe, toggleGroup, button_7_days, button_30_days, button_12_weeks, button_6_months, button_1_year, indicator, button_account_wrapper, button_account_select, vTextTitleName
  Statistics
  Income
  Expenses
  Cash flow
  Accounts
Accounts > Cash detail com.droid4you.application.wallet/.modules.accounts.AccountDetailActivity
UI IDs: action_bar_root, content, layout_toolbar, vToolbar, menu_edit, frame_layout, vCanvasScrollView, vRecyclerView, card, vBackground, frame_content, vCard, vIconAccountType, vTextAccountName, vTextState, left_view, text_period, total_amount, adjustAmount, vLayoutChange, vTextChangeTitle, vTextChange, view_card_header, relative_content, content_text, text_title, vLayoutSubtitle, text_subtitle, divider, vRecordWrapper, layout_base, layout, vIconView, vImageView, vLayoutIcon, vImageIconView, vTextTitle, vTextAmount, vTextSubTitle, vTextDate, view_divider, vIconSecondary, vTextDescription, vFabAddItem
  Cash
  Savings
Accounts > Add account type com.droid4you.application.wallet/.modules.accounts.AccountSubTypeSelectionActivity
UI IDs: action_bar_root, content, layout_toolbar, vToolbar, frame_layout, scroll_view, vLayoutAccountConnect, layout_account_connect, flow_title, text_title, text_subtitle, text_detail_2, image_icon, vLayoutAccountGeneral, vLayoutAccountImport, badge
  Bank Sync
```

## Manifest inventory

```text
activity: com.android.billingclient.api.ProxyBillingActivity
activity: com.android.billingclient.api.ProxyBillingActivityV2
activity: com.droid4you.application.wallet.DispatcherActivity
activity: com.droid4you.application.wallet.activity.AdCrossroadActivity
activity: com.droid4you.application.wallet.activity.AlertsActivity
activity: com.droid4you.application.wallet.activity.AllMessagesActivity
activity: com.droid4you.application.wallet.activity.BarCodeActivity
activity: com.droid4you.application.wallet.activity.BiometricAuthActivity
activity: com.droid4you.application.wallet.activity.BlogPostPromoActivity
activity: com.droid4you.application.wallet.activity.BoardPromoActivity
activity: com.droid4you.application.wallet.activity.BudgetsValuePropositionActivity
activity: com.droid4you.application.wallet.activity.CategorizationConfirmationActivity
activity: com.droid4you.application.wallet.activity.CategoryFeedbackEducationActivity
activity: com.droid4you.application.wallet.activity.CategoryQuickEditEducationActivity
activity: com.droid4you.application.wallet.activity.CreateFirstAccountActivity
activity: com.droid4you.application.wallet.activity.CustomBarCodeCaptureActivity
activity: com.droid4you.application.wallet.activity.DevPurposeActivity
activity: com.droid4you.application.wallet.activity.EnableBiometricAuthActivity
activity: com.droid4you.application.wallet.activity.EnterPremiumDialog
activity: com.droid4you.application.wallet.activity.EnterPremiumDialogBoard
activity: com.droid4you.application.wallet.activity.EnvelopeCategoryChooserActivity
activity: com.droid4you.application.wallet.activity.FilterActivity
activity: com.droid4you.application.wallet.activity.FilterListActivity
activity: com.droid4you.application.wallet.activity.HowToStartActivity
activity: com.droid4you.application.wallet.activity.InvestmentsValuePropositionActivity
activity: com.droid4you.application.wallet.activity.LoginActivity
activity: com.droid4you.application.wallet.activity.LoyaltyCardActivity
activity: com.droid4you.application.wallet.activity.MagicRulesValuePropositionActivity
activity: com.droid4you.application.wallet.activity.MainActivity
activity: com.droid4you.application.wallet.activity.NewFeatureActivity
activity: com.droid4you.application.wallet.activity.OnboardingSuccessActivity
activity: com.droid4you.application.wallet.activity.PlacePickerActivity
activity: com.droid4you.application.wallet.activity.PremiumPromoActivity
activity: com.droid4you.application.wallet.activity.ReceiptViewActivity
activity: com.droid4you.application.wallet.activity.ReceiptsViewActivity
activity: com.droid4you.application.wallet.activity.RecordDetailActivity
activity: com.droid4you.application.wallet.activity.ReplicationServiceActivity
activity: com.droid4you.application.wallet.activity.RestApiActivity
activity: com.droid4you.application.wallet.activity.RestartActivity
activity: com.droid4you.application.wallet.activity.SecurityActivity
activity: com.droid4you.application.wallet.activity.ShareCostPromoActivity
activity: com.droid4you.application.wallet.activity.SplitTransactionActivity
activity: com.droid4you.application.wallet.activity.StyleActivity
activity: com.droid4you.application.wallet.activity.WebAppPromoActivity
activity: com.droid4you.application.wallet.activity.WhatsNewActivity
activity: com.droid4you.application.wallet.activity.email_sign_in.EmailSignInActivity
activity: com.droid4you.application.wallet.activity.email_sign_in.EmailSignInEmailSentActivity
activity: com.droid4you.application.wallet.activity.email_sign_in.EmailSignInErrorActivity
activity: com.droid4you.application.wallet.activity.email_sign_in.EmailSignInProcessingActivity
activity: com.droid4you.application.wallet.activity.email_verification.EmailVerificationActivity
activity: com.droid4you.application.wallet.activity.email_verification.EmailVerificationConfirmedActivity
activity: com.droid4you.application.wallet.activity.email_verification.EmailVerificationErrorActivity
activity: com.droid4you.application.wallet.activity.email_verification.EmailVerificationProcessingActivity
activity: com.droid4you.application.wallet.activity.email_verification.EmailVerificationSuccessActivity
activity: com.droid4you.application.wallet.activity.email_verification.EmailVerificationUpdateActivity
activity: com.droid4you.application.wallet.activity.onboarding.OnboardingActivity
activity: com.droid4you.application.wallet.component.add_record.NewRecordActivity
activity: com.droid4you.application.wallet.component.gdpr.GdprSettingsActivity
activity: com.droid4you.application.wallet.component.gdpr.GdprTermsActivity
activity: com.droid4you.application.wallet.component.imports.ImportActivateActivity
activity: com.droid4you.application.wallet.component.imports.ImportItemListActivity
activity: com.droid4you.application.wallet.component.imports.ImportRecordListActivity
activity: com.droid4you.application.wallet.component.imports.ImportSettingsActivity
activity: com.droid4you.application.wallet.component.onboarding.OnboardingActivity
activity: com.droid4you.application.wallet.component.web.WebViewActivity
activity: com.droid4you.application.wallet.modules.accounts.AccountDetailActivity
activity: com.droid4you.application.wallet.modules.accounts.AccountMultiPickerActivity
activity: com.droid4you.application.wallet.modules.accounts.AccountPickerActivity
activity: com.droid4you.application.wallet.modules.accounts.AccountSubTypeSelectionActivity
activity: com.droid4you.application.wallet.modules.accounts.AddAccountTypeActivity
activity: com.droid4you.application.wallet.modules.accounts.CreateAccountActivityOld
activity: com.droid4you.application.wallet.modules.accounts.InvestmentAccountDetailActivity
activity: com.droid4you.application.wallet.modules.accounts.InvestmentTrackingSelectionActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.BankConnectActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.BankConnectionFailedActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.BankPickerActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.BankSelectActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.ConnectedBankAccountsSelectActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.HowWorkBankSyncActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.KYCActivity
activity: com.droid4you.application.wallet.modules.banksync.activity.OAuthConfirmActivity
activity: com.droid4you.application.wallet.modules.billing.BillingActivity
activity: com.droid4you.application.wallet.modules.billing.BillingVariantsActivity
activity: com.droid4you.application.wallet.modules.billing.BillingWorkaroundActivity
activity: com.droid4you.application.wallet.modules.billing.WelcomePremiumActivity
activity: com.droid4you.application.wallet.modules.budgets.BudgetActivity
activity: com.droid4you.application.wallet.modules.budgets.BudgetAmountEditActivity
activity: com.droid4you.application.wallet.modules.budgets.BudgetSwipeActivity
activity: com.droid4you.application.wallet.modules.budgets.ClosedBudgetsActivity
activity: com.droid4you.application.wallet.modules.budgets.detail.BudgetDetailActivity
activity: com.droid4you.application.wallet.modules.category.EnvelopeCategoryPickerActivity
activity: com.droid4you.application.wallet.modules.category.EnvelopeEditActivity
activity: com.droid4you.application.wallet.modules.cf_management.CFManagementDetailActivity
activity: com.droid4you.application.wallet.modules.contacts.ContactDetailActivity
activity: com.droid4you.application.wallet.modules.contacts.ContactFormActivity
activity: com.droid4you.application.wallet.modules.contacts.ContactPickerActivity
activity: com.droid4you.application.wallet.modules.dashboard.StatisticCardPickerActivity
activity: com.droid4you.application.wallet.modules.debts.DebtActivity
activity: com.droid4you.application.wallet.modules.debts.DebtBasedOnRecordActivity
activity: com.droid4you.application.wallet.modules.debts.DebtCreateBorrowChooseActivity
activity: com.droid4you.application.wallet.modules.debts.DebtNewRecordActivity
activity: com.droid4you.application.wallet.modules.debts.DebtRecordsActivity
activity: com.droid4you.application.wallet.modules.debts.DebtSelectInitialRecordActivity
activity: com.droid4you.application.wallet.modules.debts.DebtSelectRecordsActivity
activity: com.droid4you.application.wallet.modules.goals.ui.GoalCreateActivity
activity: com.droid4you.application.wallet.modules.goals.ui.GoalCreateSampleActivity
activity: com.droid4you.application.wallet.modules.goals.ui.GoalDetailActivity
activity: com.droid4you.application.wallet.modules.goals.ui.GoalDistributeSavingsActivity
activity: com.droid4you.application.wallet.modules.goals.ui.GoalEditActivity
activity: com.droid4you.application.wallet.modules.goals.ui.GoalRemoveSavingsActivity
activity: com.droid4you.application.wallet.modules.integrations.unavailable.BankProviderRestrictionsActivity
activity: com.droid4you.application.wallet.modules.investments.AddSharesActivity
activity: com.droid4you.application.wallet.modules.investments.AssetsListActivity
activity: com.droid4you.application.wallet.modules.investments.AvailableCashListActivity
activity: com.droid4you.application.wallet.modules.investments.CryptoPickerActivity
activity: com.droid4you.application.wallet.modules.investments.ExchangePickerActivity
activity: com.droid4you.application.wallet.modules.investments.InvestmentAccountsActivity
activity: com.droid4you.application.wallet.modules.investments.SymbolPickerActivity
activity: com.droid4you.application.wallet.modules.invoices.CreateInvoiceActivity
activity: com.droid4you.application.wallet.modules.invoices.EditInvoiceActivity
activity: com.droid4you.application.wallet.modules.invoices.InvoiceDetailActivity
activity: com.droid4you.application.wallet.modules.labels.LabelPickerActivity
activity: com.droid4you.application.wallet.modules.magic_rules.ApplyRuleActivity
activity: com.droid4you.application.wallet.modules.magic_rules.CreateMagicRuleInfoActivity
activity: com.droid4you.application.wallet.modules.magic_rules.MagicRuleFormActivity
activity: com.droid4you.application.wallet.modules.magic_rules.MagicRuleListActivity
activity: com.droid4you.application.wallet.modules.magic_rules.MagicRuleTypeChooserActivity
activity: com.droid4you.application.wallet.modules.orders.OrderDetailActivity
activity: com.droid4you.application.wallet.modules.orders.OrderPickerActivity
activity: com.droid4you.application.wallet.modules.orders.OrdersFormActivity
activity: com.droid4you.application.wallet.modules.pay_and_track.PayAndTrackAccessGrantedActivity
activity: com.droid4you.application.wallet.modules.pay_and_track.PayAndTrackAccessNotGrantedActivity
activity: com.droid4you.application.wallet.modules.pay_and_track.PayAndTrackCheckActivity
activity: com.droid4you.application.wallet.modules.pay_and_track.PayAndTrackPropositionActivity
activity: com.droid4you.application.wallet.modules.pay_and_track.PayAndTrackSettingsActivity
activity: com.droid4you.application.wallet.modules.payments.PaymentEditFormActivity
activity: com.droid4you.application.wallet.modules.planned_payments.PlannedPaymentDetailActivity
activity: com.droid4you.application.wallet.modules.planned_payments.PlannedPaymentPicker
activity: com.droid4you.application.wallet.modules.planned_payments.PlannedPaymentsBindingActivity
activity: com.droid4you.application.wallet.modules.planned_payments.StandingOrdersActivity
activity: com.droid4you.application.wallet.modules.records.RecordMissingFieldsEditActivity
activity: com.droid4you.application.wallet.modules.records.RecordsGroupActivity
activity: com.droid4you.application.wallet.modules.records.RecordsPickerActivity
activity: com.droid4you.application.wallet.modules.settings.AboutActivity
activity: com.droid4you.application.wallet.modules.settings.AccountActivity
activity: com.droid4you.application.wallet.modules.settings.AccountListActivity
activity: com.droid4you.application.wallet.modules.settings.CategoryActivity
activity: com.droid4you.application.wallet.modules.settings.CategoryListActivity
activity: com.droid4you.application.wallet.modules.settings.CockpitSettingsActivity
activity: com.droid4you.application.wallet.modules.settings.CurrencyActivity
activity: com.droid4you.application.wallet.modules.settings.CurrencyListActivity
activity: com.droid4you.application.wallet.modules.settings.InvestmentAccountActivity
activity: com.droid4you.application.wallet.modules.settings.LabelActivity
activity: com.droid4you.application.wallet.modules.settings.LabelListActivity
activity: com.droid4you.application.wallet.modules.settings.OrdersSettingsActivity
activity: com.droid4you.application.wallet.modules.settings.SettingsActivity
activity: com.droid4you.application.wallet.modules.settings.UserProfileSettingsActivity
activity: com.droid4you.application.wallet.modules.sharing.AddGroupUserActivity
activity: com.droid4you.application.wallet.modules.sharing.UserGroupConfigActivity
activity: com.droid4you.application.wallet.modules.sharing.UserGroupPermissionActivity
activity: com.droid4you.application.wallet.modules.sharing.UserGroupPermissionDetailActivity
activity: com.droid4you.application.wallet.modules.shoppinglist.ShoppingListActivity
activity: com.droid4you.application.wallet.modules.shoppinglist.ShoppingListAddItemActivity
activity: com.droid4you.application.wallet.modules.shoppinglist.ShoppingListNewActivity
activity: com.droid4you.application.wallet.modules.templates.TemplateActivity
activity: com.droid4you.application.wallet.modules.templates.TemplateListActivity
activity: com.droid4you.application.wallet.notifications.internal.NotificationHandlingActivity
activity: com.droid4you.application.wallet.widget.BasicWidgetConfigureActivity
activity: com.droid4you.application.wallet.widget.QuickAddWidgetConfigureActivity
activity: com.facebook.CustomTabActivity
activity: com.facebook.CustomTabMainActivity
activity: com.facebook.FacebookActivity
activity: com.google.android.gms.auth.api.signin.internal.SignInHubActivity
activity: com.google.android.gms.common.api.GoogleApiActivity
activity: com.google.android.libraries.places.widget.AutocompleteActivity
activity: com.google.android.libraries.places.widget.BasicPlaceAutocompleteActivity
activity: com.google.android.libraries.places.widget.PlaceAutocompleteActivity
activity: com.google.android.libraries.places.widget.internal.placedetails.photoviewer.PlacesLightboxActivity
activity: com.google.android.play.core.common.PlayCoreDialogWrapperActivity
activity: com.journeyapps.barcodescanner.CaptureActivity
activity: com.moe.pushlibrary.activities.MoEActivity
activity: com.moengage.inapp.internal.activity.MoEInAppActivity
activity: com.moengage.pushbase.activities.PushClickDialogTracker
activity: com.moengage.pushbase.activities.PushTracker
activity: com.moengage.pushbase.internal.activity.PermissionActivity
activity: com.moengage.sdk.debugger.MoEDebuggerActivity
activity: com.yalantis.ucrop.UCropActivity
```

## Settings preference keys

```text
root
customUserProfile
payment_plan_change
category_general
customBoardCockpit
customAccount
customCategory
customLabels
customTemplate
customOrders
customFilter
customMagicRules
customCurrency
pref_another_category
button_enter_notification_centre
preferences_reminder
check_preferences_notify_account_balances
check_preferences_notify_unconfirmed_records
check_preferences_notify_budgets
check_preferences_notify_planned_payments
check_preferences_notify_debts
check_preferences_notify_import
check_preferences_notify_blog_posts
check_preferences_notify_income
button_enter_currency_section
check_preferences_currency_rate_update
check_preferences_notify_currency_rate_update
customSecurity
preferences_useSecurity
preferences_useFingerprint
advanced_settings
check_preferences_use_decimals
preferences_selectLastModule
preferences_firstdayofmonth
preferences_gdpr_consents
about
```

## APK menu inventory

```text
activity_account_detail
activity_debt_select_records
activity_menu
drawer_menu
gen_ai_options_menu
group_manage_menu
group_user_manage_menu
menu_account_module
menu_automatic_rules
menu_billing
menu_cf_management_detail
menu_cf_management_item
menu_cockpit_settings
menu_contacts
menu_debt_records
menu_debts
menu_delete
menu_envelope_category
menu_goals_detail
menu_goals_detail_reached
menu_goals_edit
menu_home_screen_analytics
menu_home_screen_timeline
menu_import_item_list_activity
menu_import_settings_activity
menu_invoice_detail
menu_invoice_module
menu_kyc
menu_label_picker
menu_limit
menu_limit_detail
menu_list_module
menu_loyalty_card
menu_loyalty_card_module
menu_module_planned_payments
menu_notifications
menu_order_detail
menu_orders_settings
menu_overview_multi_edit
menu_pay_and_track_settings
menu_place_picker
menu_planned_payment_item
menu_record_detail
menu_records
menu_reecords_group
menu_save
menu_search
menu_search_only
menu_shopping_list
menu_standing_order_detail
menu_wallet_accounts
menu_wallet_life_item
menu_warranty
moe_debugger_share_menu
new_record_activity_menu
photo_more_menu
review_more_menu
search_view
ucrop_menu_activity
user_profile_settings_menu
```

## APK layout inventory

```text
abc_action_bar_title_item
abc_action_bar_up_container
abc_action_menu_item_layout
abc_action_menu_layout
abc_action_mode_bar
abc_action_mode_close_item_material
abc_activity_chooser_view
abc_activity_chooser_view_list_item
abc_alert_dialog_button_bar_material
abc_alert_dialog_material
abc_alert_dialog_title_material
abc_cascading_menu_item_layout
abc_dialog_title_material
abc_expanded_menu_layout
abc_list_menu_item_checkbox
abc_list_menu_item_icon
abc_list_menu_item_layout
abc_list_menu_item_radio
abc_popup_menu_header_item_layout
abc_popup_menu_item_layout
abc_screen_content_include
abc_screen_simple
abc_screen_simple_overlay_action_mode
abc_screen_toolbar
abc_search_dropdown_item_icons_2line
abc_search_view
abc_select_dialog_material
abc_tooltip
about_activity
about_tab_feature
about_tab_section_title
activity_account_selection_old
activity_account_sub_type_selection
activity_ad_crossroad
activity_add_account_type
activity_add_group_user
activity_apply_rule
activity_assets_list
activity_available_cash_list
activity_bank_connect
activity_bank_connection
activity_bank_connection_failed
activity_bank_integration_oauth
activity_bank_picker
activity_bank_suggestion
activity_bank_unavailable
activity_bar_code
activity_base
activity_base_canvas
activity_base_picker_with_most_frequent
activity_base_toolbar
activity_billing
activity_billing_special_offer
activity_billing_variants
activity_billing_workaround
activity_biometric_auth
activity_board_enter_trial_dialog
activity_budget_amount_edit
activity_budget_detail
activity_budget_swipe
activity_capture_code
activity_cash_balance
activity_categorization_confirmation
activity_category
activity_category_feedback_education
activity_category_quick_edit_education
activity_closed_budgets
activity_cockpit_settings
activity_connected_bank_accounts_select
activity_contact_detail
activity_contact_picker
activity_create_invoice
activity_currency
activity_debt_based_on_record
activity_debt_create_borrow_choose
activity_debt_new_record
activity_debt_records
activity_debt_select_initial_record
activity_debt_select_records
activity_debts_module
activity_dev_purpose
activity_edit_invoice
activity_email_sign_in
activity_email_sign_in_result
activity_email_verification
activity_email_verification_processing
activity_email_verification_result
activity_email_verification_update
activity_enable_biometrics
activity_enter_trial_dialog
activity_envelope_category
activity_envelope_edit
activity_envelope_edit_2
activity_gdpr_settings
activity_gdpr_terms
activity_goal_create_sample
activity_goal_detail
activity_goal_distribute_savings
activity_group_permission
activity_how_to_start
activity_import_activate
activity_import_item_list
activity_import_settings
activity_investment_account_detail
activity_investment_tracking_selection
activity_investments_accounts
activity_kyc
activity_label_picker
activity_landing_page
activity_list_category
activity_login
activity_magic_rule_info
activity_magic_rule_type_chooser
activity_moe_debugger
activity_moe_rich_landing
activity_new_feature
activity_new_record
activity_new_record_content
activity_onboarding
activity_onboarding_board
activity_onboarding_create_account
activity_onboarding_finished
activity_onboarding_overview
activity_order_picker
activity_orders_settings
activity_pager_education_base
activity_pay_and_track_access_result
activity_pay_settings
activity_place_picker
activity_planned_payment_binding
activity_planned_payment_detail
activity_premium_promo
activity_receipt_view
activity_receipts_view
activity_record_detail
activity_records_group
activity_replication_service
activity_rest_api
activity_select_currency
activity_settings
activity_shopping_list
activity_shopping_list_add_item
activity_shopping_list_new
activity_split_transaction
activity_standing_orders
activity_statistic_card_picker
activity_style
activity_support_module
activity_supported_banks
activity_test
activity_test2
activity_transaction_picker
activity_user_group_config
activity_user_group_permission_detail
activity_user_group_sharing_status
activity_user_profile_settings
activity_user_profile_settings_content
activity_web
activity_welcome_premium
activity_whats_new
activity_xsell_promo_landing_page
amu_info_window
amu_text_bubble
amu_webview
autocomplete_activity
autocomplete_fullscreen
autocomplete_google_maps_attribution
autocomplete_no_matching_results
autocomplete_prediction_item
autocomplete_search_bar
basicwidget_configure
billing_advanced_detail_view
bottom_sheet_budget_card_order
bottom_sheet_calendar_module
bottom_sheet_categorization
bottom_sheet_cf_management
bottom_sheet_contacts
bottom_sheet_custom_budget
bottom_sheet_investments_statistics
bottom_sheet_orders
bottom_sheet_planned_payments
bottom_sheet_sales_plan
browser_actions_context_menu_page
browser_actions_context_menu_row
budget_detail_card_header
budget_detail_merge_forecast
budget_detail_merge_forecast_breakdown
budget_detail_merge_last_periods
calculator_numbers
calendar_date_picker_dialog
calendar_date_picker_header_view
calendar_date_picker_selected_date
calendar_date_picker_view_animator
calendar_year_label_text_view
canvas_budget_detail_overview_content
card_proposition
chart_layout
chip_component_view
cma_dialog
com_facebook_activity_layout
com_facebook_device_auth_dialog_fragment
com_facebook_login_fragment
com_facebook_smart_device_dialog_fragment
com_facebook_sso_noapp_dialog
com_facebook_tooltip_bubble
consumer_alert
content_goal_create
content_record_detail
custom_dialog
dashboard_account_item
dashboard_add_account
dashboard_no_planned_payments
dashboard_widget_overview_with_checkbox
date_picker_dialog
date_picker_view
debt_card_content
design_bottom_navigation_item
design_bottom_sheet_dialog
design_layout_snackbar
design_layout_snackbar_include
design_layout_tab_icon
design_layout_tab_text
design_menu_item_action_area
design_navigation_item
design_navigation_item_header
design_navigation_item_separator
design_navigation_item_subheader
design_navigation_menu
design_navigation_menu_item
design_text_input_end_icon
design_text_input_start_icon
dialog_color_item
dialog_color_selector
dialog_edit_budget
dialog_edit_view
dialog_pp_settings
dialog_progress_circular
dialog_recycler_view
dialog_view_split_transaction
dispatcher_activity
divider
empty_screen_button
empty_time_zone_item
envelope_edit_dialog
ev_charging_option_item
expand_button
expanded_open_hours_item
expiration_picker_dialog
expiration_picker_view
export_report_layout
export_row_overview
fab_menu
filter_dialog
fingerprint_dialog_layout
fragment_bank_integration_finish
fragment_billing_checkmarks
fragment_billing_value_based
fragment_budget_detail_overview
fragment_budget_detail_records
fragment_budget_overview
fragment_budget_tab
fragment_buy_premium_onboarding
fragment_emotional_analytics
fragment_envelope_category
fragment_home_feed
fragment_import
fragment_login
fragment_record_detail
fragment_record_form_first
fragment_record_form_second
fragment_report_envelopes
fragment_wallet_accounts
fragment_wallet_life_web
fuel_option_item
hms_picker_dialog
hms_picker_view
home_divider
image_frame
ime_base_split_test_activity
ime_secondary_split_test_activity
include_fab_mini
include_fab_togle
include_layout_budget_progress
include_module_active_filter
include_toolbar_with_just_spinner
include_toolbar_with_spinner
info_icon_view
item_account_group_sharing
item_asset_transaction
item_available_cash
item_bank
item_billing_btn
item_billing_dash
item_billing_detail_item_view
item_billing_simple
item_blank_space
item_budget
item_budget_card_order
item_budget_cardview
item_budget_one_time
item_budget_overview
item_budget_overview_skeleton
item_budget_overview_type
item_category_search_empty
item_category_small
item_category_whats_new
item_chip
item_chip_filter
item_closed_budget
item_cockpit_settings
item_contact_group_perm_fading
item_contact_group_perm_normal
item_contact_permission_group
item_contact_small
item_debt_select_records
item_divider
item_drawer_switch_custom
item_empty_search
item_empty_state
item_exchange_search
item_follow_us
item_footer_warranty
item_form_divider
item_goal
item_goal_icon
item_goal_reached
item_goal_sample
item_grouped_records_widget
item_guest_in_sharing_group
item_header_group_sharing
item_icon_vh
item_import_account
item_import_account_create_account
item_import_account_list
item_import_item
item_label_small
item_last_update
item_loading
item_material_button
item_module_group_sharing
item_multi_select
item_notification
item_photo_card
item_planned_payment
item_portfolio_empty
item_portfolio_header
item_portfolio_row
item_record_radio_button
item_record_view_simple
item_select
item_selection_card
item_show_more
item_so_calendar_widget
item_symbol_search
item_user_group
item_wallet_account
item_wallet_account_add_link
item_wallet_account_add_type
item_wallet_account_archived
item_wallet_account_section_header
item_wallet_account_section_header_simple
item_whats_new
item_whats_new_content
keyboard
keyboard_right_drawable
keyboard_right_drawable_with_header
keyboard_text
keyboard_text_with_header
keyboard_with_header
labelbar_overview
layout_activity_invoice_detail
layout_bank_account_item
layout_banks_widget
layout_billing_buttons
layout_billing_links
layout_billing_social_proof
layout_billing_star_description
layout_bottom_sheet
layout_bottom_sheet_filter
layout_budgets_value_proposition_page_1
layout_cf_module_detail
layout_chart_marker_three
layout_circle_initials
layout_connected_bank_account_item
layout_education_page_1
layout_education_page_2
layout_education_page_3
layout_email_verification_card
layout_envelope_icon
layout_follow_us
layout_fullscreen_loading
layout_game_edu_card
layout_import_complete_dialog
layout_import_preview
layout_import_settings
layout_import_settings_title_row
layout_information_dialog
layout_investments_value_proposition_page_1
layout_investments_value_proposition_page_2
layout_investments_value_proposition_page_3
layout_investments_value_proposition_page_4
layout_invoice_edit_item
layout_invoice_item
layout_keyboard
layout_life_time_licence
layout_linear_vertical
layout_list_item_bank
layout_magic_rules_value_proposition_page_1
layout_magic_rules_value_proposition_page_2
layout_magic_rules_value_proposition_page_3
layout_module_budgets
layout_module_calendar
layout_module_contacts
layout_module_home_screen
layout_module_invoices
layout_module_orders
layout_module_records
layout_module_statistics
layout_no_group_sharing
layout_no_group_sharing_small
layout_no_internet_connection
layout_ok_cancel_buttons
layout_onboarding_page_1
layout_onboarding_page_1_board
layout_onboarding_page_2
layout_onboarding_page_2_board
layout_onboarding_page_3
layout_onboarding_page_3_board
layout_onboarding_page_4
layout_onboarding_page_4_board
layout_onboarding_page_5
layout_onboarding_page_5_board
layout_onboarding_page_6
layout_order_budget
layout_order_detail
layout_pay_and_track_card
layout_pay_and_track_proposition_page_1
layout_pay_and_track_proposition_page_2
layout_pay_and_track_proposition_page_3
layout_pay_and_track_proposition_page_4
layout_payment_form
layout_progress_dialog
layout_rating_widget
layout_recycler_bottom_sheet
layout_sales_plan_module
layout_share
layout_step
layout_tabbed_module
layout_tabbed_module_cf_plan
layout_tip_of_day_card
layout_toolbar
layout_video_content
layout_widget_welcome_wallet_now
layout_with_canvas_empty
layout_with_canvas_plain
layout_with_recycler_view
layout_with_recycler_view_and_fab
legal_disclosures_dialog
list_activity
list_header_view
list_item_group_member
list_item_note
list_item_report_envelopes
list_item_report_super_envelopes
list_recycler_overview
list_view_custom_category
list_view_envelope_multi_select
list_view_most_freqent
list_view_most_freqent_item
list_view_super_envelope
loyaltycardlistview
m3_alert_dialog
m3_alert_dialog_actions
m3_alert_dialog_title
m3_auto_complete_simple_item
m3_button_group_overflow_button
m3_navigation_menu_divider
m3_navigation_menu_subheader
m3_overflow_linear_layout_overflow_button
m3_side_sheet_dialog
m3expressive_alert_dialog
m3expressive_alert_dialog_title
main_layout
material_chip_input_combo
material_clock_display
material_clock_display_divider
material_clock_period_toggle
material_clock_period_toggle_land
material_clockface_textview
material_clockface_view
material_drawer
material_drawer_compact_header
material_drawer_fits_not
material_drawer_header
material_drawer_inner_shadow
material_drawer_item_container
material_drawer_item_divider
material_drawer_item_expandable
material_drawer_item_expandable_badge
material_drawer_item_mini
material_drawer_item_mini_profile
material_drawer_item_primary
material_drawer_item_profile
material_drawer_item_profile_setting
material_drawer_item_secondary
material_drawer_item_secondary_switch
material_drawer_item_secondary_toggle
material_drawer_item_section
material_drawer_item_switch
material_drawer_item_toggle
material_drawer_recycler_view
material_radial_view_group
material_textinput_timepicker
material_time_chip
material_time_input
material_timepicker
material_timepicker_dialog
material_timepicker_textinput_display
module_goals_overview
module_goals_overview_fragment
module_map_layout
mtrl_alert_dialog
mtrl_alert_dialog_actions
mtrl_alert_dialog_title
mtrl_alert_select_dialog_item
mtrl_alert_select_dialog_multichoice
mtrl_alert_select_dialog_singlechoice
mtrl_auto_complete_simple_item
mtrl_calendar_day
mtrl_calendar_day_of_week
mtrl_calendar_days_of_week
mtrl_calendar_horizontal
mtrl_calendar_month
mtrl_calendar_month_labeled
mtrl_calendar_month_navigation
mtrl_calendar_months
mtrl_calendar_vertical
mtrl_calendar_year
mtrl_layout_snackbar
mtrl_layout_snackbar_include
mtrl_navigation_rail_item
mtrl_picker_actions
mtrl_picker_dialog
mtrl_picker_fullscreen
mtrl_picker_header_dialog
mtrl_picker_header_fullscreen
mtrl_picker_header_selection_text
mtrl_picker_header_title_text
mtrl_picker_header_toggle
mtrl_picker_text_input_date
mtrl_picker_text_input_date_range
mtrl_search_bar
mtrl_search_view
name_picker
nav_header_main
no_gmm_or_browser_dialog
notification_action
notification_action_tombstone
notification_media_action
notification_media_cancel_action
notification_template_big_media
notification_template_big_media_custom
notification_template_big_media_narrow
notification_template_big_media_narrow_custom
notification_template_custom_big
notification_template_icon_group
notification_template_lines_media
notification_template_media
notification_template_media_custom
notification_template_part_chronometer
notification_template_part_time
number_picker_dialog
number_picker_pref
number_picker_view
oneclick_widget_layout
page_indicator
pdf_header
photo_viewer_fragment
place_collage
place_details_about_fragment
place_details_compact_content
place_details_compact_horizontal_fragment
place_details_compact_vertical_fragment
place_details_lightbox_hint_badge
place_details_metadata
place_details_overview_fragment
place_details_reviews_fragment
place_details_reviews_item
place_details_vertical_fragment
place_search_google_maps_attribution
place_search_horizontal_fragment
place_search_vertical_fragment
places_autocomplete_activity
places_autocomplete_fragment
places_autocomplete_impl_error
places_autocomplete_impl_fragment_fullscreen
places_autocomplete_impl_fragment_overlay
places_autocomplete_impl_powered_by_google
places_autocomplete_impl_search_bar
places_autocomplete_prediction
places_lightbox_activity
pref_category_layout
pref_item_disabled_layout
pref_item_layout
pref_item_switch_layout
pref_material_switch
preference
preference_category
preference_category_material
preference_dialog_edittext
preference_dropdown
preference_dropdown_material
preference_information
preference_information_material
preference_list_fragment
preference_material
preference_recyclerview
preference_widget_checkbox
preference_widget_seekbar
preference_widget_seekbar_material
preference_widget_switch
preference_widget_switch_compat
premium_widget_button
radial_time_header_label
radial_time_picker_dialog
rating_stars_view
recent_item_page
recordlistviewbalance
recurrencepicker
recurrencepicker_end_text
recurrencepicker_freq_item
report_layout
search_view_progress
security_activity
select_dialog_item_material
select_dialog_multichoice_material
select_dialog_singlechoice_material
settingslistview
shopping_list_card_content
shopping_list_item_card_content
shopping_list_item_card_content_inner
shopping_list_process_dialog
spinner_dark
standing_orders_view_toggle_button
step_layout
stub_share_web_app_link
suggestion_dropdown
support_simple_spinner_dropdown_item
swivel_check_view
template_list_item
textview
three_keys_view
three_keys_view_leftright
three_keys_view_right_drawable
three_keys_view_text
time_picker_dialog
time_picker_view
time_zone_filter_item
time_zone_item
ucrop_activity_photobox
ucrop_aspect_ratio
ucrop_controls
ucrop_fragment_photobox
ucrop_layout_rotate_wheel
ucrop_layout_scale_wheel
ucrop_view
vertical_stepper_form_layout
view_account_item
view_account_selector_card
view_account_type_card
view_account_type_component
view_account_update_bar
view_accounts_empty
view_accounts_selector
view_add_label_dialog
view_amount_currency_group
view_asset_comparison_card
view_asset_comparison_item
view_attachment_componentview
view_bank_connect_about_security
view_bank_connect_info
view_bank_disabled
view_bank_disabled_2
view_bank_item
view_bank_picker
view_bank_suggestion
view_bank_sync_flow_card
view_bank_temp_unavailable
view_banks_widget_close_dialog
view_base_component
view_base_icon_title_amount
view_billing_board_screen
view_break_limit_account_alert
view_budget_board_card_header
view_budget_board_card_item
view_budget_card
view_budget_card_header
view_budget_card_item
view_budget_card_item_skeleton
view_budget_period_card
view_button_component
view_calculator
view_calendar_row_date
view_calendar_row_item
view_canvas_empty_state
view_card_button
view_card_config
view_card_select_wrap
view_cash_flow_table_card
view_cashflow_card_legend_board
view_center_toggle_button
view_cf_management_account_card
view_cf_management_pp_row
view_cf_plan_envelope_card
view_cf_plan_envelope_section_header
view_chart_linear
view_chart_linear_legend_item
view_chip_component
view_circle_image
view_cockpit_card
view_cockpit_card_board
view_component_home_base_card
view_component_home_base_card_footer
view_component_home_base_card_header
view_component_home_goal_card
view_component_home_goal_card_empty_item
view_component_home_goal_card_item
view_component_home_note_card
view_component_home_overlapping_swipe_card
view_component_home_section
view_component_home_swipe_card
view_component_home_unknown_records_card
view_component_root_home
view_confirm_pp_dialog
view_contact_component
view_contact_form
view_contact_suggestion_row
view_contact_tab
view_countries_spinner
view_crypto_item
view_crypto_overview
view_date_time_group
view_debt_manage_dialog
view_debt_record_view_with_swipe
view_debt_records_divider_not_included
view_debt_records_header
view_dropdown_item_spinner
view_edit_filter
view_edit_form_activity
view_edit_form_add_shares
view_edit_form_budget
view_edit_form_debt
view_edit_form_investment_account
view_edit_label
view_edit_note
view_edit_template
view_edit_text_component
view_empty_state_screen
view_envelope_spinner
view_expandable_form_group_layout
view_expandable_group_layout
view_financial_asset
view_financial_asset_empty
view_financial_asset_header
view_financial_assets_card
view_form_export
view_form_group_title
view_free_user_refresh_bank_card
view_full_screen_progress
view_goal_create
view_goal_edit
view_grouped_records_item
view_horizontal_bar_chart
view_horizontal_bar_chart_item
view_horizontal_bar_chart_milti_item
view_icon
view_icon_layout
view_import_binding_amount_row
view_import_binding_date_row
view_import_binding_fee_row
view_import_binding_row
view_inline_contact
view_inline_order
view_item_spinner
view_key_indicator_card
view_label
view_labels_add_button
view_left_toggle_button
view_linear_chart
view_list_header_stocks_detail
view_list_header_with_value
view_loyalty_card
view_magic_rule_form
view_multi_edit
view_multi_spinner_component
view_multi_state_toggle_button
view_ofx_info
view_operating_profit_card_legend_board
view_order
view_order_budget_card
view_order_detail_header
view_order_form
view_order_pp_card
view_order_records_card
view_order_tab
view_outstanding_debt
view_period_switch
view_period_switch_aligned_periods
view_period_switch_custom_periods
view_period_switch_last_periods
view_photoview
view_placeview_component
view_planned_payment_row
view_pp_detail_header
view_premium_card
view_progress_bar_with_floating_legend
view_provider_restrictions_card
view_quote
view_radio_group_component
view_receipts
view_recommended_badge
view_reconciliation_type
view_record_detail_item
view_record_forex
view_record_item
view_record_list_header
view_record_list_sub_header
view_record_missing_fields_dialog
view_record_view_with_swipe
view_record_with_checkbox
view_records_empty_state
view_records_empty_state_not_full_screen
view_report_envelope
view_rich_card_button
view_right_toggle_button
view_ring_dot
view_row_order
view_scroll_canvas
view_security_data_protected
view_shopping_list_create_record_dialog
view_shopping_list_edit
view_shopping_list_record_checked_items_divider
view_shopping_list_reminder
view_shortcut_card
view_shortcut_item
view_single_toggle_button
view_spending
view_spending_toggle
view_spending_toggle_button
view_spinner_color_item
view_spinner_component
view_split_transaction
view_stat_card_content
view_stats_empty_screen_area_chart
view_stats_empty_screen_pie_chart
view_stats_small_piechart
view_switch_compat_component
view_templates_empty
view_text_view_component
view_timeline_tab
view_top_bank_provider
view_trend
view_trend_title
view_try_search_bank
wallet_account_dropdown_spinner
wallet_dropdown_spinner
widget_layout
widget_quick_add_configure
widget_quick_add_layout
zxing_barcode_scanner
zxing_capture
```

## APK xml inventory

```text
ad_services_config
analytics_app
analytics_ecommerce
analytics_global
analytics_global_config
app_shortcuts
backup_config
com_android_billingclient_phenotype
com_moengage_backup_descriptor
com_moengage_backup_descriptor_encrypted
com_moengage_data_extraction_rules
com_moengage_data_extraction_rules_encrypted
image_share_filepaths
locales_config
m3_button_group_child_size_change
m3_list_item_shape_state_list
m3_split_button_inner_corner_size_state_list
m3expressive_button_shape_state_list
m3expressive_connected_buttons_inner_corner_size_state_list
moengage_file_path
network_security_config
oneclick_widget
pref
provider_paths
quick_add_widget
widget
```

## Compiled menu action identifiers

```text
activity_account_detail: menu_edit
activity_debt_select_records: menu_save
activity_menu: menu_delete, menu_save
drawer_menu: nav_home, nav_accounts, nav_records, nav_budgets, nav_settings, nav_home2, nav_accounts2, nav_records2, nav_budgets2, nav_settings2, nav_home3, nav_accounts3, nav_records3, nav_budgets3, nav_settings3, nav_home4, nav_accounts4, nav_records4, nav_budgets4, nav_settings4
gen_ai_options_menu: about_ai_summary, report_gen_ai_summary
group_manage_menu: menu_delete, menu_edit
group_user_manage_menu: menu_delete
menu_account_module: menu_settings
menu_automatic_rules: action_search
menu_billing: menu_voucher, menu_manage_subscription, menu_restore_plan
menu_cf_management_detail: menu_limit
menu_cf_management_item: action_postpone
menu_cockpit_settings: menu_save
menu_contacts: action_search
menu_debt_records: action_close, action_forgive, action_edit, action_debt_back_to_active, action_delete
menu_debts: menu_filter, action_search
menu_delete: action_delete
menu_envelope_category: action_search, menu_settings
menu_goals_detail: menu_edit
menu_goals_detail_reached: menu_delete
menu_goals_edit: menu_pause, menu_resume
menu_home_screen_analytics: menu_ring, menu_settings, menu_dev_activity
menu_home_screen_timeline: menu_settings
menu_import_item_list_activity: menu_delete
menu_import_settings_activity: menu_save
menu_invoice_detail: menu_delete
menu_invoice_module: menu_email
menu_kyc: menu_save
menu_label_picker: action_search, label_settings
menu_limit: menu_detail, menu_edit, menu_delete
menu_limit_detail: menu_sort, menu_card_order, menu_edit
menu_list_module: menu_sort
menu_loyalty_card: menu_shortcut, menu_edit, menu_delete
menu_loyalty_card_module: action_search
menu_module_planned_payments: action_search, menu_sort
menu_notifications: menu_settings
menu_order_detail: menu_edit, menu_edit_disabled
menu_orders_settings: menu_save
menu_overview_multi_edit: menu_select_all, menu_edit, menu_edit_disabled, menu_delete, menu_delete_disabled, menu_sum
menu_pay_and_track_settings: menu_check_settings, menu_learn_more, menu_privacy, menu_remove_integration, menu_save
menu_place_picker: action_search
menu_planned_payment_item: action_confirm, action_postpone, action_delete
menu_record_detail: menu_delete, menu_delete_disabled, menu_merge, menu_merge_disabled, menu_split, menu_split_disabled, menu_save, menu_save_disabled
menu_records: action_search, balance_everywhere, show_planned_payments
menu_reecords_group: menu_select_all, menu_edit, menu_edit_disabled, menu_delete, menu_delete_disabled, menu_sum, show_planned_payments
menu_save: menu_save
menu_search: action_search
menu_search_only: action_search
menu_shopping_list: group_primary, menu_reminder, menu_rename, menu_create_record, menu_share, group_secondary, menu_delete
menu_standing_order_detail: menu_edit, menu_edit_disabled, menu_settings, menu_settings_disabled
menu_wallet_accounts: action_account_settings
menu_wallet_life_item: menu_share
menu_warranty: action_search
moe_debugger_share_menu: action_share
new_record_activity_menu: menu_save, menu_settings
photo_more_menu: open_photo_in_maps, report_a_photo
review_more_menu: open_in_maps_menu_option, report_review_menu_option
search_view: action_search
ucrop_menu_activity: menu_crop, menu_loader
user_profile_settings_menu: menu_save
```
