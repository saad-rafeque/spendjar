<p align="center"><img src="assets/icon.png" width="96" alt="SpendJar icon"></p>

<h1 align="center">SpendJar</h1>

<p align="center">A private expense journal for Android. Record what you spend, see where it goes, and keep every record on your own phone.</p>

<p align="center">
<a href="https://github.com/saad-rafeque/spendjar/actions/workflows/ci.yml"><img src="https://github.com/saad-rafeque/spendjar/actions/workflows/ci.yml/badge.svg" alt="Tests"></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-1C7D61" alt="MIT License"></a>
</p>

## Screenshots

| Home | Analytics | New expense | Budgets |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/home.png" width="200" alt="Home screen"> | <img src="docs/screenshots/analytics.png" width="200" alt="Analytics"> | <img src="docs/screenshots/new-expense.png" width="200" alt="New expense form"> | <img src="docs/screenshots/budgets.png" width="200" alt="Monthly budgets"> |

| Light mode | Udhaar | Calendar | Colour themes |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/home-light.png" width="200" alt="Home screen in light mode"> | <img src="docs/screenshots/udhaar.png" width="200" alt="Udhaar: who owes whom"> | <img src="docs/screenshots/calendar-violet.png" width="200" alt="Calendar in the Violet theme"> | <img src="docs/screenshots/themes.png" width="200" alt="Colour themes in Settings"> |

The data shown is made up.

## Install

1. Download the APK from the [latest release](https://github.com/saad-rafeque/spendjar/releases/latest) on your Android phone.
2. Open it, and allow your browser to install apps if Android asks.
3. Later versions arrive inside the app: it tells you when one is ready, and you choose when to install it.

**Moving from LifeSync?** Export a JSON backup there, then choose *Have a backup? Restore it* on SpendJar's first screen.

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
- **Themes** – system, light or dark (dark by default), in a black, white and green default, seven Material 3 colour themes, or *Wallpaper*, which follows the phone's own colours (Android 12+).

## Privacy

There is no account, no server and no tracking. Expenses are stored only on your phone. Data leaves it only when you export it, or when you pick a folder for automatic backup. The app goes online only to check this page for updates and to download one you chose.

## Build from source

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4 and the Android SDK.

```bash
git clone https://github.com/saad-rafeque/spendjar.git
cd spendjar
flutter pub get
flutter test
flutter run
```

Project structure, design notes, the backup format and the release steps are in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md). Changes are listed in [CHANGELOG.md](CHANGELOG.md).

Found a bug or have an idea? [Open an issue](https://github.com/saad-rafeque/spendjar/issues).

## Credits and license

- [Saad](https://github.com/saad-rafeque)
- [Abdul Wahab](https://github.com/Abdulwahab30), collaborator and author of [LifeSync 2.0](https://github.com/Abdulwahab30/LifeSync-2.0), which this app is based on

[MIT License](LICENSE). See also [NOTICE.md](NOTICE.md) and [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
