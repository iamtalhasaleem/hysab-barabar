# Hysab Barabar

A free, private, **fully offline** expense tracker for Android (iOS planned). No account, no server, no ads: everything lives in a local database on the phone.

Built with Flutter. It can import the Excel "Export All" file from the old Hysab Kytab app, so existing users can move over in one step.

## Features

- **Money:** expenses, income, transfers between accounts, loans given and received; notes, places, tags, receipt photos, repeat and undo
- **Accounts and categories:** Cash and Bank to start, then your own, with colours, icons or photos; deactivate instead of delete so history stays correct
- **Budgets:** monthly limits per category, liquid-fill tiles, colour rules (green, yellow, orange, red), alerts at 80% and 100%, copy last month
- **People and loans:** balances by year and month, due dates with reminders, full history per person
- **Savings goals**, **Insights** charts, a monthly recap
- **History:** every transaction grouped by year, month and day, with filters and search
- **PDF reports** for any period (summary, balances, categories, budgets, people, goals, all transactions), opened in the app, saved or shared
- **Privacy:** hide-amounts lock, passcode and fingerprint, no network use for your data
- **Backups:** scheduled (daily, weekly or monthly at a time you choose; short months handled), share a copy, restore; CSV and Excel export
- **Notifications:** in-app feed (latest 100), daily reminder with Done / Remind me later, weekly summary, loan due dates
- **App tour:** a complete walkthrough and one tour per feature

## Getting started

Requirements: Flutter (stable, Dart 3.14 or newer) and the Android SDK with JDK 17.

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerates the drift database code if you change lib/data/database.dart
flutter run
```

### Tests

```bash
flutter analyze
flutter test
```

Two extra tests import a real Hysab Kytab export. They run only when you point `HYSAB_EXPORT` at such a file:

```bash
HYSAB_EXPORT="path/to/Hysab Kytab_ExportAll.xls" flutter test
```

## Building a release

See [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md). In short:

```bash
flutter build apk --release --split-per-abi   # per-architecture APKs
flutter build apk --release                   # one universal APK
flutter build appbundle --release             # for Google Play
```

Release builds are signed with your own upload key when `android/key.properties` exists. That file and the keystore are ignored by git; never commit them.

## Project layout

```
lib/
  data/        drift database, providers, settings, ordering helpers
  import/      reader for the old app's .xls export
  screens/     one file per screen
  services/    notifications, backups (manual and scheduled), reports, budget alerts, inbox
  ui/          shared widgets (cards, nav bar, pickers, tour, privacy lock)
  util/        money formatting, icons, account-type helpers
test/          widget, logic and import tests
docs/          privacy policy, store listing, release signing
```

State management is Riverpod, storage is SQLite through drift, charts use fl_chart, PDFs use the `pdf` and `printing` packages, and background backups use WorkManager.

## Privacy

Nothing leaves the device unless you choose to share a backup, report or export. See [docs/PRIVACY_POLICY.md](docs/PRIVACY_POLICY.md).

## Contributing

Issues and pull requests are welcome. Please run `flutter analyze` and `flutter test` before opening a pull request.

## Contact

Muhammad Talha Saleem, iamtalhasaleem911@gmail.com

## License

[MIT](LICENSE), copyright (c) 2026 Muhammad Talha Saleem.
