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
| Ledger writes, debt, planning and import reconciliation | `lib/application/app_controller.dart` and its workflow files; route writes through `AppController` |
| Identity, saves and local upgrades | `lib/application/book_session.dart`, `lib/data/device_book_store.dart`, `local_db.dart` (per-owner SQLite v10), `local_book.dart` (legacy format) |
| Screens, navigation, theme | `lib/ui/screens/<screen>/` for routes and their widgets, `lib/ui/common/` for shared widgets and scopes, `lib/ui/shell/` for navigation, and `lib/ui/theme.dart` for theme tokens. Read shared state through Riverpod, read ledger data through `LedgerReader`, and write through `AppController` |
| Device plugins, SMS, PDF, logos | `lib/data/platform_device_services.dart`, `payment_capture_channel.dart`, `sms_review.dart`, `statements.dart`, `bank_logo_cache.dart` and `bank_logo_sources.dart`; native SMS, PDF and payment capture (`PaymentSmsReceiver`, `PaymentNotificationListener`, `CaptureAllowList`, `PaymentPrompt`) under `android/app/src/main/kotlin/` |
| Google auth, cloud book and Together | `lib/data/supabase_*.dart`; wire adapters in `lib/bootstrap/bootstrap.dart`; schema and RLS in `supabase/migrations/` |
| Regression tests | `test/`; `architecture_boundaries_test.dart` checks allowed imports and `book_session_test.dart` checks save and reopen ordering, including a failed write followed by a newer edit |

## Guardrails

- Use signed integer paise and balanced postings. Exclude transfers and valuations from income and spending. Attribute refunds to the original category on the refund date.
- Apply loan interest first and post principal as a transfer. Require explicit account selection for debt repayment. Forecast budgets through today. Treat goals as allocations. When a scheduled bill occurrence is already recorded, advance the schedule without posting it again.
- Keep private books separate by owner. Together shares explicitly added records and aggregate monthly totals. Enforce Supabase RLS using ownership or workspace membership. Keep `user_metadata` out of authorization.
- Keep secrets out of project files and chat. Keep personal data out of external services. Exclude `.claude/`, `.agents/`, `skills-lock.json`, secrets and `.env` files from commits.
- Leave existing edits and stashes alone. Commit only on request and create a branch before committing from `main`. Never push. Merge only on request.
- Use Material 3 and short UI copy. Use `K` theme tokens and `K.pick` for mode-specific colours. Preserve account colours, expense ↘ and income ↖. Disable Google Fonts in widget tests.

Gold pledges use `lib/domain/gold_loan.dart` for dated simple interest and payoff schedules, `lib/application/gold_loan_workflow.dart` for private receipts and account shortfalls, and `lib/ui/screens/gold_loans/` for the borrower and payment flows. Count receipt principal as a transfer and interest or renewal fees as expenses.

## Open items

- Bank logos use pinned jsDelivr SVGs and the official Tamil Nadu Grama Bank emblem. The same searchable picker lists the full bank catalog for bank accounts and card providers. Account displays use the shared bank lookup and show initials when a logo is unavailable. Use `account_identity.dart` for account badges and labels. The Accounts list shows financial accounts only.
- Hosted Supabase includes all repository migrations through `20261208184522_settlement_write_boundary.sql`. Verify the settlement journey on two Android devices.
- KANA-19 payment pop-up: the domain core, queue, storage (DB v10, backup), Android capture sources, the native payment prompt and More > Payment pop-up settings with a Reliability check are built. Capture is off until the owner turns it on there. Add details opens the entry form in Quick log mode (`CaptureRequestOpener`, `AppController.captureDraft` and `recordCapture`); the inbox and one-tap category (step 6) follow [the plan](docs/plans/upi-payment-popup.md).
- Upstream logo permission is pending. Physical Android and live Supabase verification are open.

## Read on demand

[Product document and ideas board](https://gurukannan2000.atlassian.net/wiki/pages/viewpage.action?pageId=524289) (Confluence; keep it current when screens, features or data flow change) · [User flows](README.md) · [Architecture and privacy](docs/architecture.md) · [Release checks](docs/backlog.md) · [Bank logo source and licence](docs/bank-logos.md) · [UPI payment pop-up plan](docs/plans/upi-payment-popup.md) · [Archived changes](docs/change-log.md)

## Recent changes

- 2026-12-15: KANA-20 added private gold pledges, renewal reminders, split repayments, payoff projections and per-account shortfall warnings (`lib/domain/gold_loan.dart`, `lib/application/gold_loan_workflow.dart`, `app_controller.dart`, `lib/data/local_book.dart`, `local_db.dart`, `lib/ui/screens/gold_loans/`, Debts, Account Detail, Home and Planned payments, `test/gold_loan_test.dart`, `test/database_persistence_test.dart`, README and the Confluence product document). Analysis and all 435 Flutter tests passed. Physical Android renewal notifications and lender receipt reconciliation remain unverified.
- 2026-12-11: KANA-19 added an Autostart check to Payment pop-up after MIUI blocked a bank SMS to the closed app (`android/app/src/main/kotlin/dev/local/finance_app/AutostartSettings.kt`, `CaptureChannel.kt`, `lib/application/device_services.dart` `AutostartState`, `lib/data/payment_capture_channel.dart`, `platform_device_services.dart`, `lib/ui/screens/payment_popup/payment_popup_screen.dart`, `test/payment_popup_test.dart`, `docs/plans/upi-payment-popup.md`). Full analysis, all 428 Flutter tests, Kotlin unit tests and compile passed; installed on the owner's phone. A captured payment after Autostart is on remains unverified.
- 2026-12-11: KANA-19 step 7 added Settings > Payment pop-up and the Reliability check (`lib/ui/screens/payment_popup/payment_popup_screen.dart`, `lib/ui/screens/more/more_screen.dart`, `lib/application/device_services.dart` `CaptureAccess` and permission methods, `lib/data/payment_capture_channel.dart`, `platform_device_services.dart`, `android/app/src/main/kotlin/dev/local/finance_app/CaptureChannel.kt`, `MainActivity.kt`, `test/payment_popup_test.dart`, `docs/plans/upi-payment-popup.md`). Capture turns on only after a disclosure, then asks for RECEIVE_SMS and notifications. Full analysis, all 426 Flutter tests, Kotlin unit tests and `:app:compileDebugKotlin` passed. Debug build installed on the owner's phone; a real payment end to end remains unverified.
- 2026-12-11: KANA-19 step 5 added the Quick log sheet as a capture mode of the entry form (`lib/application/app_controller.dart` `CaptureDraft`, `captureDraft`, `recordCapture`; `lib/ui/screens/entry_form/entry_form_screen.dart` `captureId`; `lib/ui/shell/capture_request_opener.dart`, `shell.dart`; `test/quick_log_test.dart`; `docs/plans/upi-payment-popup.md`). Tapping a prompt opens the prefilled form after unlock; saving links the record by `capture:`/`upi-ref:`, marks the capture recorded and learns the payee rule. Full analysis and all 423 Flutter tests passed. The flow on a real phone remains unverified.
- 2026-12-11: KANA-19 step 4 added the native payment prompt (`android/app/src/main/kotlin/dev/local/finance_app/PaymentPrompt.kt`, `PaymentPromptText.kt`, `PaymentPromptActionReceiver.kt`, `PendingCaptureStore.kt` keys, `PaymentSmsReceiver.kt`, `PaymentNotificationListener.kt`, `CaptureChannel.kt` `takeOpened`, `MainActivity.kt` `onNewIntent`, `AndroidManifest.xml`, `lib/application/device_services.dart`, `app_controller.dart` `requestCaptureFromPrompt`, `lib/data/payment_capture_channel.dart`, `platform_device_services.dart`, `lib/ui/device_session/device_session.dart`, `android/app/src/test/.../PaymentPromptTextTest.kt`, `test/payment_capture_sources_test.dart`, `test/payment_capture_drain_test.dart`, `test/database_persistence_test.dart`, `docs/plans/upi-payment-popup.md`). The one-tap category action is deferred to step 6. Full analysis, all 417 Flutter tests, 8 Kotlin unit tests and `:app:compileDebugKotlin` passed. The prompt on a real phone, the lock screen and notification permission on the KANA-2 phones remain unverified.
