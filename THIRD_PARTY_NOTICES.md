# Third-party notices

MsgIQ contains no third-party code, libraries, fonts, images, sounds or other assets.

- It is built only on frameworks that ship with iOS: SwiftUI, SwiftData, Charts, IdentityLookup, MessageUI, ContactsUI, PhotosUI, Translation, NaturalLanguage, App Intents, WidgetKit, ActivityKit, UserNotifications, LocalAuthentication, CryptoKit, Security, Core Spotlight, and, only where the iPhone has them, FoundationModels and TelephonyMessagingKit.
- `Packages/MsgIQCore` is this project's own code and depends on Foundation only.
- The app icon was drawn for this project by a script.
- Test messages are made up by `SyntheticDataset`. No real person's messages are in the repository.
- XcodeGen is used on the build machine to make the Xcode project. It is a build tool and is not part of the app.

MsgIQ is an independent app. Microsoft SMS Organizer was looked at as a reference for which screens such an app has; none of its code, artwork, wording or layout is used. Bank, courier and shop names appear only as words the classifier recognises in a message.

If a dependency is ever added, record its name, version, licence and where it is used here before it is merged.
