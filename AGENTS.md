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
| Identity, saves and local upgrades | `lib/application/book_session.dart`, `lib/data/device_book_store.dart`, `local_db.dart` (per-owner SQLite v13), `local_book.dart` (legacy format). `lib/application/cloud_backup.dart` decides when the cloud copy is read, merged or replaced: never upload over a copy this phone has not merged or could not read. `lib/data/book_merge.dart` merges two books against the last shared one, `exact_book.dart` reads and writes the exact copy, and `device_copies.dart` keeps earlier copies on the phone. `lib/data/cloud_wire.dart` shapes the upload: a new saved field must be in `encodeBook` and `test/full_book.dart`, a new table limit in `acceptedRows`, and a field that older apps would drop needs a higher `_exactVersion`. Test syncing with `test/fake_cloud.dart`. `lib/ui/common/backup_row.dart`, `lib/ui/screens/devices/` and `lib/ui/screens/earlier_copies/` show it in More. `offline_choice.dart` remembers "Continue without an account" until a sign-in |
| Lists, Shopping & Split checklists | `lib/domain/lists.dart`, `lib/domain/list_split_engine.dart`, `lib/domain/list_pdf_model.dart`, `lib/application/lists_workflow.dart`, `lib/data/list_pdf.dart`, `lib/ui/screens/lists/` (`lists_screen.dart`, `shopping_list_screen.dart`, `split_list_screen.dart`); SQL waiting in `supabase/patches/`: `20261217120000_lists_phase1.sql`, `20261217130000_lists_phase2_repayment.sql`, `20261217140000_lists_phase3_together.sql` |
| Categories | Catalogue, search words note suggestions and the look of an owner's own category (`categoryLike`) in `lib/domain/categories.dart`; the sheet and form fields in `lib/ui/common/category_picker.dart` (`pickCategory`, `CategoryField`, `CategoryPickButton`); icons and tones in `lib/ui/common/ledger_icons.dart` |
| Subscriptions, recharges, documents, medicines and supplies | `lib/domain/tracked_plan.dart` (status, cost, reminders, found payments), `supply_stock.dart` and `tracked_services.dart` over the existing `PlannerItem`; `lib/ui/screens/trackers/`. They are saved in `payment_details`, so no SQL is needed. A plan with `dateUnknown` stays `done` until its date is added |
| Screens, navigation, theme | `lib/ui/screens/<screen>/` for routes and their widgets, `lib/ui/common/` for shared widgets and scopes (amount inputs use `amount_field.dart`; option pickers use `sheet_select_field.dart` and `picker_bottom_bar.dart`), `lib/ui/shell/` for navigation, and `lib/ui/theme.dart` for theme tokens (use `K.r*` radii, `K.s*` spacing and `K.masked`; no literal radii). Motion lives in `lib/ui/common/control_animation.dart`: push with `pushPage`/`SnappyPageRoute`, open sheets with `sheetAnimationStyle: sheetStyleOf(context)`, animate values with `SpringValue`. Read shared state through Riverpod, read ledger data through `LedgerReader`, and write through `AppController` |
| Device plugins, SMS, PDF, logos | `lib/data/platform_device_services.dart`, `payment_capture_channel.dart`, `sms_review.dart`, `statements.dart`, `bank_logo_cache.dart` and `bank_logo_sources.dart` (`bankLogoUrls` holds site icons for banks without a usable symbol); native SMS, PDF and payment capture (`PaymentSmsReceiver`, `PaymentNotificationListener`, `CaptureAllowList`, `PaymentPrompt`) under `android/app/src/main/kotlin/` |
| Google auth, cloud book, Together and the shared provider list | `lib/data/supabase_*.dart`; wire adapters in `lib/bootstrap/bootstrap.dart`; schema and RLS in `supabase/migrations/` |
| Regression tests | `test/`; `architecture_boundaries_test.dart` checks allowed imports and `book_session_test.dart` checks save and reopen ordering, including a failed write followed by a newer edit |

## Guardrails

- Use signed integer paise and balanced postings. Exclude transfers and valuations from income and spending. Attribute refunds to the original category on the refund date.
- Apply loan interest first and post principal as a transfer. Use `repaymentAccounts` for debt repayment account selection and validation, and `paymentAccountsFor` for list payments. Apply the actual payment date to the posting and full settlement. Forecast budgets through today. Treat goals as allocations. When a scheduled bill occurrence is already recorded, advance the schedule without posting it again.
- Keep private books separate by owner. Together shares explicitly added records and aggregate monthly totals. Enforce Supabase RLS using ownership or workspace membership. Keep `user_metadata` out of authorization.
- Keep secrets out of project files and chat. Keep personal data out of external services. Exclude `.claude/`, `.agents/`, `skills-lock.json`, secrets and `.env` files from commits.
- Leave existing edits and stashes alone. Commit only on request and create a branch before committing from `main`. Never push. Merge only on request.
- Use Material 3 and short UI copy. Use `K` theme tokens and `K.pick` for mode-specific colours. Preserve account colours, expense ↘ and income ↖. Disable Google Fonts in widget tests.

Gold pledges use `lib/domain/gold_loan.dart` for dated simple interest and payoff schedules, `lib/application/gold_loan_workflow.dart` for private receipts and account shortfalls, and `lib/ui/screens/gold_loans/` for the borrower and payment flows. Count receipt principal as a transfer and interest or renewal fees as expenses.

Other loans are liability accounts with icon `loan`. Their type (`lib/domain/loan_type.dart`) is the `bankDetails.accountType` label, and the lender is `bankDetails.bankName`. Keep the icon `loan`, because the hosted `accounts_icon_check` constraint rejects new icon values.

## Open items

- Bank logos use pinned jsDelivr SVGs and the official Tamil Nadu Grama Bank emblem. The same searchable picker lists the full bank catalog for bank accounts and card providers. Account displays use the shared bank lookup and show initials when a logo is unavailable. Use `account_identity.dart` for account badges and labels. The Accounts list shows financial accounts only.
- Merging to `main` appears to apply `supabase/migrations/` to hosted Supabase: tables from the two migrations merged on 16 December are live. Keep SQL that is not approved for release in `supabase/patches/`. The three Lists files (`20261217120000_lists_phase1.sql`, `20261217130000_lists_phase2_repayment.sql`, `20261217140000_lists_phase3_together.sql`) wait there; move them to `supabase/migrations/` once the owner approves the hosted change. Until then, lists are backed up only in the exact copy (`cloud_wire.dart`). Review suggested providers in the dashboard by setting `provider_directory.status` to `approved` or `rejected`. Verify the settlement journey on two Android devices.
- KANA-19 and KANA-48 payment pop-up: the domain core, queue, storage (DB v10, backup), Android capture sources (SMS, payment apps and bank mail notifications), the native payment prompt and More > Payment pop-up settings with a Reliability check are built. Capture, bank mail and automatic saving are off until the owner turns them on there. Payments to save (`lib/ui/screens/capture_inbox/`, `lib/application/capture_workflow.dart`) saves in one tap or by itself for familiar payees under the limit. Keep `mailAppPackages` and `mailBankSenders` the same in `money_message.dart` and `CaptureAllowList.kt`. Bank mail is unchecked against real mail on a phone. See [the plan](docs/plans/upi-payment-popup.md).
- Upstream logo permission is pending, as is a licence review of the bank, gold platform and lender favicon, apple-touch, card artwork and payment network images (the datatrans marks need CC BY-SA credit in the app). Physical Android and live Supabase verification are open.

## Read on demand

[Product document and ideas board](https://gurukannan2000.atlassian.net/wiki/pages/viewpage.action?pageId=524289) (Confluence; keep it current when screens, features or data flow change) · [User flows](README.md) · [Architecture and privacy](docs/architecture.md) · [Release checks](docs/backlog.md) · [Bank logo source and licence](docs/bank-logos.md) · [UPI payment pop-up plan](docs/plans/upi-payment-popup.md) · [Archived changes](docs/change-log.md)

## Recent changes

- 2026-12-23: KANA-61: `devices_screen.dart` lists signed-in devices and signs them out through `cloud_backup.dart` and `AuthService.signOutOthers`. The device list is checked live, the sign-out only in tests; ending one session on the server needs SQL that is not written.
- 2026-12-23: KANA-60: `device_session.dart` checks for changes from other devices every 15 seconds while open, and on resume and unlock. Checked live on a phone and the emulator. No SQL required.
- 2026-12-23: KANA-59: `book_merge.dart`, `exact_book.dart` and `cloud_backup.dart` merge changes from every device instead of asking which copy to keep; `device_copies.dart` and `earlier_copies_screen.dart` keep earlier copies (SQLite v13). Checked live on a phone and the emulator. No SQL required.
- 2026-12-23: KANA-58: `cloud_wire.dart` and `supabase_db.dart` upload an exact copy of the book plus rows that fit the table limits, and `restorePersonal` no longer duplicates lists. Checked against a local copy of the hosted schema, and a live restore and upload on the emulator; live lists, budgets and debts pending. No SQL required.
- 2026-12-23: KANA-57: `cloud_backup.dart` marks each upload and asks before replacing a copy another device wrote; marks are kept by `device_book_store.dart`. Live prompt checked on the emulator; two devices on this version pending. No SQL required.
