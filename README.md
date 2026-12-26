# MsgIQ

**Smart Messages. Simplified Life.** An iPhone app (Swift, SwiftUI) that sorts
messages, finds bills and payments in them, and warns about scam signs, all on
the device.

MsgIQ is an independent app. It is not made by or connected to Microsoft or
Apple.

**State on 26 December 2026:** the app, its SMS filter and its widgets compile,
and every automated test passes on a GitHub-hosted Mac: 63 engine tests, 16
database and backup tests, imports of up to 100,000 made-up messages, and 4 UI
tests that launch the app in an iPhone simulator. No person has used the app
and it has never run on a real iPhone. See [docs/STATUS.md](docs/STATUS.md).

## What it can and cannot do

iOS does not let any app read the texts in Apple's Messages app. So in most
countries, including India, MsgIQ runs as a **Smart Assistant**:

- its SMS filter sorts texts from unknown senders inside Apple's Messages app;
- it organises messages you paste, share or import;
- it sends through Apple's own message sheet, where you press Send.

Apple allows a full replacement messaging app only for approved apps on EU
accounts and devices. MsgIQ has code for that mode, but it has never been run.

The honest feature list is in `docs/FEATURE_MATRIX.md` and inside the app under
Settings, "What works on this iPhone".

## Layout

    Packages/MsgIQCore     rules for sorting and reading messages (no UI, runs anywhere)
    MsgIQ/                 app source
      App/                 entry point, shared state, Siri shortcuts
      Persistence/         database and settings
      Services/            backup, Face ID, notifications, Spotlight, Apple Intelligence
      DesignSystem/        colours, shared views, translations
      Onboarding/ Messages/ Reminders/ Finance/ Protection/ Settings/
    MsgIQFilter/           SMS filter extension
    MsgIQWidgets/          widgets and Live Activity
    Shared/                code the app and extensions share
    MsgIQTests/            unit tests
    MsgIQUITests/          UI tests
    docs/                  brief, status, test results, release documents

## Building

There is no Xcode project in the repository. It is made from `project.yml`:

    brew install xcodegen
    xcodegen generate
    open MsgIQ.xcodeproj

The engine (`Packages/MsgIQCore`) has no Apple-only code and can be tested
anywhere Swift runs:

    swift test --package-path Packages/MsgIQCore

GitHub Actions builds the app and runs every test on a Mac runner
(`.github/workflows/ci.yml`). `testflight.yml` makes a signed build once the
Apple secrets are added; see `docs/TESTFLIGHT.md`.
