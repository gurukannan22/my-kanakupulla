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
| Identity, saves and local upgrades | `lib/application/book_session.dart`, `lib/data/device_book_store.dart`, `local_db.dart` (per-owner SQLite v9), `local_book.dart` (legacy format) |
| Screens, navigation, theme | `lib/ui/screens/<screen>/` for routes and their widgets, `lib/ui/common/` for shared widgets and scopes, `lib/ui/shell/` for navigation, and `lib/ui/theme.dart` for theme tokens. Read shared state through Riverpod, read ledger data through `LedgerReader`, and write through `AppController` |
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

- Bank logos use pinned jsDelivr SVGs and the official Tamil Nadu Grama Bank emblem. The same searchable picker lists the full bank catalog for bank accounts and card providers. Account displays use the shared bank lookup and show initials when a logo is unavailable. Use `account_identity.dart` for account badges and labels. The Accounts list shows financial accounts only.
- Hosted Supabase includes all repository migrations through `20261208184522_settlement_write_boundary.sql`. Verify the settlement journey on two Android devices.
- Upstream logo permission is pending. Physical Android and live Supabase verification are open.

## Read on demand

[Product document and ideas board](https://gurukannan2000.atlassian.net/wiki/pages/viewpage.action?pageId=524289) (Confluence; keep it current when screens, features or data flow change) · [User flows](README.md) · [Architecture and privacy](docs/architecture.md) · [Release checks](docs/backlog.md) · [Bank logo source and licence](docs/bank-logos.md) · [Archived changes](docs/change-log.md)

## Recent changes

- 2026-12-11: Expanded the Confluence whiteboard "Kanakupulla: screens, fields and data links" in place into one whole-app board: 11 screen lanes with each screen's fields and the records it saves and reads, plus a data map of 29 record types with their relationships and cardinality written inside each box (Confluence only; `AGENTS.md`, `docs/change-log.md`). Board render verified through the PNG export; no app code changed.
- 2026-12-09: Built an app-wide spring physics and snappy motion system (`lib/ui/common/control_animation.dart`, `push_page.dart`, `glass_press.dart`, `theme.dart`) with `SpringCurve`, `SnappyPageTransitionsBuilder`/`SnappyPageRoute`, `kSheetAnimationStyle`, `SnappySwitcher`, and `SnappySize` honoring Reduce Motion, upgraded `Shell` (`select` scoping, filled `selectedIcon`s, animated FAB & title), interactive controls (`KCard`, `MenuRow`, `PillChoices`, `KProgress`, `GoalCard`, `TxRow` `RepaintBoundary`, `TransactionKindStrip`, `AddSheet`), and key screens (`HomeScreen`, `NetWorthCard` sparkline, `SpendingCard` donut, `EntryFormScreen` calculator key springs & panel swap, `TransactionsScreen`, `OnlineCoupleScreen`, `MoreScreen`), verified by `test/app_motion_test.dart`, scoped `flutter analyze` (0 issues), 208 tests across 19 active suites, and `flutter build bundle`. Repo-wide `flutter analyze`/drawer tests (`shell_motion_test`, `widget_test`, `mobile_usability_test`, `runtime_error_test`, `account_balance_test`) remain blocked by pre-existing `lib/ui/shell/wallet_menu.dart` and drawer references; physical Android device verification is pending.
- 2026-12-09: Added distinct category colors (`planColors`) to `PlanHub`, `MoreScreen` (`Record settings` and `Hide balances`), and added `AppVersionLabel` + Android `kanakupulla/app` version channel below the `Brand` logo on `MoreScreen` (`lib/ui/screens/planner/plan_presentation.dart`, `plan_hub.dart`, `lib/ui/common/app_version.dart`, `lib/ui/screens/more/more_screen.dart`, `android/app/src/main/kotlin/dev/local/finance_app/MainActivity.kt`, `test/brand_assets_test.dart`, `test/planned_payment_presets_test.dart`, `test/secondary_layout_test.dart`). Scoped `flutter analyze` (0 issues), 157 tests, and Android `:app:compileDebugKotlin` verified; repo-wide `flutter analyze`/full test suite remains blocked by pre-existing edits in `lib/ui/shell/wallet_menu.dart` and drawer tests. Physical Android device verification is pending.
- 2026-12-09: Removed dead dummy/demo screens (`statement_review`, `review`, `couple`, `shared_expenses`) and upgraded Together UI, UX, and functionality (`lib/application/together_repository.dart`, `lib/data/supabase_together_repository.dart`, `lib/ui/screens/online_couple/together_tab.dart`, `online_couple_screen.dart`, `shared_amount_form.dart`, `test/together_screen_test.dart`, `test/shared_amount_form_test.dart`, `test/secondary_layout_test.dart`). Added `TogetherFailure` error mapping, partner profile lookup, pairing code normalization/copying, split presets, non-blocking refresh/pinned error banner, dialogs before busy state, and Material 3 cards/progress meters. Scoped `flutter analyze` (0 issues) and 154 tests passed; repo-wide `flutter analyze`/full test suite remains blocked by pre-existing edits in `lib/ui/shell/wallet_menu.dart` and drawer tests. Two-device Android + live Supabase verification is pending.
- 2026-12-09: Consolidated all settings (`AccountGroup`, `Record settings` for rules and templates, `Appearance`, `Hide balances`, and `Data and display`) directly into `MoreScreen` and removed the separate `SettingsScreen` (`lib/ui/screens/more/more_screen.dart`, `test/brand_assets_test.dart`, `test/secondary_layout_test.dart`; removed `lib/ui/screens/settings/settings_screen.dart`). Scoped `flutter analyze` (0 issues across `more_screen.dart`, `shell.dart`, `brand.dart`, `device_session.dart`, `sign_in_screen.dart`, `brand_assets_test.dart`, `secondary_layout_test.dart`) and 124 tests passed; full repo `flutter analyze`/`flutter test` remains blocked by pre-existing edits in `lib/ui/shell/wallet_menu.dart` (which references `SettingsScreen`) and drawer-based tests such as `shell_motion_test.dart`. Physical Android device verification is pending.
