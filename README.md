# Kanakupulla

An Android-first Flutter prototype for personal and shared finances. All figures and records are illustrative and held in memory; restarting clears entries. No real accounts, persistence, sign-in, cloud sync, SMS access, statement import, reconciliation or security controls are connected. Do not enter sensitive financial information.

## Run

Install Flutter and Android tooling, then run:

```sh
flutter pub get
flutter run
```

Select an Android device or emulator. Run `flutter analyze` and `flutter test` for checks. The app has Home, Transactions, Goals and More navigation, a workspace switcher, transaction entry, filters and a statement-review example. Accounts and the illustrative plan are available under More. Goals and progress are illustrative; goal creation and contributions are not connected. Plan and overview amounts are static examples, not calculations from the ledger. Entries use placeholder accounts and categories; transfers do not yet select a destination.

See [architecture](docs/architecture.md) and [backlog](docs/backlog.md). The repository is local; no remote is configured by this project.
