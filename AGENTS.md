# Kanakupulla agent guide

Android-first Flutter app (`finance_app`, Dart ^3.13) for INR personal books and Together, a core opt-in feature for couples to plan expenses, income, investments and goals. Google sign-in is optional. Records come from manual entry, on-device SMS, and CSV/XLSX/PDF statements.

## Start here

- Check `git status --short`. Trace the affected path with `rg` and open its tests. Read linked docs only for the area you are changing.
- Before finishing **every change**, update the affected guidance, status, or paths here and add one dated line under **Recent changes**. Name the affected files and any pending verification or deployment. Keep five entries here and move older lines to [the archive](docs/change-log.md).
- Work is tracked in Jira project `KANA`. Name the work item in every branch, commit subject and PR title (`KANA-13 Make one add sheet`); ask which item if none fits. `.githooks/commit-msg` and `.github/workflows/jira-key.yml` check this; run `git config core.hooksPath .githooks` once per clone.
- Add or update tests for behavior changes. Run `flutter analyze` and `flutter test` before calling work complete. Record any verification blocker.

## Where to edit

| Area | Start here |
| --- | --- |
| Amounts, postings, cards, bank details, budgets, debts and planning rules | `lib/domain/`; keep it independent of other layers and Flutter |
| Investment type and funding | `investment_product.dart` defines product fields saved with the existing investment account. `account_type_field.dart` groups deposits and gold under Investment. Use `acceptsPaymentSource` in `investment_funding.dart` for funding eligibility and require distinct transfer accounts. |
| Offline Gold Plan jewellers and schemes | Catalogue in `lib/domain/gold_plan_jewellers.dart`, selection in `lib/ui/common/jeweller_picker.dart` and `gold_investment_fields.dart`, private plan details in `lib/domain/gold_investment.dart` |
| Credit card list and artwork | `assets/catalogue/credit_cards.json`, parsed by `lib/domain/card_catalogue.dart` and shown by `lib/ui/common/card_catalogue_picker.dart`; seed the same rows in `supabase/migrations/20261215120000_credit_card_catalogue.sql` |
| Ledger writes, debt, planning and import reconciliation | `lib/application/app_controller.dart` and its workflow files; route writes through `AppController` |
| Identity, saves and local upgrades | `lib/application/book_session.dart`, `lib/data/device_book_store.dart`, `local_db.dart` (per-owner SQLite v10), `local_book.dart` (legacy format) |
| Screens, navigation, theme | `lib/ui/screens/<screen>/` for routes and their widgets, `lib/ui/common/` for shared widgets and scopes (amount inputs use `amount_field.dart`; option pickers use `sheet_select_field.dart` and `picker_bottom_bar.dart`), `lib/ui/shell/` for navigation, and `lib/ui/theme.dart` for theme tokens (use `K.r*` radii, `K.s*` spacing and `K.masked`; no literal radii). Motion lives in `lib/ui/common/control_animation.dart`: push with `pushPage`/`SnappyPageRoute`, open sheets with `sheetAnimationStyle: sheetStyleOf(context)`, animate values with `SpringValue`. Read shared state through Riverpod, read ledger data through `LedgerReader`, and write through `AppController` |
| Device plugins, SMS, PDF, logos | `lib/data/platform_device_services.dart`, `payment_capture_channel.dart`, `sms_review.dart`, `statements.dart`, `bank_logo_cache.dart` and `bank_logo_sources.dart` (`bankLogoUrls` holds site icons for banks without a usable symbol); native SMS, PDF and payment capture (`PaymentSmsReceiver`, `PaymentNotificationListener`, `CaptureAllowList`, `PaymentPrompt`) under `android/app/src/main/kotlin/` |
| Google auth, cloud book, Together and the shared provider list | `lib/data/supabase_*.dart`; wire adapters in `lib/bootstrap/bootstrap.dart`; schema and RLS in `supabase/migrations/` |
| Regression tests | `test/`; `architecture_boundaries_test.dart` checks allowed imports and `book_session_test.dart` checks save and reopen ordering, including a failed write followed by a newer edit |

## Guardrails

- Use signed integer paise and balanced postings. Exclude transfers and valuations from income and spending. Attribute refunds to the original category on the refund date.
- Apply loan interest first and post principal as a transfer. Use `repaymentAccounts` for debt repayment account selection and validation. Apply the actual payment date to the posting and full settlement. Forecast budgets through today. Treat goals as allocations. When a scheduled bill occurrence is already recorded, advance the schedule without posting it again.
- Keep private books separate by owner. Together shares explicitly added records and aggregate monthly totals. Enforce Supabase RLS using ownership or workspace membership. Keep `user_metadata` out of authorization.
- Keep secrets out of project files and chat. Keep personal data out of external services. Exclude `.claude/`, `.agents/`, `skills-lock.json`, secrets and `.env` files from commits.
- Leave existing edits and stashes alone. Commit only on request and create a branch before committing from `main`. Never push. Merge only on request.
- Use Material 3 and short UI copy. Use `K` theme tokens and `K.pick` for mode-specific colours. Preserve account colours, expense ↘ and income ↖. Disable Google Fonts in widget tests.

Gold pledges use `lib/domain/gold_loan.dart` for dated simple interest and payoff schedules, `lib/application/gold_loan_workflow.dart` for private receipts and account shortfalls, and `lib/ui/screens/gold_loans/` for the borrower and payment flows. Count receipt principal as a transfer and interest or renewal fees as expenses.

Other loans are liability accounts with icon `loan`. Their type (`lib/domain/loan_type.dart`) is the `bankDetails.accountType` label, and the lender is `bankDetails.bankName`. Keep the icon `loan`, because the hosted `accounts_icon_check` constraint rejects new icon values.

## Open items

- Bank logos use pinned jsDelivr SVGs and the official Tamil Nadu Grama Bank emblem. The same searchable picker lists the full bank catalog for bank accounts and card providers. Account displays use the shared bank lookup and show initials when a logo is unavailable. Use `account_identity.dart` for account badges and labels. The Accounts list shows financial accounts only.
- Hosted Supabase includes all repository migrations through `20261208184522_settlement_write_boundary.sql`; apply `20261215120000_credit_card_catalogue.sql` and `20261216120000_provider_directory.sql` next. Review suggested providers in the dashboard by setting `provider_directory.status` to `approved` or `rejected`. Verify the settlement journey on two Android devices.
- KANA-19 payment pop-up: the domain core, queue, storage (DB v10, backup), Android capture sources, the native payment prompt and More > Payment pop-up settings with a Reliability check are built. Capture is off until the owner turns it on there. Add details opens the entry form in Quick log mode (`CaptureRequestOpener`, `AppController.captureDraft` and `recordCapture`); the inbox and one-tap category (step 6) follow [the plan](docs/plans/upi-payment-popup.md).
- Upstream logo permission is pending, as is a licence review of the bank, gold platform and lender favicon, apple-touch, card artwork and payment network images (the datatrans marks need CC BY-SA credit in the app). Physical Android and live Supabase verification are open.

## Read on demand

[Product document and ideas board](https://gurukannan2000.atlassian.net/wiki/pages/viewpage.action?pageId=524289) (Confluence; keep it current when screens, features or data flow change) · [User flows](README.md) · [Architecture and privacy](docs/architecture.md) · [Release checks](docs/backlog.md) · [Bank logo source and licence](docs/bank-logos.md) · [UPI payment pop-up plan](docs/plans/upi-payment-popup.md) · [Archived changes](docs/change-log.md)

## Recent changes

- 2026-12-23: KANA-39: `planned_transfer_dialog.dart` shows each matching record’s debit or credit account even when amounts are hidden. Physical Android check pending. No deployment required.
- 2026-12-23: KANA-38: `form_page.dart`, `add_account_screen.dart` and `add_goal_screen.dart` confirm discarding edited forms on Android Back and Close. Physical Android check pending. No deployment required.
- 2026-12-23: KANA-37: `repay_debt_dialog.dart`, `debt_workflow.dart`, `app_controller.dart` and `import_review.dart` use payment dates for repayments and settlement. Editing the date of the closing repayment also moves the debt's closing date. Physical Android check pending. No deployment required.
- 2026-12-23: KANA-36: `debt_workflow.dart` and `repay_debt_dialog.dart` share repayment account eligibility. Cards can fund outgoing repayments. Investment accounts are excluded. Physical Android check pending. No deployment required.
- 2026-12-16: Moved search bars and category chips in all bottom-sheet pickers to the bottom thumb zone for single-handed use. Added shared [picker_bottom_bar.dart](lib/ui/common/picker_bottom_bar.dart) (`PickerSheetScaffold`, `PickerBottomDock`, `PickerCategoryChips`, `PickerSearchField`) that keeps options scrollable above the bottom dock and lifts controls cleanly above the software keyboard (`MediaQuery.viewInsetsOf`). Updated [bank_picker.dart](lib/ui/common/bank_picker.dart) (`bank_fields.dart`), [card_catalogue_picker.dart](lib/ui/common/card_catalogue_picker.dart) (adding bank category chips when unfiltered), [card_fields.dart](lib/ui/common/card_fields.dart) (`_CoBrandPicker`), [jeweller_picker.dart](lib/ui/common/jeweller_picker.dart) (adding region chips), [sheet_select_field.dart](lib/ui/common/sheet_select_field.dart) (adding optional `SheetSelectOption.category` chips, used by [account_type_field.dart](lib/ui/common/account_type_field.dart)), and [transaction_form_parts.dart](lib/ui/common/transaction_form_parts.dart) (`showTransactionAccountSheet` search & account-group chips for 6+ accounts). Added [test/picker_bottom_controls_test.dart](test/picker_bottom_controls_test.dart); `flutter analyze` and full `flutter test` passed. Physical Android verification pending; no deployment required; nothing committed.
