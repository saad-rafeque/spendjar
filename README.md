<p align="center"><img src="docs/images/banner.webp" alt="SpendJar: know where your money goes, and who owes you. No account, no ads, no subscription."></p>

<p align="center"><a href="https://github.com/saad-rafeque/spendjar/actions/workflows/ci.yml"><img src="https://github.com/saad-rafeque/spendjar/actions/workflows/ci.yml/badge.svg" alt="Tests"></a></p>

<h3 align="center"><a href="https://github.com/saad-rafeque/spendjar/releases/latest">⬇️ Download for Android</a></h3>

## 💡 Why we built it

Many money apps want an account, a subscription or your bank login. We wanted something smaller: write down an expense in seconds, see the month at a glance, and remember who owes whom.

So SpendJar opens straight to your numbers, works offline, and has nothing to buy.

## ✨ What makes it different

| | Some popular apps | SpendJar |
|:---:|---|---|
| 👤 | Sign in before you start | No account needed |
| 💳 | More budgets need a paid plan | A total budget and one for every category, free |
| 📢 | Ads in the free version | No ads |
| ☁️ | Records synced through their servers | Records stay on your phone, or in your own Google Drive if you want |
| 🔍 | Closed code | Open code that anyone can check |

And **Udhaar** is built in: money you lent or borrowed is kept apart from your spending, with a balance for each person.

Need bank sync or wallets shared with family? SpendJar doesn't do that, so another app will suit you better.

## ⚡ Add an expense in seconds

<p align="center"><img src="docs/images/add-expense.webp" width="280" alt="Adding an expense: tap plus, type the amount, pick a category, save"></p>

Tap **+**, type the amount, pick a category, save. The home-screen widget has a **+** too. Rent and bills can add themselves every month.

More widgets: the month's total, spending by category, and budget left. An optional app lock asks for your fingerprint or PIN and hides the amounts on the widgets.

## 📊 See where it goes

<p align="center"><img src="docs/images/insights.webp" alt="Analytics, category breakdown, monthly trend and calendar"></p>

Daily trends, categories, weekdays, month against month, and a calendar of every day.

## 🤝 Udhaar and budgets

<p align="center"><img src="docs/images/udhaar.webp" alt="Udhaar list, one person's balance, and monthly budgets"></p>

*Udhaar* is Urdu for money lent or borrowed. Note what you gave or got, and settle up when it's paid back. One tap writes the message for you, short, polite or formal: ask for their account number when you owe, or for your money with your own account details attached. Copy it, or open it in WhatsApp or email. Set one budget for the whole month and see which categories it went to, or add a limit per category. Budgets warn you at 80% and when you go over.

## 🎨 Your colours

<p align="center"><img src="docs/images/themes.webp" alt="Glass in light and dark, and the Violet, Forest and Sunset themes"></p>

Black, white and green by default, plus a see-through glass theme and seven Material themes, all in light and dark. Four strong dark themes (Magma, Eclipse, Aurora, Frost) have slowly moving artwork behind them. Pick your own accent colour, and give the widgets their own theme. On Android 12 and later it can also follow your wallpaper.

## 🧰 Also inside

- 🔔 Daily reminder at the time and on the days you choose
- 🔎 Search and filters
- ☁️ Optional sync with your own Google Drive, so a lost phone doesn't mean lost records
- 💾 Automatic backup to a folder you pick, and restore
- 📤 Export to CSV or JSON
- 💱 PKR, USD, GBP, EUR, AED, SAR and INR
- 🔄 Updates inside the app

## 📲 Install

1. Download the APK from the [latest release](https://github.com/saad-rafeque/spendjar/releases/latest).
2. Open it, and let your browser install apps if Android asks.

Coming from LifeSync? Export a JSON backup there and restore it on SpendJar's first screen.

## 🔒 Privacy and security

- No ads, no trackers, no server of ours.
- The app goes online only to check GitHub for updates, download one you chose, and sync with Google Drive if you sign in.
- Drive sync is off until you sign in. The app can reach only its own hidden folder there, not your files. To delete that copy: Drive on the web, Settings, Manage apps, SpendJar, Delete hidden app data.
- Every update is checked before it installs: its size, its SHA-256, and that it is signed with our key.
- If Android's own Google backup is on, your phone may include the app's data in it.

Full [privacy policy](https://saad-rafeque.github.io/spendjar/privacy.html).

To check a download or report a problem privately, see [SECURITY.md](SECURITY.md).

## 🛠️ For developers

```bash
git clone https://github.com/saad-rafeque/spendjar.git && cd spendjar
flutter pub get
flutter test
flutter run
```

Built with Flutter 3.50.4. More in the [development guide](docs/DEVELOPMENT.md) and the [changelog](CHANGELOG.md).

## 💚 Credits

Made by [Abdul Wahab](https://github.com/Abdulwahab30), with [Saad](https://github.com/saad-rafeque) as collaborator. Based on Abdul Wahab's [LifeSync 2.0](https://github.com/Abdulwahab30/LifeSync-2.0).

[MIT License](LICENSE) · [Third-party licenses](THIRD_PARTY_LICENSES.md) · All names and amounts in the pictures are made up.
