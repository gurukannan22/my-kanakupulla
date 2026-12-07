# Archived project changes

Recent entries and agent instructions live in [AGENTS.md](../AGENTS.md).

- 2026-12-06: Kept newer queued edits from being dropped when an earlier book write fails (`lib/application/book_session.dart`, `test/book_session_test.dart`). No device or cloud changes.
- 2026-12-06: Fixed recurring bills stalling after an already-posted payment; catch-up resumes without duplicates and saves the updated schedule (`lib/application/planning_workflow.dart`, `test/personal_book_test.dart`). Not deployed.
- 2026-12-06: Removed the unused bank-logo PNGs and bucket migration. Bank logos now use the pinned CDN and device cache (`docs/bank-logos.md`).
- 2026-12-06: Simplified the logo downloader and dropped a timing-dependent widget test (`bank_logo_cache.dart`, `bank_logo_test.dart`).
- 2026-12-06: Switched logos to pinned jsDelivr SVGs, kept the device cache, and used monograms for nine incompatible SVGs (`bank_logo_sources.dart`, `bank_logo_cache.dart`, `bank_logo.dart`, `docs/bank-logos.md`). Pinned assets rendered locally. Live CDN fetch remains unverified.
- 2026-12-06: Shortened the shared guide and added rolling history (`AGENTS.md`, `docs/change-log.md`).
- 2026-12-06: Separated Dart workflows, Flutter UI, storage/device/cloud adapters and startup wiring (`lib/`, `android/`, `docs/architecture.md`). Verified 251 Flutter tests and five Android SMS parser tests.
- 2026-12-06: Added `AGENTS.md` and pointed `CLAUDE.md` at it.
- 2026-12-06: Added 54 bank logo PNGs and upload instructions (`supabase/bank-logos/`, `docs/bank-logos.md`).
- 2026-12-05: Added bank logo display, caching and bucket migration (`bank_logo.dart`, `bank_logo_cache.dart`, `supabase/migrations/`).
- 2026-12-05: Bank details on accounts (`bank_details.dart`, `bank_fields.dart`, Account Detail card, sqflite v8, migration).
- 2026-12-05: One-time budgets; Records and Record Detail restyle; account colours on the Accounts list; expense and income arrows swapped to match.
- 2026-12-05: Wallet-style dark redesign, light mode, coloured icons, debts redesign, couple-mode rules.
- Earlier history: `git log --oneline`.
