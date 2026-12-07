# Kanakupulla agent guide

Android-first Flutter app (`finance_app`, Dart ^3.13) for INR personal books and opt-in Together sharing. Google sign-in is optional. Records come from manual entry, on-device SMS, and CSV/XLSX/PDF statements.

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
| Identity, saves and local upgrades | `lib/application/book_session.dart`, `lib/data/device_book_store.dart`, `local_db.dart` (per-owner SQLite v9), `local_book.dart` (legacy format) |
| Screens, navigation, theme | `lib/ui/screens/<screen>/` for routes and their widgets, `lib/ui/common/` for shared widgets and scopes, `lib/ui/shell/` for navigation, and `lib/ui/theme.dart` for theme tokens. Read through `LedgerReader` and use application interfaces for services |
| Device plugins, SMS, PDF, logos | `lib/data/platform_device_services.dart`, `sms_review.dart`, `statements.dart`, `bank_logo_cache.dart` and `bank_logo_sources.dart`; native SMS and PDF channels under `android/app/src/main/kotlin/` |
| Google auth, cloud book and Together | `lib/data/supabase_*.dart`; wire adapters in `lib/bootstrap/bootstrap.dart`; schema and RLS in `supabase/migrations/` |
| Regression tests | `test/`; `architecture_boundaries_test.dart` checks allowed imports and `book_session_test.dart` checks save and reopen ordering, including a failed write followed by a newer edit |

## Guardrails

- Use signed integer paise and balanced postings. Exclude transfers and valuations from income and spending. Attribute refunds to the original category on the refund date.
- Apply loan interest first and post principal as a transfer. Require explicit account selection for debt repayment. Forecast budgets through today. Treat goals as allocations. When a scheduled bill occurrence is already recorded, advance the schedule without posting it again.
- Keep private books separate by owner. Together shares explicitly added records and aggregate monthly totals. Enforce Supabase RLS using ownership or workspace membership. Keep `user_metadata` out of authorization.
- Keep secrets out of project files and chat. Keep personal data out of external services. Exclude `.claude/`, `.agents/`, `skills-lock.json`, secrets and `.env` files from commits.
- Leave existing edits and stashes alone. Commit only on request and create a branch before committing from `main`. Never push. Merge only on request.
- Use Material 3 and short UI copy. Use `K` theme tokens and `K.pick` for mode-specific colours. Preserve account colours, expense ↘ and income ↖. Disable Google Fonts in widget tests.

## Open items

- Hosted Supabase pending as of 2026-12-06. Apply the one-time budget, bank details, savings planning and planned payment migrations (`20261205120000`, `20261205130000`, `20261206140000`, `20261206150000`) in order.
- Bank logos use pinned jsDelivr SVGs and the official Tamil Nadu Grama Bank emblem. The picker lists the full bank catalog, and the picker and Home use initials when a logo is unavailable.
- `supabase/patches/settlement_write_boundary.sql` awaits promotion to a migration.
- Upstream logo permission is pending. Physical Android and live Supabase verification are open.

## Read on demand

[User flows](README.md) · [Architecture and privacy](docs/architecture.md) · [Release checks](docs/backlog.md) · [Bank logo source and licence](docs/bank-logos.md) · [Archived changes](docs/change-log.md)

## Recent changes

- 2026-12-07: Required Jira `KANA` keys in commit subjects and PR titles (`.githooks/commit-msg`, `.github/workflows/jira-key.yml`, `AGENTS.md`). Hook tested locally. GitHub for Atlassian lists `my-kanakupulla` as connected with backfill finished. KANA-16 tracks the end-to-end check of the commit and PR link.
- 2026-12-06: Added payment presets, repeat-by-day and finite schedules, variable amounts, Activity matching, and jewellery advance redemption (`planned_payment.dart`, `planning_workflow.dart`, `lib/ui/screens/`, `planned_payment_presets_test.dart`). Analysis, the bundle build and 270 Flutter tests passed. Android and hosted Supabase verification are pending.
- 2026-12-06: Linked confirmed planned transfers to personal goals, added contribution and purchase history, and separated deposit maturity from payout (`savings_workflow.dart`, `planning_workflow.dart`, `lib/ui/screens/`, `test/savings_planning_test.dart`). Analysis, the bundle build and 265 Flutter tests passed. Gradle blocked Android verification. Hosted savings sync migration and verification are pending.
- 2026-12-06: Restored IndusInd Bank, City Union Bank and other banks without usable logos to the picker. Home also shows initials for identified banks without logos (`bank_picker.dart`, `bank_logo.dart`, `wallet_accounts_grid.dart`, `bank_details_test.dart`). Analysis, the bundle build and 260 Flutter tests passed. Android device verification is pending.
- 2026-12-06: Split Flutter routes into screen folders, moved reusable widgets and scopes into `lib/ui/common/`, and updated app and test imports (`lib/ui/`, `lib/bootstrap/`, `test/`, `docs/architecture.md`).
