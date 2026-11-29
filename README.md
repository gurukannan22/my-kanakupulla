# Kanakupulla

Kanakupulla is an Android-first Flutter app for personal and couples finances in INR. Continue without an account to start a private book on the device. A signed-in account has its own book. Both start with an empty cash account.

## Run on Android

Use the Flutter SDK specified by the Dart constraint in `pubspec.yaml`, Android SDK 37, and a device or emulator running API 24 or later.

```sh
flutter pub get
flutter devices
flutter run -d emulator-5554
```

Google sign-in requires an Android OAuth client for the app’s package and signing fingerprint, the matching Google provider in Supabase, and the web client ID at build time.

```sh
flutter run --dart-define=GOOGLE_WEB_CLIENT_ID=your-web-client-id
```

## Where to find things

| Screen | What you can do |
| --- | --- |
| Home | Inspect ledger balances, six month-end balances, income, spending, goals and category breakdowns. |
| Activity | Add income, expenses and transfers. Search, filter, edit, label, categorize selected records, record refunds and review changes. |
| Goals | Set a target amount and optional date. Tap a goal to contribute. |
| More → Accounts and Budgets | Create accounts and edit their names and opening balances. Track monthly, quarterly and annual spending limits. |
| More → Bills and planning tools | Record scheduled expenses, choose automatic posting on app open, schedule reminders, use expense templates and category rules, track cards, debt, investments, warranties and shopping. Open Reports for category totals and a 30-day projection. |
| More → SMS review or Statement review | Choose an account and review each line. You can match an exact amount or confirm a different amount against an existing same-day SMS expense. |
| More → Receipts | Attach a photo, review recognized text and associate the receipt with a transaction. |
| Together | Invite a signed-in partner, choose payer and split, set shared limits and goals, share a monthly summary, or record a partial settlement. |
| More → Settings & privacy → Data and display | Customize Home, enable device unlock, export activity, manage encrypted backups, and opt into private cross-device sync. |

## Supported statement layouts

CSV and the first sheet of an XLSX workbook require `Date`, `Description` and `Amount` headers. Dates use YYYY-MM-DD. A negative amount means spending. Android can also read text PDFs that place a date, description and signed amount on the same line. Unsupported layouts require conversion. Scanned statement PDFs and password-protected documents currently require a different input file. Receipt OCR is a separate image workflow.

## Backend and verification

Apply the repository migrations in order to a development Supabase project before testing authenticated features. The second migration provides pairing limits, shared budgets and summaries, and encrypted sync and backup storage. The private book can run offline. See [architecture](docs/architecture.md) and [release checks](docs/backlog.md).

```sh
flutter analyze
flutter test
flutter test -d emulator-5554 integration_test/android_features_test.dart
(cd android && ./gradlew :app:testDebugUnitTest)
flutter build apk --debug
```

The database regression script at `supabase/tests/shared_finance.sql` uses synthetic users inside a rolled-back transaction. Run it with `psql -X -v ON_ERROR_STOP=1 -f supabase/tests/shared_finance.sql` against a disposable migrated database.

