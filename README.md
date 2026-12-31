# Kanakupulla

Kanakupulla is an Android-first Flutter app for managing personal and shared
money in INR. It is designed for two people who want to understand where
their money goes, save more, and plan what they can put toward their goals.

## The problem

Bank SMS alerts arrive quickly, but they can be incomplete, show a different
amount from the final charge, or miss fees. Statements have the posted
figures, but going through them manually every month is slow. A couple
also needs a way to share the expenses they choose without sharing their
entire bank history.

The intended routine is simple: **log eligible expenses from SMS during the
month, then reconcile them against each bank or card statement at month-end**.
Normal alerts should not need a tap every time. Keep uncertain entries for
review. Keep personal records private and enable **Together** only by choice.

## User journey

These diagrams follow the whole app, from first open to month-end review and
privacy settings. Solid arrows show paths implemented in the app. Dashed arrows
call out planned paths.

### 1. Open the app and find your way around

After signing up, you see a short tutorial once. A new Android install then
offers optional permissions for bank SMS, payment app alerts and Kanakupulla
notifications. You can skip either page. On a new phone, the app checks for a cloud copy before opening
the book. Owners who sign in to an empty book can get account setup, including
after an update. Opening the app from a widget, reminder, payment prompt or
shared statement gives that page priority. **More → Permissions** opens
that page again any time, including after an update.

```mermaid
flowchart TD
    open([Open Kanakupulla]) --> unlock["Unlock if device lock is on"]
    unlock --> entry{"Signed in?"}
    entry -->|No| signin["Sign in with Google"]
    entry -->|Yes, also without internet| book["Your private book"]
    signin --> book
    book -->|New sign-up or install| tutorial["Tutorial for a new sign-up, optional permissions on a new install"]
    tutorial --> ready{"Is account setup needed?"}
    book -->|Existing install| ready
    ready -->|Yes| setup["Start with Cash or add bank and card accounts"]
    ready -->|No| home
    setup --> home["Home: balances, spending, and savings"]
    home --> records["Records<br/>Search, edit, label, and refund"]
    home --> add["Add a transaction<br/>Income, expense, or transfer"]
    home --> plan["Plan<br/>Goals, budgets, payments, subscriptions, debts and loans, and lists"]
    home --> together["Together<br/>Shared expenses, budgets, and goals"]
    home --> more["More<br/>Accounts, reviews, statistics, backup, and settings"]
```

### 2. Log activity and reconcile at month-end

```mermaid
flowchart TD
    track{"How did the transaction arrive?"}
    track -->|Manual| manual["Add income, expense, or transfer"]
    track -->|Bank SMS| sms["Allow on-device scan and select the account"]
    sms --> review["Today: approve or match the detected entry"]
    sms -.-> auto["Planned: auto-log eligible alerts as provisional"]
    auto -.-> uncertain["Planned: send uncertain alerts to review"]
    manual --> ledger["You: personal ledger"]
    review --> ledger
    auto -.-> ledger
    ledger -->|Month-end| upload["More → Import bank statement<br/>Choose the account and upload its statement"]
    upload --> preview["Preview parsed rows and compare each with the ledger"]
    preview -.-> faster["Planned: confirm reliable matches automatically"]
    preview --> duplicate{"Row already imported?"}
    duplicate -->|Yes| skip["Skip it"]
    duplicate -->|No| exact{"Same account, amount, and date?"}
    exact -->|Yes| link["Review and link the existing entry"]
    exact -->|No| changed{"Same SMS expense with a different amount?"}
    changed -->|Yes| correct["Choose the original charge<br/>Compare both amounts and confirm"]
    changed -->|No| missing["Add if missing; leave unapproved if unsure"]
    link --> audit["Update the ledger and keep private history"]
    correct --> audit
    missing -->|If approved| audit
```

### 3. Plan, share by choice, and manage privacy

```mermaid
flowchart TD
    planTab["Plan"] --> planning["Planning tools<br/>Goals, budgets, bills, subscriptions, debts and loans, lists, and receipts"]
    tab["Together"] --> pair{"Use Together?"}
    pair -->|No| private["Stay in your personal book"]
    pair -->|Yes| invite["Create or enter an invite code"]
    invite --> shared["Together<br/>Shared expenses, splits, budgets, and goals"]
    shared --> settle["Record a repayment or share a monthly summary"]
    shared --> leave["Leave Together"]
    leave --> private
    more["More"] --> prefs["Settings & privacy"]
    prefs --> device["Hide balances, use device unlock, or sign out"]
    prefs --> data["Export records as CSV or view transaction history"]
```

## What works today

| Area | Implemented | Still to verify or build |
| --- | --- | --- |
| Personal book | Google sign-in, use without internet once signed in, automatic cloud copy, optional backup file, device storage, manual entries, accounts, transaction filters, labels, and refunds | End-to-end sign-in and device persistence on the intended phones; durable replacement before removing the device book |
| SMS | On-device scan, review queue, and optional scan on app open. Recognized HDFC UPI debits and credits use the printed bank date and are grouped by masked account. Detected entries still need approval or matching | Automatically save eligible alerts without routine confirmation, assign them to the right account, and test permission and duplicate handling on both phones |
| Statements | Preview supported files; link exact candidates, including each side of an existing transfer; correct a same-day private expense with SMS evidence when the amount differs. An approved correction updates the original entry and retains the old amount and statement evidence. Re-import skips the same linked row | Automatic confirmation of reliable matches, wider posting-date tolerances, a check of each bank's layout with a real statement, and more Android coverage |
| Planning | Categories, reports, goals, budgets, bills, templates, and additional planning tools | Validate the routine on real devices with synthetic test data first |
| Together | Opt-in pairing, shared expenses and splits, partial settlements, shared budgets and goals, and optional summaries | Two-device pairing, access and unlinking checks before relying on live sharing |
| Privacy | Personal records stay separate from shared records. Display controls, existing device unlock, and explicit CSV and backup file export stay available. While signed in, More shows when your records were last backed up | Verify on Android and decide the storage and security model before retiring device persistence |
| MCP | A no-hosting-cost [local companion is available on a separate development branch](https://github.com/gurukannan22/my-kanakupulla/blob/dot/local-mcp/docs/mcp.md) | Not on `main`. It does not provide live phone access, Together access, or automatic SMS capture |

### Add records and accounts

Tap **+** at the bottom right of any tab to choose an expense, income, transfer or
refund, or to start something new such as an account, budget, goal or list. It
stays in place while you scroll. **Add again** lists what you add often; tap one
to open it filled in. To keep an entry for later, choose **Save as template**
while editing a record. Shared expenses appear after pairing. Inside a feature,
the button in the same place adds that thing, such as **Budget** or **Goal**. When adding a bank account, choose **Add optional bank
details** to enter the account number, IFSC or other identifiers.

Choose **Investment** for deposits, gold, mutual funds, ELSS, shares, ETFs,
bonds, government securities, REITs, InvITs, PPF, EPF, NPS and post office
savings schemes. The product determines which optional fields appear, such as
scheme and folio, company and trading symbol, or post office and certificate
reference. These details can be edited after creating the account.

### Correct or delete a record

Open a record from **Records** to edit it, including its type. A record linked to
a debt, list, refund or Together keeps its type. After you delete a record that nothing else depends on, tap
**Undo** in the message to bring it back. Records linked to a debt, list, goal,
bill, refund or captured payment have no Undo.

### See where your money goes

Open **More → Statistics** and pick a tab. **Spending**, **Cash flow** and
**Report** show where money went and what was left. **Balance** and **Assets**
show what you have, what you owe and how that moved. **Investments** compares
what each investment is worth with the money you put in, so you can see which one
holds or earns the most. Its growth comes from the valuations you save and use.
**Outlook** estimates your
bank and cash balance from planned payments and usual spending. **Credit** shows
how much of your card limit and income goes to debt. Tap a category to see its
records, or group spending by who you paid.

### Check your backup

You sign in with Google once, and every change is then saved to your account by
itself. The app keeps working without internet and sends your changes when it is
back. Home tells you if they have waited for more than a day. The account card in **More** shows the last backup, and you can tap it
to try again if one failed. A change on one phone shows on the others right
away while they have the app open, or when they next open it.
Changes made on both phones are put together, including changes made offline.

**More > Signed-in devices** lists the phones that use your book. The first one
you sign in on is the main phone, and you can choose another. From the main
phone you can sign out one device or all of them, even while someone is using
the app there. Signing out on the main phone signs out the others too. A phone
you sign out sends its last changes first and keeps its records on it.

**More > Earlier copies** keeps your book as it was on recent days. Open one to
go back to it. The book you had is kept too, so you can undo it.

**More > Backup file** saves an extra copy of all your records wherever you
choose, with a password if you like. **Add records from a file** brings them
back without removing anything you have now.

If you used the app before without an account, your records stay on the phone.
After you sign in, Home offers to add them to your account.

**Sign out** is at the bottom of **More** and leaves your records on the phone.

### Your own categories and labels

Open **Budgets > Plan this month** to see what comes in, what you must pay, what you set aside and what is left. The arrows open any other month, so you can plan ahead. **Try a change** shows what another amount does before you keep it, and never adds a record. **Plan reminder** at the bottom picks a day to plan the next month. It stays on Home and notifies you once a day until you tap **Finish plan**.

Open **More > Categories & labels** to add your own categories and labels and choose their icon and colour. A new name also changes the records, budgets and plans that used the old one. Ready-made categories keep their name, but you can recolour or hide them. **Edit** in the category picker opens the same page.

### The payment pop-up

Turn on **More > Payment pop-up**. After a UPI payment a notification asks what it was for. For a payee you have saved before, tap the category on it; the record is saved when you next open the app. **Add details** opens the form for a note, and **Later** keeps the payment in **More > Payments to save**. **Show over other apps** also puts a small card with your categories on top of the payment app. **Send a test pop-up** shows a sample.

If Android shows **Restricted setting** or **App was denied access**, look for **Android denied access?** under **Reliability check** or tap **Help** after an SMS refusal. Tap **Open App info**, then look for **Allow restricted settings** in the three-dot menu. If it appears, choose it, follow the on-screen steps, then return and try turning on access again. The option may appear only after Android blocks access once, and its location varies by phone.

### Payments your bank does not text about

Turn on **More > Payment pop-up**, then **Bank mail alerts**. When your mail app shows a payment mail from a listed bank, the payment appears in **More > Payments to save** and on Home. Pick a category and tap **Save**, or save all ready ones together. **Save small payments for me** saves familiar payees up to your limit and lists each one with Undo. Your mail app's notifications must be on and show the message preview. If a filter moves bank mail out of your inbox, turn on notifications for that label. Payment pop-up shows the last mail read from each bank.

### Subscriptions and refills

Open **Plan → Subscriptions and refills** to track OTT and app subscriptions,
memberships, mobile and DTH recharges, documents that expire, medicines and
daily supplies. Choose a known service by its logo or type a name; a website or
logo link of your own is optional. The four tiles filter the page by kind, and
**Next 30 days** shows what is coming up. If you do not know the
renewal date, leave it empty; the app suggests one from your records when it
finds the last payment, and lists the item under **Needs attention** until you
add it. Medicines and supplies count down from what is left and the daily use,
and remind you before they finish. **Mark as paid** records the expense and
moves the date. Regular payments found in your records can be added in one tap.

### Plan bills, purchases and savings

Open **Plan → Planned payments → Add payment** and choose a preset. The same
list shows rent, subscriptions, purchases and savings transfers as they come due.
From and To must be different accounts. Credit cards can fund eligible payments.
FD and RD funding uses a bank account. When the deposit has an issuing bank,
select an account at that bank. A payment schedule records activity in the book.

- **SIP, RD, FD and digital gold** send a planned transfer to an account you
  track. Use a one-time FD transfer for each new deposit, and link a savings
  transfer to a personal goal when it is part of that goal.
- **Mobile recharge, OTT, gym, rent, utilities and insurance** record expenses.
  Use **Every N days** for recharges that repeat on a fixed day count. Enable
  **Amount can change** for bills you confirm with the actual amount.
- **Furniture, electronics and instalments** support one-off purchases and
  finite schedules. Use **Credit card EMI** to pay down a card balance after
  recording the original purchase.
- **Refundable deposit** moves money to a tracked deposit account. Record its
  return as a transfer back to the account that receives it.
- **Offline Gold Plan** moves each instalment to an advance tracked under
  **Investments → Gold**. In Account Detail, apply all or part of the balance
  to the purchase and enter any extra amount paid.

When recording a personal payment, you can select an existing record
for the matching amount near the due date. A reminder applies to the selected
due date and can be set again after a repeating payment advances.

### Track a gold pledge and plan its payoff

Open **Plan → Debts and loans → Gold loans**. The same page lists your other loans and what you owe on them. Card statements are on the card's own page and valuations on the investment's.

Choose **Add pledge**, enter the borrower, select a bank or lender, add its branch if you like, and add each pledged item with its weight in grams. Renewal defaults to 365 days after the loan start date. Use the later receipt option when starting from a more recent balance. Each pledge stays in the personal book. Record the annual rate, interest due date and renewal deadline. The app reminds you a week before the renewal deadline and on the day, if notifications are allowed. Open a pledge to add a reminder on another day or review the estimated renewal and closure amounts.

Choose **Preview or record payment** to enter a payment on its actual date. Select the paying account and confirm the receipt’s interest split. If the same debit already exists, select it to avoid paying twice in the book. Record renewals separately to preserve old terms. After final settlement, mark the gold collected when you receive it.

**Clear this loan** on a pledge asks what you can pay each month and shows when the loan ends and about how much interest you pay. You can also choose to finish in 6 months, 1 year or 2 years, which fills in the amount. Save the plan so the Debt-free plan uses it. Estimates use simple daily interest at today's rate and leave out renewal fees.

### Get out of debt sooner

Open **Plan → Debt-free plan**, or the same row in **Debts and loans**. It puts gold loans, credit cards, other loans and money borrowed from people into one plan and shows the month you become debt-free, the interest until then and what to pay this month.

1. Choose **Set monthly amount** and enter what you can put towards debts each month. Regular payments come first and the rest goes to one debt at a time. When a debt is cleared, its payment moves to the next one.
2. **Finish sooner** suggests a larger monthly amount and a payment you can make today.
3. **More choices** has which debt goes first (highest interest or smallest balance), a one-time payment, a date to be debt-free by, a chart and the cards left out.
4. Tap a debt to add its interest rate and monthly payment. Until then the plan uses a typical rate and marks it as assumed.

A card whose balance is only recent purchases is left out, because a bill paid in full costs no interest. The plan is an estimate and never records a payment.

Home flags the earliest projected shortfall among overdue payments and those due within 30 days. An account's own Home page and Dues show it too. Tap **more payments are short**, or open **Planned payments → Review upcoming shortfalls**, for the list. The loan payment preview also checks the selected account after the proposed debit, and offers the most you can pay while your other payments stay covered. Expected income remains separate until its recorded date.

### Fund a goal through a deposit

1. In **Add account → Investment → Investment type**, choose **Recurring deposit (RD)** or
   **Fixed deposit (FD)**. Both appear under **Investment accounts** on the
   Accounts page. Choose a maturity date 3 months, 6 months, or 1 year
   from today, or pick a custom date. Enter an optional annual interest rate.
   Edit these details from Account Detail. If you already have a saved deposit,
   use **Choose RD or FD** to classify it and keep its history.
2. Select the bank to suggest a name such as **HDFC Bank · RD**. For an
   Offline Gold Plan, the app suggests a name using the jeweller. You can
   enter a custom name if you want.
3. In Add account, turn on payment scheduling and choose the paying account,
   amount, and first due date. An FD only offers one funding date. Saved
   schedules appear in **Planned payments** and on Account Detail. You can
   also start or edit a schedule from Account Detail, then link a goal from
   the plan editor. Confirm each transfer or match it in Records.
4. Open **Plan → Goals → Reached** after the target is met to see the date reached,
   contribution history, and funding accounts. An already-recorded purchase
   can also be linked from the goal.
5. Open **Accounts → Matured** to see the deposit and its payout status. On
   receipt, record the actual amount or match an existing credit in Records.
   Only the amount above the deposit's ledger balance counts as interest
   income. The saved annual rate is for reference. The payout leaves goal
   progress unchanged.

Goal links track allocations in the app. They do not initiate bank payments
or restrict how money can be spent. Payouts below the recorded deposit balance
and rollovers need manual reconciliation.

### Track instalments and gold goals

- RD setup opens with the monthly amount and first due date. Turn scheduling
  off if you only want to import or track an existing account. Account Detail
  shows confirmed instalments and a timeline. When a rate is set, it estimates
  the current value using simple interest on each dated payment. The estimate
  does not change the ledger.
- Open an investment and choose **Link to goal**, or open a personal goal and
  choose **Link investment**. For a funded FD, confirm its recorded principal
  to link it directly. This creates no transfer and marks any pending funding
  plans for that FD complete. For an unfunded FD, enter the principal and
  funding date in the one-time payment form. For other investments, review or
  set up the planned payment with the goal selected.
  To save towards a weight target such as 100 g, choose **Track gold in grams**
  when creating a goal. Link a gold investment to the goal and record the
  actual grams acquired when confirming a payment, or add weight in Goal Detail.
  A rupee transfer does not automatically turn into grams.
- On Goal Detail, tap the pencil to edit the name, target, date or note.
  Saved progress and investment links stay on the goal. A reached goal reopens
  if you raise its target above its saved progress.

### Look at one account

Tap an account at the top of **Home** or **Records**. The page takes that
account's colour and shows only its balance and records. Tap **All** to see
everything again. In **Records**, use the arrows to change the month, or tap its
name for another period. Filters, including the record type, open from the search bar.

### Find a feature

Tap **Find any feature** at the bottom of **Home**, **Plan** or **More**, or **All features** on Home, to list everything
the app can do. Search with everyday words such as "EMI" or "Netflix". Plan and
More show the same features as tiles with what is due or saved in each.

### Use lists

Open **Lists** from Home or Plan. **New list** starts with the active type and
visibility filters. In Shopping, use the circle to mark an item picked and
**Item options** to edit, mark it as not found, or remove it. In a Split list,
**Review entries without a payer** filters to entries that need attention
before settlement.

### View accounts

Accounts lists financial accounts such as Cash, bank accounts, and credit cards.
Home shows investment holdings in **Investments**, separate from the everyday
account grid. Under **Investment → Gold**, choose **Digital Gold**, **Gold ETF** (including
Gold BeES), or **Offline Gold Plan**. In an offline plan, tap the search icon beside **Jeweller name** to find a jeweller by name, scheme, region or plan type. Select an optional scheme and plan type, or enter a local jeweller directly. You can also record a policy or reference number and maturity date. Create it under Gold or from
the **Offline Gold Plan** payment preset. Existing jewellery advances appear
as offline plans with their account history intact.
Income and Expense stay in the ledger for reports. Identified banks and card
issuers use the same logo across account lists, details, selectors, and record
captions. If a logo is unavailable, the app shows the bank initials. Cash and
unidentified banks use their account type icon. Home uses the brand colour
for recognised banks and card issuers. The account forms have no colour picker.
Investment details focus on funding and maturity where applicable. Deposits
can keep an optional provider bank for the name and logo.

### Edit or delete an account

Open Account Detail and tap the pencil to open the full edit screen. The
**Delete account** button removes an unused personal account and its opening
balance after confirmation. For an unused investment, the confirmation also
lists any pending incoming funding plans that will be removed. Archive an
account with recorded activity or other links to keep its history. The default Cash account and shared accounts cannot be deleted here.

### Correct an account balance

Open an everyday account from **Home** or **More → Accounts** and tap **Adjust**
under the balance. The amount field starts blank. Enter the correct current
balance and review the preview.

- **Record balance adjustment** adds a dated entry for the difference without
  counting it as income or spending.
- **Change opening balance** changes the starting balance and shifts past balance
  totals without rewriting any entries or creating a new one.

### Credit cards and account records

Use **Provider bank** when adding or editing a credit card to search the same
bank list used for bank accounts. Choose **Other bank** for an unlisted issuer,
or leave the field blank.

Edit a credit card to set an optional credit limit, a due date, and a low
available-credit threshold. The due date and threshold are shown in the app;
they do not enable notifications. The amount owed and estimated available
credit are two views of the same signed balance, not additional transactions.

Account Detail offers 7D, 30D, 12W, 6M, 1Y and All filters. These change only
which account records are shown, not its balance. Archived accounts stay
under **More → Accounts → Archived**. They keep their balance and history
but no longer appear for new entries. A statement can still be matched to an
archived account by deliberately selecting it during review.

### Supported statement files

In **Review a statement**, select the destination account and choose a file.
Use **Add an account** if the book has no eligible accounts. Expand
**Supported file formats** for the file requirements.

Use the statement your bank or card gives you: CSV, text, Excel (`.xls` or
`.xlsx`) or PDF. The app looks for the row with the column names, such as
`Narration`, `Withdrawal Amt.` and `Closing Balance`, and reads what is below
it. If it does not know the names in a CSV or Excel file, it asks which column
is which.

- A PDF with a password opens after you type it. The password is not saved.
- A scanned PDF is read with text recognition on the phone, up to 20 pages.
- When the statement has a running balance, the amounts must agree with it. A
  PDF that does not agree is refused; a CSV or Excel file shows a warning.
- On a credit card account, an amount without a sign counts as spending.
- An Excel file with a password is not supported. Save a copy without one.

These layouts were tested only with made-up statements that use each bank's
column names. Check the first real one row by row.

The app also reads its own simple CSV or XLSX: `Date` as `YYYY-MM-DD`,
`Description`, and `Amount`, negative for expenses. An optional `Transaction ID`
column helps match repeat imports across overlapping files. If a previously
imported ID comes back with a different amount, Statement Review flags it and
does not add a second record.
Receipt OCR is a separate feature. **Export activity as CSV** creates a
readable report, not a backup or bank statement. Statement Review does not
accept that report as a bank import.

```csv
Date,Description,Amount
2026-11-14,Dinner,-620
```

Example with invented data: an SMS claims ₹640 and the statement posts ₹620.
In **More → Import bank statement**, choose the matching account before opening
the file. Changing accounts clears the preview. Select **Correct existing expense**, compare the two values, and confirm. The ledger
keeps one ₹620 expense. Importing the same row again does not create a
duplicate. Use the statement's actual dates; credit card cycles do not always
align with calendar months.

## Repository layout

```text
.
├── android/                 Gradle, app manifest, native Android features and tests
│   └── app/src/             SMS parsing, PDF extraction, resources and test code
├── assets/brand/            App artwork
├── docs/                   Architecture and development backlog
├── integration_test/       Android flows, persistence, PDF extraction and receipt OCR
├── lib/
│   ├── main.dart            Flutter entry point
│   ├── bootstrap/           Runtime dependency wiring and identity changes
│   ├── application/         Ledger workflows, session coordination and service contracts
│   ├── domain/              Ledger, money, budgets, pairing and planning rules
│   ├── data/                SQLite, Supabase and device plugin adapters
│   └── ui/                  Flutter screens, navigation and presentation state
├── supabase/
│   ├── migrations/          Ordered PostgreSQL schema and access rules
│   └── tests/               Shared-finance database regression checks
├── test/                   Flutter unit and widget tests
├── tool/                   Development utilities
└── pubspec.yaml            Dart, Flutter and package settings
```

See [architecture and privacy](docs/architecture.md) and the
[development backlog](docs/backlog.md). [Releasing](docs/releasing.md) explains
how a merge to `main` becomes an APK that people can download.

## Run locally

Use Flutter 3.47.6 / Dart 3.13.5 (the SDK revision recorded in `.metadata`), Android SDK 37, and an Android device or emulator at
API 24 or later. Install dependencies, select a target, and launch:

```sh
flutter pub get --enforce-lockfile
flutter devices
flutter run -d <device-id>
```

The app needs Google sign-in. Apply the SQL migrations
in order to a development Supabase project and configure its Google provider.
The Android OAuth client must match the app package and the signing
fingerprint. Pass the development Supabase URL, publishable key and web
client ID at build time using `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and
`GOOGLE_WEB_CLIENT_ID`. Do not put service-role keys in the app or this repo.

## Test

```sh
flutter analyze
flutter test
flutter test test/statement_correction_test.dart
```

Local Flutter tests use invented data. They are not proof of a real-device
or Supabase integration run. Run these separately when you
have the appropriate development environment:

```sh
flutter test -d <android-device-id> integration_test/android_features_test.dart
(cd android && ./gradlew :app:testDebugUnitTest)
flutter build apk --debug
# On a disposable database, install all migrations first.
# Then verify with:
psql -X -v ON_ERROR_STOP=1 -f supabase/tests/shared_finance.sql
psql -X -v ON_ERROR_STOP=1 -f supabase/tests/lists_sync.sql
psql -X -v ON_ERROR_STOP=1 -f supabase/tests/app_release.sql
```

This is a private, low-maintenance project for two people. Use synthetic data
in tests, keep real statements and credentials out of Git, and avoid adding
required paid services.
