# SpendJar

A personal expense journal and analytics app built with Flutter. Log what you spend, see where it goes, and get a daily nudge so you don't forget. All data stays on your device.

## Features

- **Expense journal** – amount, title, category, date (optional time), payment method, notes, and a recurring flag.
- **Search, filter and sort** – free-text search over title, category and notes; filter by period, category, payment method and amount range; sort by newest, oldest, highest or lowest amount.
- **Analytics** – totals for a chosen range, daily trend, category breakdown, weekday pattern, monthly totals, period-over-period comparison and per-category trends.
- **History** – month-by-month calendar view of past spending.
- **Categories** – nine defaults (Food, Transport, Shopping, Bills, Entertainment, Health, Education, Travel, Other); add, edit or delete your own with a custom icon and colour.
- **Budgets** – a monthly limit per category, with progress on Home and an alert at 80% and when you go over.
- **Udhaar** – who owes you and whom you owe, with a balance per person. Not counted as spending.
- **Daily reminders** – OS-scheduled local notifications (fire while the app is closed) on the weekdays and time you choose, with a selectable message. Tapping one opens *Add expense*. Permission is requested only when you turn reminders on.
- **Export / import** – save to the phone or share, as CSV (for spreadsheets) or JSON (full backup); restore from a JSON backup.
- **In-app updates (Android)** – checks this repo's releases on launch and once a day in the background, notifies about a new version, then downloads, verifies and installs it from inside the app.
- **Currencies** – PKR (default), USD, GBP, EUR, AED, SAR, INR.
- **Themes** – system, light or dark (dark by default), in a black, white and green default or one of eight Material 3 colour themes; *Wallpaper* follows the phone's own colours (Android 12+).

## Tech stack

| Concern | Package |
|---|---|
| Framework | Flutter (Dart SDK `^3.13.1`) |
| Local database | `sqflite` (`lifesync.db`) |
| Settings | `shared_preferences` |
| Charts | `fl_chart` |
| Notifications | `flutter_local_notifications`, `timezone`, `flutter_timezone` |
| Export / import | `share_plus`, `file_picker`, `path_provider` |
| Formatting / ids / icons | `intl`, `uuid`, `lucide_icons_flutter` |

Targets: Android and iOS.

## Getting started

Prerequisites: a Flutter SDK matching the Dart constraint above, plus Android Studio / Xcode for device tooling.

```bash
flutter pub get
flutter run                       # on a connected device or emulator
flutter test                      # unit tests
flutter analyze                   # lints (flutter_lints)
flutter build apk --release       # Android release build
```

To regenerate launcher icons after changing `assets/icon.png` or `assets/icon_foreground.png`:

```bash
dart run flutter_launcher_icons
```

## Project structure

```
lib/
  main.dart            App entry point
  core/                App name, theme (palette, panels) and formatting helpers
  data/
    models.dart        Expense, Category, Settings, currencies, enums
    repository.dart    SQLite access (expenses, categories)
    settings_store.dart  Settings persisted in shared_preferences
  domain/
    analytics.dart     Pure functions: periods, totals, comparisons, budgets, udhaar, filtering
  services/
    reminders.dart     Scheduled local notifications
    data_transfer.dart CSV / JSON export and JSON import
    updater.dart       Finds, downloads and verifies new releases
  state/
    app_state.dart     App-wide state (AppScope)
  ui/                  Screens: shell (tab bar), home, expenses, expense form/detail,
                       analytics, charts, history, settings, onboarding, shared widgets
test/
  *_test.dart          Unit tests: analytics, amounts, backups, database upgrade, themes, updater
assets/                Logo and Inter font family
```

## Design notes

- **Money is stored as integers** in minor units (paisa/cents), so totals never accumulate floating-point error. Amounts are always positive.
- **Analytics are derived, never stored.** Every figure is computed from the raw expense list in `lib/domain/analytics.dart`, so edits and deletions are reflected everywhere automatically. The module is pure Dart and covered by unit tests.
- **Dates are calendar-day based** (`Period` is a half-open `[start, end)` range), which keeps day counts correct across DST changes.
- **Reminders use exact alarms**, so they arrive at the chosen minute. Android 13+ grants `USE_EXACT_ALARM` automatically, but Google Play accepts it only for alarm and calendar apps; replace it before publishing there.

## Data and privacy

Everything lives locally: expenses and categories in a SQLite database, preferences in shared preferences. There is no account, server or analytics. Data leaves the device only when you export it, or into the folder you pick for automatic backup. The only network requests are the update check against this repo's GitHub releases and the download of an update you choose to install.

### Automatic backup (Android)

Settings → Data → *Automatic backup* asks for a folder (e.g. `Documents/SpendJar`). A second after any change the app writes `spendjar-backup-YYYY-MM-DD.json` there (one per day, newest 14 kept). A file it did not write itself, such as one from before a reinstall, is never overwritten. The folder survives uninstalling: after a reinstall, *Restore from backup* (also offered on the first screen) → *Choose backup folder* → pick the same folder and the backups are listed. Google Drive can't be picked as a folder; share a JSON export to Drive instead and use *Browse files* to restore it.

### Backup format

The JSON export is the full-fidelity backup:

```json
{
  "app": "SpendJar",
  "version": 1,
  "exportedAt": "2026-01-31T22:00:00.000",
  "currency": "PKR",
  "categories": [ { "id": "food", "name": "Food", "icon": "food", "color": 4291998844, "position": 0 } ],
  "expenses":   [ { "id": "…", "amount": 12500, "title": "Lunch", "category_id": "food", "occurred_at": 1769890000000, "occurred_local": "2026-01-31T21:06:40.000", "…": "…" } ],
  "budgets":    [ { "category_id": "food", "amount": 1000000, "updated_at": 1769890000000 } ],
  "debts":      [ { "id": "…", "person": "Ali", "amount": 50000, "gave": 1, "date": "2026-01-31T00:00:00.000", "…": "…" } ]
}
```

`budgets` and `debts` are optional, so older backups restore as before. Backups made by LifeSync (`"app": "LifeSync"`), the app this one grew out of, restore too.

CSV columns: `Date, Time, Title, Category, Amount, Currency, Payment method, Recurring, Notes`.

## Home-screen widget (Android)

Long-press the home screen → Widgets → SpendJar. One row tall: a **+** button (*Add expense*) and a chart of the last seven days. Two or more rows: also today's and this month's totals and the three latest expenses.

## Releasing

The app checks `releases/latest` of the repo named in `releasesRepo` (`lib/services/updater.dart`):

- on launch, on return after six hours, and from Settings → About. Each new version is offered once, then stays under Settings → About;
- once a day in the background (`UpdateJob`), which posts a notification if notifications are allowed for SpendJar.

*Update now* downloads the release's `.apk`, checks its size, SHA-256 (as published by GitHub), package name, version and signing key, and opens Android's installer. The user always confirms the install.

An update only installs if it is **signed with the same key** as the installed app and its `+build` number is higher. Google Play does not allow apps that update themselves this way, so drop `REQUEST_INSTALL_PACKAGES` and the updater from a Play Store build.

One-time setup:

1. Create a release key and keep it safe — losing it means users must uninstall to update:
   `keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. For local release builds, put the key at `android/app/upload.jks` and create `android/key.properties` (both are git-ignored):
   ```
   storeFile=upload.jks
   storePassword=…
   keyAlias=upload
   keyPassword=…
   ```
3. For GitHub builds, add repo secrets `KEYSTORE_BASE64` (`base64 -w0 upload.jks`), `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`, and the variable `RELEASE_FROM_CI` = `true`. Without them, build the APK locally and attach it to a GitHub release yourself.

Each release: bump `version:` in `pubspec.yaml` (the number after `+` must go up), commit, then tag and push — `.github/workflows/release.yml` builds the signed APK and publishes the release:

```bash
git tag v1.0.0 && git push origin main v1.0.0
```

## Version

`1.0.0+1` (see `pubspec.yaml`). The package is private (`publish_to: none`).

## Credits and license

- [Saad](https://github.com/saad-rafeque)
- [Abdul Wahab](https://github.com/Abdulwahab30), collaborator and author of [LifeSync 2.0](https://github.com/Abdulwahab30/LifeSync-2.0), which this app is based on

[MIT License](LICENSE). See also [NOTICE.md](NOTICE.md) and [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
