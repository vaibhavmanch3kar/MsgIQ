# Changelog

## 1.0.0 (not released)

Nothing has been published. No build has been installed on an iPhone.

### Build 14, in TestFlight (27 December 2026)

- The app is signed with Apple's Default Carrier Messaging App entitlement. Apple offers the choice only to people with an EU account on a device in the EU; it has not been tried on such a device.
- Settings has a "Default messaging app" row that opens the Default Apps page of the Settings app.

### Build 11 (27 December 2026)

- The app no longer says a message can be shared into it from Apple's Messages.

### Build 10 (27 December 2026)

- Built with Xcode 27.2 and the iOS 27 SDK.
- An import no longer waits for widgets, notifications and search, which left the screen stuck on iOS 27.
- CSV exports of an iPhone backup import with their dates, and sent messages land in the right conversation.

### Build 9, in TestFlight (27 December 2026)

- Text and symbol colours adapt to light and dark for a contrast of at least 4.5 to 1; stronger grey for secondary text, section headings and footers.
- Finance tiles and reminder rows wrap instead of clipping; the tiles stack at the largest text sizes.
- The Check buttons in Protection stay enabled.
- Siri shortcut description no longer says "iPhone" (Apple rejected build 5 for it).

### Build 5, rejected by Apple after upload (26 December 2026)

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
