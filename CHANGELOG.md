# Changelog

## 1.0.0 (not released)

Nothing has been published. No build has been installed on an iPhone.

### Build 5, sent to TestFlight (26 December 2026)

- Layout test on a standard, a small and a large iPhone simulator, and Apple's accessibility audit as a report in the build summary.
- The build makes the App Store pictures (6.9-inch and 6.1-inch) in one folder.
- iPad orientations declared; App Store Connect refused the upload without them. The iPhone stays portrait only.
- App IDs, app group and the App Store Connect record created; first signed build; first upload.

### First version (26 December 2026)
- **Engine** (`Packages/MsgIQCore`): sender types, four-way classification with reasons and a confidence figure, OTP reading, payments and balances, thirteen kinds of reminder, offers, deliveries, Fraud Shield with a link check, importers for CSV, JSON, SMS Backup & Restore XML and pasted text, six-language detection, a generator of made-up messages for tests.
- **App**: onboarding, five tabs (Messages, Reminders, Finance, Protection, Settings), compose through Apple's send sheet, drafts and send-later reminders, Face ID lock for Finance and private conversations, encrypted backup file, menus in six languages.
- **SMS filter extension**: sorts unknown senders into Transactions, Promotions and Junk inside Apple's Messages. Reads its rules, stores and sends nothing.
- **Widgets**: reminders, spending, Lock Screen, and a Live Activity countdown.
- **Siri and Shortcuts**: add a message, check a message, upcoming reminders, this month's spending.
- **Build**: GitHub Actions workflows for build and test, and for a signed TestFlight build. The build fails if networking code, a write inside the SMS filter, or the carrier messaging entitlement appears.

- Fixed before any release: clean-up rules and sample removal failed on a database query; Finance opened on the oldest month.

See `docs/STATUS.md` for what has compiled and which tests have run.
