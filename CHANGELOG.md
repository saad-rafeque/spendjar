# Changelog

Version numbers go major.minor.patch.

## Unreleased

### Added

- Udhaar: a delete button on every entry, and one at the top of a person's page that deletes that person with all their entries. Both can be undone.

## 1.3.0 (31 December 2026)

### Added

- Four strong dark themes that move: Magma, Eclipse, Aurora and Frost. The scene drifts, glows and shifts as you change tabs, rests 6 seconds after your last touch to save battery, and can be set to stand still.
- Your own accent colour in any theme, and a slider for how see-through cards are.
- *Home cards*: put the cards of Home in your own order, or hide some.
- Widgets have their own theme and a see-through slider. The month's total now takes turns with today and the last 7 days over a small chart, and bigger widgets show more.
- Udhaar messages: one tap writes an English message with the amount, dates and notes you entered, in a short, polite or formal style. If you owe, it asks for their account number; if they owe you, it asks for the money and can include your own account details. Open it in WhatsApp or email, or copy it.
- *My account details* in Settings, kept on the phone only.

### Changed

- Charts draw themselves when they come into view: lines run from left to right with a lit end, bars rise and glow, the category ring turns open. A finger moving over a chart feels each point.
- Made for budget phones too: while you scroll, the app now redraws only what changed. A phone that still can't keep up gets a steady 60 frames a second, and then a simpler look without blur or moving background.
- Lighter on the phone: only the Glass theme still blurs what is behind the bottom bar, and fewer pictures stay in memory.

### Fixed

- The message after deleting something appears just above the bottom bar, not in the middle of the page.
- The marker in the bottom bar sits behind the icon and no longer cuts through the names. Long names shrink instead of losing letters.

## 1.2.0 (31 December 2026)

### Added

- A total budget for the month. Set one amount; every expense counts towards it, and the bar on Home shows which categories the money went to and how much is left. Limits per category still work alongside it, and both alert you at 80% and when you go over.
- Glass theme: see-through panes over soft colour, in light and dark.
- Repeating expenses: rent, bills or subscriptions add themselves every week, month or year when you open the app.
- App lock (optional): open SpendJar with your fingerprint, face or the phone's PIN. Widgets then hide your amounts.
- Three home-screen widgets: the month's total (2x2), spending by category (4x2) and budget left (2x2).
- Google Drive sync (optional, Android): sign in with Google and SpendJar keeps one small file in its own hidden folder in your Drive. Lost your phone? Sign in on the new one and everything is back. Two phones on the same account stay in step.

### Changed

- The first screen always shows how to get your records back, and opens them right after you sign in or restore.
- Credits name Abdul Wahab as the maker, with Saad as collaborator.
- *Check for updates* is now a button at the top of Settings.
- The bottom bar is a floating pane of glass in every theme, and its marker flows like a drop to the tab you choose. Touching a row lights it softly instead of filling a box.
- Motion flows like water: pages slide in layers, the add form grows out of its button, markers stretch as they move, and a new theme spreads from where you tap. It all stays off when the phone is set to reduce motion.

### Fixed

- Category percentages now add up to 100. Rounded one by one, they could read 101%.

## 1.0.0 (31 December 2026)

The first release of SpendJar, based on LifeSync 2.0.

### Added

- New name, icon, and a minimal design with short, quiet animations. They stay off when the phone is set to reduce motion.
- Material colour themes in light and dark, and one that follows the phone's wallpaper (Android 12 and later).
- Monthly budgets per category, with alerts at 80% and when you go over.
- Udhaar: who owes you and whom you owe.
- In-app updates, with a notification when a new version is ready.
- Restore of LifeSync backups.
- Licenses and credits in Settings.

### Fixed

- 53 bugs found in an audit of the LifeSync code, in areas such as reminders, backups, dates, totals and screen layout.
