# Development

## Tech stack

| Concern | Package |
|---|---|
| Framework | Flutter (Dart SDK `^3.13.1`) |
| Local database | `sqflite` (`lifesync.db`) |
| Settings | `shared_preferences` |
| Charts | `fl_chart` |
| Notifications | `flutter_local_notifications`, `timezone`, `flutter_timezone` |
| Export / import | `share_plus`, `file_picker`, `path_provider` |
| Google Drive sync | `google_sign_in_android` (authorization only), Drive REST API |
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
    udhaar_message.dart  Texts that ask for a payment or an account number
    merge.dart         Combines two phones' data (pure, order-independent)
  services/
    reminders.dart     Scheduled local notifications
    data_transfer.dart CSV / JSON export and JSON import
    drive_sync.dart    Google sign-in and the synced file in Drive
    pace.dart          Eases off on phones too slow for the screen's frame rate
    updater.dart       Finds, downloads and verifies new releases
  state/
    app_state.dart     App-wide state (AppScope)
  ui/                  scene.dart moves the artwork of the scene themes; customise.dart holds the look settings. Screens: shell (tab bar), home, expenses, expense form/detail,
                       analytics, charts, history, settings, onboarding, shared widgets
test/
  *_test.dart          Unit tests: analytics, amounts, backups, database upgrade, themes, updater
assets/                App icon, the Inter font and the scenes behind the moving themes
tool/scenes.py         Draws those scenes from noise
```

## Design notes

- **Money is stored as integers** in minor units (paisa/cents), so totals never accumulate floating-point error. Amounts are always positive.
- **Analytics are derived, never stored.** Every figure is computed from the raw expense list in `lib/domain/analytics.dart`, so edits and deletions are reflected everywhere automatically. The module is pure Dart and covered by unit tests.
- **Dates are calendar-day based** (`Period` is a half-open `[start, end)` range), which keeps day counts correct across DST changes.
- **Reminders use exact alarms**, so they arrive at the chosen minute. Android 13+ grants `USE_EXACT_ALARM` automatically, but Google Play accepts it only for alarm and calendar apps; replace it before publishing there.

## Automatic backup (Android)

Settings → Data → *Automatic backup* asks for a folder (e.g. `Documents/SpendJar`). A second after any change the app writes `spendjar-backup-YYYY-MM-DD.json` there (one per day, newest 14 kept). A file it did not write itself, such as one from before a reinstall, is never overwritten. The folder survives uninstalling: after a reinstall, *Restore from backup* (also offered on the first screen) → *Choose backup folder* → pick the same folder and the backups are listed. Google Drive can't be picked as a folder; share a JSON export to Drive instead and use *Browse files* to restore it.

## Backup format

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
  "total_budget": { "amount": 5000000, "updated_at": 1769890000000 },
  "debts":      [ { "id": "…", "person": "Ali", "amount": 50000, "gave": 1, "date": "2026-01-31T00:00:00.000", "…": "…" } ]
}
```

`budgets`, `total_budget`, `debts` and `repeats` are optional, so older backups restore as before. Backups made by LifeSync (`"app": "LifeSync"`), the app this one grew out of, restore too.

CSV columns: `Date, Time, Title, Category, Amount, Currency, Payment method, Recurring, Notes`.

## Home-screen widgets (Android)

Long-press the home screen → Widgets → SpendJar.

- **Spent this month** (2x2), **Spending by category** (4x2) and **Budget left** (2x2), in `MonthWidgets.kt`.
- **Quick add and 7 days**, in `ExpenseWidget.kt`. One row tall: a **+** button (*Add expense*) and a chart of the last seven days. Two or more rows: also today's and this month's totals and the three latest expenses.

All read the JSON that `AppState.widgetData` saves for the next 32 days, so they roll over at midnight by themselves. With app lock on it holds no amounts. `look` in the same JSON is the theme and how solid the widgets are; `WidgetLook.kt` paints it.

## Google Drive sync (Android)

The app asks only for `drive.appdata`, its own hidden folder in the user's Drive, and keeps one gzipped JSON file there. It syncs on launch, on return, ten seconds after a change and on *Sync now*.

- Every sync **merges** (`lib/domain/merge.dart`): the later edit wins, deletions are remembered (`deletions` table), same-named categories become one. A phone never replaces another's data with its own.
- Expenses added by a repeat carry the repeat's edit time or the day before they fell due, whichever is later, so a user's change or deletion on another phone always wins over an automatic copy.
- Data in two different currencies is never mixed; the app asks for the same currency first.
- A file that can't be read is renamed, not overwritten. Raise `snapshotVersion` when older apps would lose data by rewriting the file.

Google recognises the app by package name and signing certificate, so no key or id is in the code. In the Google Cloud project: Drive API enabled, consent screen External and published, and one OAuth client of type **Android** per package name and SHA-1 (also for debug builds). Without that, signing in says it isn't set up.

## Releasing

The app checks `releases/latest` of the repo named in `releasesRepo` (`lib/services/updater.dart`):

- on launch, on return after six hours, and from the button at the top of Settings. Each new version is offered once, then stays at the top of Settings;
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

Each release: bump `version:` in `pubspec.yaml` (the number after `+` must go up), add it to [CHANGELOG.md](../CHANGELOG.md), commit, then tag and push — `.github/workflows/release.yml` builds the signed APK and publishes the release:

```bash
git tag v1.0.0 && git push origin main v1.0.0
```
