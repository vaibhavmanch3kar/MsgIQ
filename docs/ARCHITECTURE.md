# Architecture

## Layout

    Packages/MsgIQCore   The engine. Foundation only, no Apple UI or storage.
                         Builds and tests on macOS and Linux.
    MsgIQ/               The app (SwiftUI, SwiftData).
      App/               Entry point, AppModel (state shared by all tabs), App Intents.
      Data/              SwiftData models, the Store actor, settings.
      Services/          Backup encryption, Keychain, Face ID, notifications,
                         Spotlight, Apple Intelligence, carrier bridge.
      UI/                Screens.
    MsgIQFilter/         SMS filter extension (IdentityLookup).
    MsgIQWidgets/        Widgets and the Live Activity.
    Shared/              Types the app, filter and widgets all compile.
    project.yml          XcodeGen definition; the .xcodeproj is generated.

iOS 18.0 is the deployment target (Tab API, SwiftData indexes, Translation).
Liquid Glass, Foundation Models and TelephonyMessagingKit are used only behind
`#available(iOS 26.0, *)`.

## Layers

- **Domain (MsgIQCore).** `MessageAnalyzer` takes an `IncomingMessage` and
  returns an `Analysis`: sender type, category, confidence, reasons, language,
  OTP, transaction, reminder, offer, delivery and fraud assessment. Pure
  functions, no I/O, safe to call from many threads.
- **Data.** `Store` is a `@ModelActor`. All bulk writes go through it, off the
  main thread. Views read with `@Query` on the main context and make small
  edits through the `DB` helpers.
- **Presentation.** SwiftUI views with `AppModel` and `AppSettings` as
  observable objects (MVVM: the two objects are the view models; views hold
  only transient state).

## Import path

1. Text, a file or a shortcut hands over raw text.
2. `MessageImporter` recognises CSV, JSON, SMS Backup & Restore XML or pasted
   text and produces `IncomingMessage` values.
3. `Store.ingest` works in batches of 500: fingerprints (SHA-256 of sender,
   time and body) are checked against the database, new messages are analysed
   in parallel, and message, thread, ledger, reminder, offer and delivery rows
   are written. A new `ModelContext` is started every eight batches so memory
   stays flat on large imports.
4. `AppModel.refreshDerived` rewrites the widget summary, reschedules
   notifications and re-indexes reminders in Spotlight.

## Mode decision

`CarrierBridge.isConfigured` asks `TelephonyMessagingSession` whether the app
is the configured carrier messaging app. It can only be true on iOS 26+ with
Apple's entitlement, which this project does not hold and does not declare.
Otherwise the app is in Smart Assistant mode.

## Boundaries that are enforced

- No networking API anywhere (checked by CI on every push).
- The SMS filter reads settings from the app group and writes nothing (checked
  by CI). There is no network URL in its Info.plist, so it cannot defer to a
  server.
- The app group holds filter rules and the widget summary only.
- The database lives in the app's own container, outside the app group, so the
  extensions cannot open it.
