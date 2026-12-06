# Kanakupulla agent guide

Android-first Flutter app (`finance_app`, Dart ^3.13) for INR personal books and opt-in Together sharing. Google sign-in is optional. Records come from manual entry, on-device SMS, and CSV/XLSX/PDF statements.

## Start here

- Check `git status --short`. Trace the affected path with `rg` and open its tests. Read linked docs only for the area you are changing.
- Before finishing **every change**, update the affected guidance, status, or paths here and add one dated line under **Recent changes**. Name the affected files and any pending verification or deployment. Keep five entries here and move older lines to [the archive](docs/change-log.md).
- Add or update tests for behavior changes. Run `flutter analyze` and `flutter test` before calling work complete. Record any verification blocker.

## Where to edit

| Area | Start here |
| --- | --- |
| Amounts, postings, cards, bank details, budgets, debts and planning rules | `lib/domain/`; keep it independent of other layers and Flutter |
| Ledger writes, debt, planning and import reconciliation | `lib/application/app_controller.dart` and its workflow files; route writes through `AppController` |
| Identity, saves and local upgrades | `lib/application/book_session.dart`, `lib/data/device_book_store.dart`, `local_db.dart` (per-owner SQLite v8), `local_book.dart` (legacy format) |
| Screens, navigation, theme | `lib/ui/screens/`, `lib/ui/shell.dart`, `lib/ui/theme.dart`; read through `LedgerReader` and use application interfaces for services |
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

- Hosted Supabase pending as of 2026-12-06. Apply the one-time budget and bank details migrations (`20261205120000`, `20261205130000`) in order.
- Bank logos use pinned jsDelivr SVGs for 45 banks. Six banks lack SVGs and nine use monograms because of rendering issues. No upload is needed.
- `supabase/patches/settlement_write_boundary.sql` awaits promotion to a migration.
- Upstream logo permission is pending. Physical Android and live Supabase verification are open.

## Read on demand

[User flows](README.md) · [Architecture and privacy](docs/architecture.md) · [Release checks](docs/backlog.md) · [Bank logo source and licence](docs/bank-logos.md) · [Archived changes](docs/change-log.md)

## Recent changes

- 2026-12-06: Kept newer queued edits from being dropped when an earlier book write fails (`lib/application/book_session.dart`, `test/book_session_test.dart`). No device or cloud changes.
- 2026-12-06: Fixed recurring bills stalling after an already-posted payment; catch-up resumes without duplicates and saves the updated schedule (`lib/application/planning_workflow.dart`, `test/personal_book_test.dart`). Not deployed.
- 2026-12-06: Removed the unused bank-logo PNGs and bucket migration. Bank logos now use the pinned CDN and device cache (`docs/bank-logos.md`).
- 2026-12-06: Simplified the logo downloader and dropped a timing-dependent widget test (`bank_logo_cache.dart`, `bank_logo_test.dart`).
- 2026-12-06: Switched logos to pinned jsDelivr SVGs, kept the device cache, and used monograms for nine incompatible SVGs (`bank_logo_sources.dart`, `bank_logo_cache.dart`, `bank_logo.dart`, `docs/bank-logos.md`). Pinned assets rendered locally. Live CDN fetch remains unverified.
