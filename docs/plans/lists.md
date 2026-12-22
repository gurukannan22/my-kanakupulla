# KANA-21 plan: unified Lists (Shopping & Split) and Repayment type

Jira: [KANA-21](https://gurukannan2000.atlassian.net/browse/KANA-21). This plan maps KANA-21 onto the codebase as verified on 2026-12-16 and captures conflicts or design decisions for review before writing code.

---

## 1. Verified codebase facts & conflicts with the issue

| Area | Issue assumes | Verified codebase state | Decision / Proposal |
| --- | --- | --- | --- |
| **Existing `Debts` repayments** | Existing `Debts` repayments were recorded as `Income`, inflating income totals. | [`DebtWorkflow.repayDebt`](lib/application/debt_workflow.dart) records repayments as `TransactionKind.transfer` (`id: 'debt-repay-${debt.id}-${micros}'`, `category: 'Debt repayment'`, postings `[Posting(acct.id, ±applied), Posting('equity', ∓applied)]`), so they did **not** inflate `summarize()`, though manually entered / imported `Income` credits for loan returns or unlinked `debt-repay-<ts>` rows did. | Migrate `DebtKind.lent` repayments (`debt-repay-<debtId>-*`) to `TransactionKind.repayment` with `settlesDebtId = debt.id` while keeping `[Posting(acct.id, +applied), Posting('equity', -applied)]` so double-entry zero-sum invariants hold. Flag legacy `debt-repay-<ts>` and unlinked credits matching open `DebtKind.lent` records in Needs Review (`"Is this a repayment?"`). Leave `DebtKind.borrowed` repayments untouched as `TransactionKind.transfer`. |
| **Statement / SMS import matching** | Imported credits match `Repayment` records without duplicate entries. | `_eligibleImportRecord` in [`lib/application/import_review.dart`](lib/application/import_review.dart) rejects **every** transaction containing an `'equity'` posting (`!record.postings.any((p) => p.accountId == 'equity')`). | Allow `record.kind == TransactionKind.repayment` (when `balanceAdjustmentPaise == null`) in `_eligibleImportRecord` so statement/SMS credits match existing `Repayment` records without double-posting. |
| **Leo's share precision on `LedgerTransaction`** | A linked personal expense counts **only Leo's share** as spending and the rest as receivable, exact to the paisa. | [`Split`](lib/domain/ledger.dart) only stores `(paidByMe, myShareBps)` (`0..10000` basis points), which cannot represent exact-paisa unequal splits, item splits, or multi-person shares (e.g. `1/3` of ₹1,000 or ₹1,234.56 share out of ₹4,000) without rounding drift. | Add nullable `int? mySharePaise` to `Split` (or `LinkedShare` on `LedgerTransaction`, persisted in SQLite, `local_book.dart`, and Postgres). When present, `mySharePaise` overrides `myShareBps` in `expenseShares()`, `summarize()`, `budgetSpent()`, `SpendingCard`, and `ReportsScreen`, keeping the account posting at the full bank/card movement and tracking the exact difference as receivable. |
| **Multi-currency & `THB`** | Foreign-currency trips (e.g. Bangkok `THB`) store currency + conversion rate at entry time, converting to INR once. | `ForeignCurrency` in [`lib/domain/money.dart`](lib/domain/money.dart) is an 8-item enum (`USD, EUR, GBP, AED, SGD, AUD, CAD, JPY`) with **no `THB`** and no rate field. | Store ISO `currencyCode` (`String`, default `'INR'`) + `minorUnits` + `rateToInrMicros` (`int`, 1 unit = INR paise * rateMicros / 1e6, or `BigInt`-safe integer arithmetic) + `amountPaise` (`amount_inr`) on `list_entry`. Expand currency catalogue in `money.dart` to include `THB` and common travel currencies. If linked to Leo's personal `LedgerTransaction`, the transaction's INR `amountPaise` overrides Leo's INR cost for that entry so card forex markups never distort friends' shares. |
| **Together splits & offline support** | Existing Together shared splits migrate into Together Split lists, and Lists work offline and sync live with partner. | `LocalDatabase` (`kanakupulla_<owner>.db`, SQLite v10) and `local_book.dart` only store the `'me'` workspace. Together splits live solely in Supabase (`transactions` with `visibility='shared'`, `settlements`, [`SupabaseTogetherRepository`](lib/data/supabase_together_repository.dart)) and `DemoRepository`. | Persist both `private` and cached `together` lists in `LocalDatabase`. Private lists serialize into `local_book.dart` / `personal_sync` encrypted backups; Together lists sync row-by-row with Supabase (`lists`, `list_members`, `list_entries`, `list_entry_shares`, `list_payments`, `list_items`) protected by workspace membership RLS, supporting offline edits queued with `updated_at` / deterministic IDs. |
| **Outbound PDF generation & Tamil script** | Exported A4 PDFs must render cleanly with the app logo, typography, and Tamil / Indian scripts, testable in automated checks, with zero web links. | `pubspec.yaml` has **no** PDF writer (`pdfbox-android` in Gradle is read-only for bank statement text extraction). | **Decision required (Section 8):** Recommend **Option A** (add pure-Dart `pdf` package + bundled Noto Sans & Noto Sans Tamil font subset in `assets/fonts/`) so `flutter test` can directly generate and verify `%PDF-1.x` bytes, Tamil/English text, and exact table figures without requiring an emulator, vs **Option B** (Android `android.graphics.pdf.PdfDocument` + `StaticLayout` via `MethodChannel`, zero font asset weight, OS HarfBuzz shaping, but untestable in Dart VM `flutter test`). |
| **Brand guideline document** | Reuse the app's existing brand file, colours, fonts, and logo asset. | No standalone brand guideline `.md`/`.pdf` exists in the repo; brand tokens are canonical in [`K`](lib/ui/theme.dart) (`K.canvas`, `K.surface`, `K.button`, `K.expense`, `K.income`, `K.positive`, `K.destructive`, `K.muted`, `K.border`, `DM Sans` via `GoogleFonts.dmSans`) and [`BrandAssets`](lib/ui/common/brand.dart) (`assets/brand/logo.svg`, `logo_lockup.png`, `#245c43` tile, `#92aa70` accent dot). | Reuse `BrandAssets` and `K` palette tokens directly in the PDF template (`#245c43` brand mark/header accent, `#1b1d21` / `#5f6368` ink, `#1e8a47` positive, `#d32f2f` owed/negative, `#dadce0` table rules, `tabularFigures`). |
| **Postgres `transaction_kind` enum** | Add `'repayment'` as a fourth transaction kind app-wide. | `public.transaction_kind` in [`20261129140000_initial_schema.sql`](supabase/migrations/20261129140000_initial_schema.sql) is `enum ('expense', 'income', 'transfer')`. | Run `alter type public.transaction_kind add value if not exists 'repayment';` in its own pre-statement/migration step before adding columns, constraints, or updating `sync_personal_book_*` / `get_personal_book`. |
| **Replacing both Shopping entry points** | One `"Lists"` screen replaces Home `"Shopping lists"` and Plan `"Shopping list"`. | [`HomeScreen`](lib/ui/screens/home/home_screen.dart) quick actions has `'Shopping lists'` -> `PlannerScreen(PlanType.shopping)` and [`PlanHub`](lib/ui/screens/planner/plan_hub.dart) has `PlanType.shopping` `'Shopping list'`. | Replace both with `'Lists'` -> `ListsScreen()` in Phase 1. Keep `PlanType.shopping` temporarily in enum/decoders solely to migrate existing data cleanly, then remove `PlanType.shopping` from UI and tests. |

---

## 2. Data model (Domain, SQLite, Encrypted Backup & Supabase)

### 2.1 Domain entities (`lib/domain/lists.dart`, `lib/domain/ledger.dart`, `lib/domain/planner.dart`)

All monetary values are **signed or non-negative integer paise**. Computed member balances are **never stored** in any database table or JSON payload.

1. **`AppList` (`lists` table)**
   - `id: String` (UUID or deterministic migration key)
   - `workspaceId: String` (`'me'` or `'together'` locally; mapped to workspace UUID in Supabase)
   - `name: String` (trimmed, 1..80 chars)
   - `type: ListType` (`shopping` | `split`)
   - `visibility: ListVisibility` (`private` | `together`)
   - `currency: String` (default `'INR'`)
   - `status: ListStatus` (`active` | `settled` | `archived`)
   - `lockedAt: DateTime?` (`null` = unlocked / `"Not final"` on PDF & Split screen; set = locked against casual edits until explicitly unlocked)
   - `createdAt: DateTime`, `updatedAt: DateTime`
   - `migratedFrom: String?` (unique per workspace/idempotency guard, e.g. `'plan_shopping:me'`, `'together_split:2026-12'`)

2. **`ListItem` (`list_items` table — Shopping type)**
   - `id: String`, `listId: String`
   - `name: String`
   - `quantity: int` (or decimal-scaled milli-units / string label + numeric `qtyMillis` so `500 g`, `2 pcs`, `1.5 kg` work cleanly; unit is free text like `'kg'`, `'g'`, `'L'`, `'pcs'`, `''`)
   - `unit: String`
   - `estimatedPaise: int` (optional MRP / estimate per item or line, `>= 0`)
   - `actualPaise: int?` (optional line override when purchased)
   - `state: ShoppingItemState` (`pending` | `picked` | `notFound`)
   - `carriedFromListId: String?`
   - `sortOrder: int`, `updatedAt: DateTime`
   - Shopping list billing metadata on `AppList` or companion `shoppingMeta` (`billTotalPaise: int?`, `linkedTransactionIds: List<String>` for 1-expense or 2-method split save so the save is reversible/non-duplicating).

3. **`ListMember` (`list_members` table — Split type)**
   - `id: String`, `listId: String`
   - `name: String`
   - `upiId: String?` (used for UPI deep-link in PDF & in-app Settle Up)
   - `userId: String?` (for Together partner UUID or `'me'` identity)
   - `isMe: bool` (`true` for Leo; at most one non-kitty `'Me'` per list)
   - `isKitty: bool` (`true` for pooled fund / kitty member)
   - `coupleUnitId: String?` (members sharing a non-null `coupleUnitId` merge into one household settlement unit in Settle Up)
   - `joinedAt: DateTime`, `leftAt: DateTime?`
   - `sortOrder: int` (authoritative deterministic tie-breaker after payer for rounding remainders)

4. **`ListEntry` (`list_entries` table — Split type)**
   - `id: String`, `listId: String`
   - `title: String`, `date: DateTime`, `category: String`, `note: String`
   - `kind: ListEntryKind` (`expense` | `refund`)
   - `refundOfEntryId: String?` (nullable; when set, links to original `ListEntry`)
   - `payerMemberId: String?` (`null` = `"Payer needed"` unassigned state; allowed for drafts, blocks final settlement until assigned)
   - `originalMinor: int` (in `currencyCode`, e.g. satang for `THB`, paise for `INR`)
   - `currencyCode: String` (default `'INR'`)
   - `rateToInrMicros: int` (1,000,000 for INR; stored snapshot at entry time so historical entries never shift when rates change)
   - `amountPaise: int` (authoritative INR paise for this entry; if `linkedTransactionId != null` and paid by Me, Leo's linked personal transaction's `amountPaise` is used directly or overrides `amountPaise`)
   - `splitMode: SplitMode` (`equal` | `exact` | `percent` | `shares` | `item`)
   - `taxPaise: int`, `tipPaise: int`, `discountPaise: int` (for `item` mode, spread proportionally over item subtotals before remainder rounding)
   - `linkedTransactionId: String?` (unique partial index — one personal ledger record links to at most **one** list entry)
   - `linkedPlannerItemId: String?` + `occurrenceKey: String?` (unique per `(listId, linkedPlannerItemId, occurrenceKey)` so linked `PlanType.bill` executions are idempotent across offline/multi-device sync)
   - `updatedAt: DateTime`

5. **`ListEntryItem` & `ListEntryShare` (`list_entry_items`, `list_entry_shares` tables)**
   - `ListEntryItem`: `id`, `entryId`, `name`, `amountPaise` (or `originalMinor`), `participantMemberIds: List<String>`, `sortOrder`.
   - `ListEntryShare`: `entryId`, `memberId`, `sharePaise: int`, `inputValue: int` (weight/bps/percent/exact for clean re-editing), `included: bool`. Invariant: `sum(sharePaise) == entry.amountPaise`.

6. **`ListPayment` (`list_payments` table — Split type)**
   - `id: String`, `listId: String`
   - `fromMemberId: String`, `toMemberId: String` (`from != to`)
   - `amountPaise: int` (`> 0`)
   - `date: DateTime`, `note: String`
   - `linkedTransactionId: String?` (unique — links to either a `TransactionKind.repayment` when `toMember.isMe`, or `TransactionKind.expense` when `fromMember.isMe`, or `null` for two third parties settling outside Leo's book)
   - `updatedAt: DateTime`

7. **`LedgerTransaction` additions (`lib/domain/ledger.dart`)**
   - `TransactionKind`: `{ expense, income, transfer, repayment }`
   - `Split`: add `final int? mySharePaise;` (optional exact share override in paise)
   - Add optional link metadata on `LedgerTransaction`:
     - `settlesListPaymentId: String?`
     - `settlesDebtId: String?`
     - `linkedListId: String?` (for shopping 1-expense / split-method links)
     - `linkedListEntryId: String?`
     - Invariant: at most one of `settlesListPaymentId` and `settlesDebtId` is non-null, and only when `kind == TransactionKind.repayment` (or `settlesDebtId` on `transfer` for `DebtKind.borrowed` if desired — keeping repayment links strictly typed).

8. **`PlannerItem` additions (`lib/domain/planner.dart`)**
   - Add `final String? linkedListId;` (stored in `payment_details` JSONB in Postgres & `payment_details` TEXT in SQLite to avoid redundant column churn, and serialized in `PlannerItem.toJson()`). When a `PlanType.bill` linked to a Split list is recorded/auto-posted, it creates a `ListEntry` with deterministic id `'plan-${item.id}-${calendarDate(dueDate)}'`.

### 2.2 Storage & Sync Mapping

- **SQLite (`lib/data/local_db.dart`)**:
  - **v11 (Phase 1)**: Add `lists`, `list_items` tables + indexes; add `local_book.dart` `"lists"` / `"listItems"` keys; update `DatabaseBookStore` dirty-slice tracking (`lists`, `list_items`).
  - **v12 (Phase 2/3)**: Add `list_members`, `list_entries`, `list_entry_items`, `list_entry_shares`, `list_payments` tables; add `transactions` columns (`my_share_paise`, `settles_list_payment_id`, `settles_debt_id`, `linked_list_id`, `linked_list_entry_id`) with unique partial indexes on `linked_transaction_id` / `settles_*` to prevent double links at the DB layer.
- **Encrypted Backup & Personal Sync (`lib/data/local_book.dart`, `backup.dart`, `personal_sync.dart`)**:
  - Include `'lists'` (private lists + all child items/members/entries/shares/payments) inside `encodeBook` / `decodeBook` so zero-knowledge encrypted `personal_sync` and file backups preserve private lists automatically.
- **Supabase (`supabase/patches/20261217...`, moved to `supabase/migrations/` when approved)**:
  - `alter type public.transaction_kind add value if not exists 'repayment';`
  - Add columns to `public.transactions`: `owner_share_paise bigint`, `settles_list_payment_id uuid`, `settles_debt_id uuid`, `linked_list_entry_id uuid`, plus check `num_nonnulls(settles_list_payment_id, settles_debt_id) <= 1`.
  - Add `public.lists`, `public.list_items`, `public.list_members`, `public.list_entries`, `public.list_entry_items`, `public.list_entry_shares`, `public.list_payments` tables with `workspace_id`, `owner_id`, `updated_at` triggers, and strict RLS policies:
    - Restrictive policy: `workspace_id in (select private.my_workspace_ids())` (personal workspace for `private` lists, active `couple_links` together workspace for `together` lists).
    - For `together` lists: **both** partners in the active `couple_links` row can read, insert, update, and delete entries/items/payments in that `lists` workspace (replacing old `owner_id = auth.uid()` restriction on shared list items so partner can edit/pick items live!).
    - Personal accounts, personal ledger balances, and private transactions **remain strictly hidden** by personal workspace RLS (`visibility = 'private'`), never exposed to `together` lists or partner queries.
  - Update `get_personal_book(uuid)` and `sync_personal_book_*` RPCs to sync `lists` / `repayment` / link columns for personal workspace, while `SupabaseTogetherRepository` (and/or a dedicated `TogetherListsRepository` / `ListsSync`) syncs `together` lists directly via authenticated Supabase client + Realtime/refresh.

---

## 3. Pure Dart Split Engine (`lib/domain/list_split_engine.dart`)

Pure Dart (`domain/` only, zero Flutter/`dart:ui`/`dart:io` imports). Every calculation works exclusively in integer paise (`int`).

### 3.1 Share Allocation & Largest-Remainder Rounding
Given `totalPaise` and active participants ordered `[payerFirst, ...othersBySortOrder]`:
1. **Equal**: `weight = 1` for each included member.
2. **Shares**: `weight = memberShares` (`>= 0`).
3. **Percent**: weights in basis points summing to `10,000` (validated before commit).
4. **Exact**: directly validated `sum(shares) == totalPaise` (no remainder needed).
5. **Item-level**:
   - Each `ListEntryItem` splits `itemAmountPaise` equally (or weighted) among its tagged participants using largest remainder (ordered payer-first).
   - `tax + tip - discount` (net adjustment `extrasPaise`) is allocated proportionally across participants based on their item subtotals using largest remainder (payer-first); zero-subtotal entries fall back to equal among entry participants.
   - Final entry shares are the sum of each participant's item shares + extra share, guaranteed `sum == totalPaise`.
- **Largest-Remainder Algorithm**:
  - `floorShare[i] = (totalPaise * weight[i]) ~/ sumWeights`
  - `remainder = totalPaise - sum(floorShare)`
  - Sort indices by descending fractional remainder `(totalPaise * weight[i]) % sumWeights`, breaking ties strictly by **payer first (`memberId == payerMemberId`)**, then `member.sortOrder`, then `member.id`. Distribute `1` paisa to each of the first `remainder` indices.
  - Guaranteed invariant: `sum(shares) == totalPaise` for every entry, positive or refund.

### 3.2 Currency Conversion
- `amountPaise = ((originalMinor * rateToInrMicros) + halfScale) ~/ scale`, where `scale = pow(10, currencyDigits) * 1_000_000`.
- Stored on the entry at creation/edit time. When linked to Leo's personal `LedgerTransaction`, `entry.amountPaise` is synced from `transaction.amountPaise` so bank forex charges are reflected once without altering rate snapshots for unlinked entries.

### 3.3 Join / Left Dates, Kitty & Couple Units
- **Active members for entry date**: `member` is eligible by default for a new entry if `!member.isKitty` (kitty can still be chosen as **payer**, or manually toggled as participant if needed) and `member.joinedAt <= entry.date && (member.leftAt == null || entry.date <= member.leftAt)`. Existing entries preserve their saved `list_entry_share` rows regardless of later join/leave edits.
- **Member Net Balance** (positive = owed money / creditor; negative = owes money / debtor):
  - For each `ListEntry` with assigned `payerMemberId` and `kind == expense`:
    - `balance[payer] += entry.amountPaise`
    - For each share `(m, s)`: `balance[m] -= s`
  - For each `ListEntry` with `kind == refund`:
    - `balance[payer] -= entry.amountPaise` (payer received the refund)
    - For each share `(m, s)`: `balance[m] += s`
  - For each `ListPayment` (`from -> to`, `amount`):
    - `balance[from] += amount`
    - `balance[to] -= amount`
  - **Kitty handling**: A `kitty` member starts at `0`, gains `+amount` from member contributions (`ListPayment(from: member, to: kitty)`), and loses `-entry.amountPaise` when kitty pays an expense. Before generating final Settle Up transfers, any remaining non-zero kitty balance (positive = unspent surplus to refund, negative = overspend to cover) is folded back proportionally (or equally across active non-kitty members using largest-remainder) into member balances so `kitty` nets to `0` and all real members settle cleanly.
  - **Couple units**: Members sharing a `coupleUnitId` sum their individual balances into one unit balance before greedy settle-up (suppressing internal couple transfers; internal unit share breakdown stays visible in the detailed table).

### 3.4 Greedy Settle Up
1. Guard: if any entry has `payerMemberId == null`, flag `unassignedEntryCount > 0` (`"Payer needed"` warning) and compute balances over assigned entries only while warning that settlement is incomplete.
2. Separate members (post couple-unit grouping & kitty folding) into creditors (`balance > 0`, sorted descending) and debtors (`balance < 0`, sorted by `abs(balance)` descending), deterministic tie-break by `sortOrder` / `id`.
3. Repeatedly match top creditor `C` and top debtor `D` with `transfer = min(C.rem, D.rem)`, emit `SuggestedTransfer(from: D, to: C, amountPaise: transfer)`, decrement both, advance exhausted pointer. Produces minimal or near-minimal transfers summing identically to `0`.

---

## 4. `Repayment` Transaction Type & Totals / Charts / Budgets Exclusion

### 4.1 Semantics
| Scenario | Ledger `TransactionKind` | Postings | Spending (`summarize` / `SpendingCard` / `Reports` / `Budgets`) | Income (`summarize` / `Reports`) | Account Balance & `netWorth` |
| --- | --- | --- | --- | --- | --- |
| Friend pays Leo back (Split list settlement or `Debts` `DebtKind.lent` repayment) | `TransactionKind.repayment` | `[Posting(acct, +amount), Posting('equity', -amount)]` | **Excluded** (`0`) | **Excluded** (`0`) | Account `+amount`, Net worth `+amount` |
| Leo pays a Split entry (`₹4,000`, Leo's share `₹1,000`) & links it | `TransactionKind.expense` (`Split(paidByMe: true, mySharePaise: 100000)`) | `[Posting(acct, -400000), Posting('expense', +400000)]` | **`₹1,000`** (`mySharePaise`) | `0` | Account `-400,000`, Receivable `+300,000` (shown in Lists / Net owed) |
| Friend pays a Split entry (`₹4,000`, Leo's share `₹1,000`) & Leo later pays friend back `₹1,000` | `TransactionKind.expense` (`category` from entry / `'Split settlement'`, linked to `ListPayment`) | `[Posting(acct, -100000), Posting('expense', +100000)]` | **`₹1,000`** (counted **once**, when Leo pays back) | `0` | Account `-100,000` |
| Leo repays money he borrowed (`DebtKind.borrowed`) | `TransactionKind.transfer` (unchanged) | `[Posting(acct, -amount), Posting('equity', +amount)]` | `0` | `0` | Account `-amount` |

### 4.2 Exhaustive Audit of Every Place Touching `TransactionKind` / Totals
All switches and filters over `TransactionKind` must explicitly handle `TransactionKind.repayment`:
- **Domain**:
  - [`lib/domain/ledger.dart`](lib/domain/ledger.dart): `TransactionKind` enum; `expenseShares()` (use `t.split?.mySharePaise` when present, plus refund cumulative ratio over `mySharePaise`); `summarize()` (`income` excludes `repayment`, `expense` reads `expenseShares()`); `netWorth()` (includes `repayment` account posting automatically); `accountBalance()` (includes `repayment` automatically).
  - [`lib/domain/budget.dart`](lib/domain/budget.dart): `budgetSpent()` (only `TransactionKind.expense`, uses `expenseShares()` -> counts Leo's share only, excludes `repayment`).
  - [`lib/domain/payment_capture_rules.dart`](lib/domain/payment_capture_rules.dart), [`lib/domain/statement_line.dart`](lib/domain/statement_line.dart).
- **Application**:
  - [`lib/application/app_controller.dart`](lib/application/app_controller.dart): `addTransaction`, `revise` (allow `income <-> repayment` conversion), `removeTransaction` (clear/unlink `settlesListPaymentId` / `linkedListEntryId` or revert `Debt.repaidPaise` if linked), `captureDraft` & `recordCapture` (suggest `Repayment` when an incoming credit matches an open owed amount in a Split list or `DebtKind.lent`).
  - [`lib/application/debt_workflow.dart`](lib/application/debt_workflow.dart): `repayDebt` posts `TransactionKind.repayment` with `settlesDebtId = debt.id` when `debt.kind == DebtKind.lent`, keeps `TransactionKind.transfer` when `DebtKind.borrowed`. `recordsForDebt` checks `t.settlesDebtId == debt.id` (falling back to legacy `_repaymentDebtId`).
  - [`lib/application/import_review.dart`](lib/application/import_review.dart): allow `TransactionKind.repayment` in `_eligibleImportRecord`; expose candidate `ListPayment` / `DebtKind.lent` repayment matches for positive statement/SMS lines (`"Repayment from <Person> for <List/Debt>?"`).
  - [`lib/application/planning_workflow.dart`](lib/application/planning_workflow.dart), [`lib/application/savings_workflow.dart`](lib/application/savings_workflow.dart), [`lib/application/gold_loan_workflow.dart`](lib/application/gold_loan_workflow.dart): ensure `repayment` never matches income/expense/transfer heuristics.
- **Data**:
  - [`lib/data/local_db.dart`](lib/data/local_db.dart), [`lib/data/local_book.dart`](lib/data/local_book.dart), [`lib/data/supabase_db.dart`](lib/data/supabase_db.dart), [`lib/data/statements.dart`](lib/data/statements.dart) (`ledgerCsv` exports `Type: repayment`).
- **UI**:
  - [`lib/ui/common/ledger_icons.dart`](lib/ui/common/ledger_icons.dart): `kindLabel` -> `'Repayment'`.
  - [`lib/ui/common/record_presentation.dart`](lib/ui/common/record_presentation.dart): `signedAmount` (`+₹...`), `recordSignedPaise` (`+amountPaise`), `recordHeading` (`'Repayment'` or category), `recordAmountColor` (`K.positive`), `recordRoute` (shows destination account).
  - [`lib/ui/common/transaction_form_parts.dart`](lib/ui/common/transaction_form_parts.dart): icon (`Icons.call_received_rounded` / `Icons.handshake_outlined`), colour (`K.positive`), `KindPicker` includes `Repayment`.
  - [`lib/ui/screens/add_sheet/add_sheet.dart`](lib/ui/screens/add_sheet/add_sheet.dart): fourth tile **`Repayment`** (`EntryKind.repayment`) in private mode, with optional quick selector to link an open Split payment or `DebtKind.lent`.
  - [`lib/ui/screens/entry_form/entry_form_screen.dart`](lib/ui/screens/entry_form/entry_form_screen.dart): add `EntryKind.repayment`; category defaults to `'Repayment'`; optional link to open Split list member owed balance or Debt lent.
  - [`lib/ui/screens/record_editor/record_editor.dart`](lib/ui/screens/record_editor/record_editor.dart): allow editing `Repayment` and switching `Income <-> Repayment` (`KindPicker`).
  - [`lib/ui/screens/transactions/transactions_screen.dart`](lib/ui/screens/transactions/transactions_screen.dart): add `'Repayment'` filter pill alongside `All`, `Expenses`, `Income`, `Transfers`, `Shared`.
  - [`lib/ui/screens/home/month_card.dart`](lib/ui/screens/home/month_card.dart), [`lib/ui/screens/home/spending_card.dart`](lib/ui/screens/home/spending_card.dart), [`lib/ui/screens/reports/reports_screen.dart`](lib/ui/screens/reports/reports_screen.dart): already driven by `summarize()` and `t.kind == TransactionKind.expense`, verified to exclude `repayment` and count only Leo's share.
  - [`lib/ui/screens/debt_records/debt_records_page.dart`](lib/ui/screens/debt_records/debt_records_page.dart), [`lib/ui/screens/debt_record_picker/debt_record_picker.dart`](lib/ui/screens/debt_record_picker/debt_record_picker.dart): handle `TransactionKind.repayment` (`+t.amountPaise`, green badge).

---

## 5. Three Idempotent Migrations

All three migrations record deterministic `migrated_from` keys / durable `app_meta` markers (`lists_migrated_v1`, `together_splits_migrated_v1`, `debt_repayments_migrated_v1`) so repeated runs across app restarts or multi-device sync produce zero duplicates.

1. **Migration 1: `PlanType.shopping` -> Shopping List**
   - **Trigger**: Phase 1 startup / book load (if any `PlannerItem(type: PlanType.shopping)` exists and `'plan_shopping:<workspace>'` is not yet migrated).
   - **Mapping**: Creates one `AppList` per workspace (`type: shopping`, `name: 'Shopping list'`, `visibility: workspace == 'together' ? together : private`, `migratedFrom: 'plan_shopping:$workspace'`). Each `PlannerItem` becomes a `ListItem` (`name: item.title`, `estimatedPaise: item.amount`, `unit: item.note`, `state: item.done ? picked : pending`). Removes migrated `PlanType.shopping` items from `planner_items` once persisted.
   - **Cleanup**: Home quick actions (`'Shopping lists'`) and PlanHub (`'Shopping list'`) both become `'Lists'`. `PlanType.shopping` is retired once Migration 1 ships and tests migrate.

2. **Migration 2: Existing Together Shared Splits -> Together Split Lists**
   - **Trigger**: Phase 3, when loading an active Together workspace that has legacy `SharedExpense` / `SharedRepayment` rows not yet tagged `migratedFrom`.
   - **Grouping**: Group legacy `SharedExpense` rows by calendar month of `date` (`'together_split:YYYY-MM'`, named `'Together · MMM YYYY'`, e.g. `'Together · Dec 2026'`). Attach each `SharedRepayment` to the earliest month list with an open balance from that payer (or the latest list in `'together_split:YYYY-MM'`), preserving `settled_on` and exact `amountPaise`. Each list has two members (`Me` and `Partner` mapped to `userId`s).
   - **Balance Check Invariant (Hard Gate)**: Before committing and before hiding the old split section on [`OnlineCoupleScreen`](lib/ui/screens/online_couple/online_couple_screen.dart), assert:
     $$\sum_{\text{list} \in \text{migratedTogetherLists}} \text{splitEngine.balanceOf}(\text{list}, \text{me}) == \text{legacyOverview.balancePaise}$$
     Exact to **0 paise**. If any mismatch occurs, abort hiding old split UI and log an error notice.
   - **Together Tab Post-Migration**: Budgets, Goals, and Monthly Totals remain on the Together tab; the split summary card reads live from Together Split lists (`Lists`) instead of old `SharedExpense` / `SharedRepayment`.

3. **Migration 3: Existing `Debts` Repayments -> `Repayment`**
   - **Trigger**: Phase 2 book upgrade (when `debt_repayments_migrated_v1` is not set).
   - **Deterministic Conversion**:
     - For every `Debt` with `kind == DebtKind.lent`, find transactions matching `'debt-repay-${debt.id}-*'` (using exact `debt.id` suffix parsing, never prefix-guessing). Convert `kind` from `transfer` -> `repayment` and set `settlesDebtId = debt.id`. Preserve `id`, `date`, `title`, and postings `[Posting(acct, +amount), Posting('equity', -amount)]`.
   - **Needs Review Prompts (`"Is this a repayment?"`)**:
     - Legacy ambiguous `'debt-repay-<timestamp>'` (no embedded `debt.id`, like the fixture in [`debt_record_identity_test.dart`](test/debt_record_identity_test.dart)) and any unlinked `TransactionKind.income` record matching an active/repaid `DebtKind.lent` person name or remaining amount are **not** auto-converted; instead they are surfaced with `status = RecordStatus.needsReview` (or a non-destructive review prompt banner) asking `"Is this a repayment for <Person>?"` with one-tap **Mark as Repayment** or **Keep as Income/Transfer**.
   - **Borrowed Debts Untouched**: `DebtKind.borrowed` repayments stay `TransactionKind.transfer`.
   - **One-time Notice**: Store counts (`converted`, `needsReview`) in `app_meta` and display a dismissible one-time summary banner on Home / Activity.

---

## 6. Screens, Navigation & Workflows

### 6.1 Entry Points & Navigation
- **One `"Lists"` entry point**:
  - [`HomeScreen`](lib/ui/screens/home/home_screen.dart) Quick Actions: replace `'Shopping lists'` with **`Lists`** (`Icons.checklist_rounded`, `K.sage`).
  - [`PlanHub`](lib/ui/screens/planner/plan_hub.dart) `'Lists and records'`: replace `'Shopping list'` with **`Lists`** (`Icons.checklist_rounded`, `K.sage`).
  - [`OnlineCoupleScreen`](lib/ui/screens/online_couple/online_couple_screen.dart) (Phase 3): `"Shared split lists"` card opens `ListsScreen(initialVisibility: ListVisibility.together)`.
  - [`DebtsScreen`](lib/ui/screens/debts/debts_screen.dart): `"Money lent"` tab header shows a subtle link/chip `"Split expenses live in Lists →"` opening `ListsScreen(initialType: ListType.split)`.

### 6.2 `ListsScreen` (`lib/ui/screens/lists/lists_screen.dart`)
- Top filter pills (`PillChoices`): `All`, `Shopping`, `Split`, plus scope toggle `Private` / `Together` (when linked).
- Active lists first (showing item count / picked progress for Shopping, or `"You're owed ₹..."` / `"You owe ₹..."` / `"Settled"` / `"Payer needed"` badge for Split), collapsible `Settled & archived` section.
- FAB `+ New list` sheet: Name, Type (`Shopping` / `Split`), Scope (`Private` / `Together` when linked), Currency (for Split, default `INR`). For `Shopping`, if unfound items exist on a previous Shopping list, offer **"Carry over N unfound items"** toggle.

### 6.3 `ShoppingListScreen` (`lib/ui/screens/lists/shopping_list_screen.dart`)
- Item rows: quantity + unit badge (`2 kg`, `500 g`, `1 pc`), estimated MRP, three-state quick tap / swipe actions (**Pending -> Picked**, **Not found** flag).
- Sticky bottom bar:
  - Estimated picked total vs entered **Bill total** (`AmountField`) with live **Gap** pill (`+₹45 over` in `K.peach` / `-₹30 under` in `K.sage`).
  - **Save purchase**:
    - *One expense*: picks account/card, category, date -> creates one `TransactionKind.expense` (`amountPaise = billTotal`), links it to the list, marks list complete.
    - *Split payment (2 methods)*: e.g. UPI/Bank + Voucher/Card (`AmountField` split ensuring `partA + partB == billTotal`) -> creates two linked `TransactionKind.expense` rows sharing the shopping batch reference.
  - **Roll over unfound**: creates a new Shopping list carrying all `notFound` items (reset to `pending`, keeping qty/unit/MRP) with `carriedFromListId` set.

### 6.4 `SplitListScreen` (`lib/ui/screens/lists/split_list_screen.dart`)
- Header card: Scope (`Private` / `Together`), Currency badge, Lock toggle (`Unlocked` / `Locked`), Export PDF button, Menu (Archive, Carry settings, Currency rate, Add member).
- **3 clean tabs**:
  1. **Entries**:
     - Totals strip: `"Total spent"`, `"Your share"` (what counts in your budgets/reports), `"Your net"` (`You're owed` green / `You owe` amber).
     - `"Payer needed"` warning banner if any entry has `payerMemberId == null`.
     - Add entry sheet:
       - Manual entry OR **`Pick from expenses`** (opens searchable list of Leo's personal `TransactionKind.expense` records, hiding/disabling any record already linked to a list entry to enforce 1-to-1 links; fills title, date, category, INR amount, payer = `Me`).
       - Currency selector (default list currency) + editable rate-to-INR when foreign currency selected (`"Rate saved at entry time"`).
       - Payer picker (Member, Kitty, or `"Assign later"`).
       - Split mode picker (`SheetSelectField`): `Equal`, `Exact`, `Percent`, `Shares`, `Item-level` (sub-items + tax/tip/discount proportional spread), plus **Refund** entry mode (`"Refund of entry"` or standalone refund).
  2. **Settle up**:
     - Member balances list (respecting Kitty & Couple unit grouping, showing `"Owed"` / `"Owes"` / `"Settled"`).
     - **Suggested settlements** (greedy minimum transfers) with **`Record payment`** button -> `RecordPaymentSheet`:
       - Pre-fills `from`, `to`, `amount` (`AmountField`).
       - If `to.isMe`: asks account received into -> creates **`TransactionKind.repayment`** linked 1-to-1 to `ListPayment`.
       - If `from.isMe`: asks account paid from & category -> creates **`TransactionKind.expense`** (counting Leo's share once, never twice) linked 1-to-1 to `ListPayment`.
       - If two other members: saves `ListPayment` only (no personal ledger transaction).
     - **Payment history** list with unlink/delete support.
  3. **Members**:
     - Add / edit member (Name, UPI ID for PDF/Settle Up, Couple unit pairing, Kitty toggle, Join date & Left date).
     - Re-linking / archiving members preserves past entries cleanly.

### 6.5 Statement Import & KANA-19 Payment Capture Suggestions
- In [`ImportReviewScreen`](lib/ui/screens/import_review/import_review.dart) and `AppController.captureDraft` (`KANA-19`):
  - For positive credits matching an open `Repayment` candidate (open `DebtKind.lent` remaining balance or `"Owed to you"` member in an active Split list within amount tolerance / name match), show a non-intrusive suggestion banner/chip: **`"Mark as Repayment for <Person> (<List/Debt>)?"`**. Confirming records `TransactionKind.repayment` + creates the `ListPayment` or updates `Debt.repaidPaise` in one step.
  - Never create duplicate `ListEntry` or `ListPayment` when a transaction is already linked (`linkedTransactionId` / `settlesListPaymentId` unique guards).

---

## 7. Branded A4 PDF Export Layout (`lib/data/list_pdf.dart` + `lib/domain/list_pdf_model.dart`)

A pure-Dart `ListPdfReport` builder in `domain/` prepares the exact strings, formatted tabular numbers (`INR ₹...` + foreign totals), sorted Settle Up transfers, member summaries, itemized entries, and payments log so the layout math is 100% unit-tested independently of PDF rendering.

- **Page geometry**: A4 Portrait (`595.28 x 841.89 pt`), `36 pt` (`~12.7 mm`) margins, repeating compact footer (`Page X of Y · Generated <date> · Kanakupulla`).
- **Brand styling (from `BrandAssets` & `K`)**:
  - Top bar: Kanakupulla emblem (`assets/brand/logo_mark.svg` / `#245c43` tile + `kanakupulla.` wordmark with `#92aa70` dot), document title (`list.name`), date range & currency metadata, and status badge:
    - Unlocked -> amber pill **`Not final`** (`#fdf1dc` bg / `#8f5a00` text)
    - Locked -> green pill **`Locked · Final`** (`#e3f4e8` bg / `#1b7a40` text)
    - Unassigned payers present -> warning note `"Some entries still need a payer"`
- **Section order (strictly as specified)**:
  1. **Settle up first**: Clean transfer cards/rows (`From → To`, right-aligned bold INR amount, plus clickable `upi://pay?pa=<upiId>&pn=<name>&am=<rupees>&cu=INR` link when `upiId` is present — **zero web `http/https` links anywhere in the document**). If all settled: green `"All settled · ₹0 pending"` banner.
  2. **Per-person summary table**: Columns `Member | Paid | Share | Settled | Net balance` (tabular right-aligned numbers, positive in `#1e8a47`, negative in `#d32f2f`, Couple units subtly grouped if configured).
  3. **Entries & item breakdown**: Chronological/reverse-chronological table (`Date | Description & category | Paid by | Original / Rate | INR Total | Shares breakdown`). Item-level entries expand their sub-items + tax/tip/discount below the row. Refunds display in green with `Refund` tag.
  4. **Payments recorded**: `Date | From → To | Amount | Note`.
- **Fonts & Scripts**: Render with Noto Sans + Noto Sans Tamil (or Android `StaticLayout` — see Section 8 decision) so Tamil member names, item descriptions, and notes render cleanly alongside `₹` and tabular numbers.

---

## 8. PDF Engine Choice (Approved: Option A)

**Decision (2026-12-16): Option A approved.**

| Option | Approach | Pros | Cons |
| --- | --- | --- | --- |
| **Option A (Approved)** | Add `pdf` pure-Dart package (`pubspec.yaml`) + bundled `NotoSans-Regular/Bold.ttf` & `NotoSansTamil-Regular/Bold.ttf` subset in `assets/fonts/` | Generates identical `%PDF-1.x` bytes in **both** Android runtime and pure VM `flutter test` / `integration_test`; exact deterministic layout & Tamil glyph verification in CI; zero Android platform divergence. | Adds ~400–600 KB font assets + `pdf` dependency (no native/network deps). |
| **Option B (Rejected)** | Native Android `android.graphics.pdf.PdfDocument` + `StaticLayout` over a new `kanakupulla/pdf` `MethodChannel` | Zero new pub package; zero bundled font bytes; OS HarfBuzz handles every Indic script automatically. | Cannot generate or inspect PDF bytes inside `flutter test` (Dart VM has no Android canvas); requires physical device/emulator tests to verify layout & Tamil shaping. |

Confirmed constraints:
- Brand guidelines are [`K`](lib/ui/theme.dart) and [`BrandAssets`](lib/ui/common/brand.dart) directly.
- Together split migration (Phase 3) is strictly gated: old split views are only retired after verifying `0` paisa balance parity against `TogetherOverview.balancePaise`.

---

## 9. Edge Cases & Acceptance Test Plan

| Edge case | Expected invariant / Test coverage |
| --- | --- |
| 3-way split `₹100.00` (10000 paise) | `[3334, 3333, 3333]` when first member is payer; if 2nd member is payer -> `[3333, 3334, 3333]`; sum == `10000`. |
| Unequal item split with tax `18%`, tip, discount | Item subtotals + proportional tax/tip/discount + remainder -> exact `entry.amountPaise`. |
| Multi-currency (`THB` -> `INR` at `2.45`) + historical rate lock | Changing rate later on another entry does not rewrite existing `ListEntry.amountPaise`. |
| Refund after partial settle-up | Refund `kind == refund` uses original share ratios with cumulative rounding; net balances recompute without double-counting. |
| Kitty overspend vs kitty surplus | Kitty nets to `0` across final Settle Up transfers; sum of all member balances == `0`. |
| Couple unit settlement | Spouse A `+₹800`, Spouse B `-₹300` -> Couple unit `+₹500`; zero internal transfer suggested between A and B. |
| Member joins mid-trip / leaves early | Future/new entries exclude departed/pre-join members by default; old entries stay unchanged. |
| Unassigned payer (`payerMemberId == null`) | List shows `"Payer needed"`, does not crash settle-up, and blocks final `"Mark settled"` / `"Locked"` finalization or warns clearly on PDF. |
| Double-link guard | Picking an expense already in a Split list is blocked; deleting the linked ledger transaction clears/reverts the link cleanly. |
| Locked list edit guard | Locked Split lists disable inline add/edit/delete until explicitly unlocked with confirmation; `"Not final"` shows only while unlocked. |
| Planned bill linked to Split list | Paying/auto-posting twice or on two synced devices creates only **one** `ListEntry` (`'plan-<planId>-<day>'`). |
| Totals / Charts / Budgets exclusion | `Repayment` (`ListPayment` or `DebtKind.lent`) adds `0` to `MonthSummary.incomePaise`, `MonthSummary.expensePaise`, `SpendingCard`, `ReportsScreen`, and `budgetSpent()`, while updating `accountBalance` and `netWorth`. |
| Migration 2 balance parity | Sum of migrated Together Split list balances == legacy `TogetherOverview.balancePaise` to `0` paise. |

---

## 10. Phased Implementation Plan (after review approval)

All code work runs on a feature branch named `KANA-21-...` branched from `main`, running `flutter analyze` and `flutter test` after every phase/milestone and updating `AGENTS.md` + `docs/change-log.md`.

- **Phase 1 — Unified Lists & Shopping**:
  - `list` & `list_item` domain models + pure Dart helpers.
  - SQLite v11 + `local_book.dart` + Supabase `lists` / `list_items` migration (with Workspace RLS).
  - Replace Home `"Shopping lists"` & Plan `"Shopping list"` with one `"Lists"` screen (`ListsScreen` + `ShoppingListScreen`: qty, unit, MRP, picked, not found, bill total + gap, 1-expense / 2-method split payment, carry/roll over).
  - Migration 1 (`PlanType.shopping` -> Shopping list).
  - Tests: Shopping math, carry/rollover, save 1-expense & 2-method split, Migration 1 idempotency, widget tests.

- **Phase 2 — Split Engine, `Repayment` Type, Debts Integration & Branded PDF**:
  - Pure Dart split engine (`list_split_engine.dart`) + `ListPdfReport` builder.
  - `TransactionKind.repayment` end-to-end (domain, `AddSheet`, `EntryFormScreen`, `RecordEditor`, `TransactionsScreen`, `RecordPresentation`, `ImportReview`, `AppController`, `DebtWorkflow`, SQLite v12, `local_book.dart`, `statements.dart`, Supabase enum & schema migration).
  - `SplitListScreen` (equal/exact/percent/shares, refunds, unassigned payer, lock/unlock, Record payment, Branded A4 PDF export).
  - Statement import & KANA-19 capture Repayment suggestions; Migration 3 (`DebtKind.lent` repayments -> `Repayment` + Needs Review prompts + one-time notice).
  - Tests: Exhaustive split-engine unit tests, totals/charts/budgets exclusion tests, `Repayment` + Debt Migration 3 tests, PDF bytes + Tamil script tests, Split UI widget tests.

- **Phase 3 — Advanced Split Features, Planned Bills & Together Migration**:
  - `Pick from expenses` (with 1-to-1 duplicate link guard), Kitty members, Couple units, Item-level split (tax/tip/discount), Multi-currency (`THB` + stored rate + forex isolation), Join/Left dates.
  - Link `PlanType.bill` -> Split list with deterministic occurrence IDs.
  - Together Split lists live sync & Migration 2 from legacy Together shared splits (with exact paisa balance verification gate before retiring old split cards).
  - Tests: Advanced split math (item/tax/tip/discount, kitty, couple units, join/left, multi-currency), `PlanType.bill` double-execution test, Together Migration 2 balance-parity test, final `flutter analyze` & full `flutter test` + integration test check.
