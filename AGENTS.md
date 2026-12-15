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
| Screens, navigation, theme | `lib/ui/screens/<screen>/` for routes and their widgets, `lib/ui/common/` for shared widgets and scopes (amount inputs use `amount_field.dart`), `lib/ui/shell/` for navigation, and `lib/ui/theme.dart` for theme tokens. Read shared state through Riverpod, read ledger data through `LedgerReader`, and write through `AppController` |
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

- 2026-12-15: Added a shared `AmountField` ([lib/ui/common/amount_field.dart](lib/ui/common/amount_field.dart)) that groups rupee amounts in Indian style and shows the amount in words below the field (`amountWordsFor` in [lib/domain/money.dart](lib/domain/money.dart)). Rolled out to 11 amount inputs (account, budget, debt, shared, investment, record, plan, jewellery, goal, and card limit fields) and removed the duplicated words and formatter helpers from [card_fields.dart](lib/ui/common/card_fields.dart); the unrelated interest, weight and foreign-currency fields stay plain. Renamed the amount labels to drop "(₹)". Restored `knownCoBrands` in [card_brand.dart](lib/ui/common/card_brand.dart); the co-brand picker was rebuilt from fragments, so check it visually. Added [test/amount_field_test.dart](test/amount_field_test.dart); full `flutter analyze` and all 458 `flutter test`s passed. Physical Android verification remains pending. Nothing committed.
- 2026-12-15: Added the user-supplied Amazon Pay ICICI Bank card image to [docs/credit-card-artwork.json](docs/credit-card-artwork.json) (a Twitter profile image, not an issuer page; URL returned HTTP 200). Generated [docs/credit-card-catalogue-update.sql](docs/credit-card-catalogue-update.sql) with 45 artwork and 40 logo UPDATEs. Its table names (`credit_card_catalogue`, `credit_card_issuer`) are guesses, because no catalogue table exists in `supabase/migrations/`, and the file is unrun. No app code changed; no tests were run.
- 2026-12-15: Added card artwork URLs for 44 cards from official HDFC Bank, ICICI Bank, Kotak, IDFC FIRST, American Express and Standard Chartered pages and image CDNs, in [docs/credit-card-artwork.json](docs/credit-card-artwork.json). Each URL was checked to return HTTP 200 with an image content type; images were matched by the filename naming the card, and only some were viewed. Axis Bank image paths return HTML, so no Axis card art is listed. Cards without a verified image keep `artwork_url` null. No app code changed; no tests were run.
- 2026-12-15: Filled 9 missing issuer `logo_url`s in [docs/credit-card-issuer-logos.json](docs/credit-card-issuer-logos.json): IndusInd, American Express, AU SFB, HSBC India, City Union and SBM from Google favicon URLs, and Federal (jsDelivr SVG at `@main`, not the pinned commit), CSB and Saraswat (Wikimedia Commons files) from links the user supplied; each returned HTTP 200 with an image type. slice remains null because its favicon URLs returned 404. Favicon and Wikimedia sources need licence review. No app code changed; no tests were run.
- 2026-12-15: Separated credit cards on Home into their own `Credit cards` section and `_CreditCardsGrid` below `My accounts` ([home_screen.dart](lib/ui/screens/home/home_screen.dart), [wallet_accounts_grid.dart](lib/ui/screens/home/wallet_accounts_grid.dart), [test/account_credit_test.dart](test/account_credit_test.dart)), showing an `Owed` summary (with `showBalance` masking) and an `Add credit card` action while keeping `My accounts` totals limited to everyday accounts and hiding `Credit cards` when none exist. Full `flutter analyze` (0 issues) and all 446 `flutter test`s passed; physical Android verification remains pending.
