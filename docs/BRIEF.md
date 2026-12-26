# The brief, in short

The owner's request, condensed. The rules at the end are quoted from it and are binding.

Build **MsgIQ – Smart Messages. Simplified Life.**: an original iPhone app, Swift and SwiftUI only, that gets as close to an SMS organiser as Apple's public frameworks allow, with its own identity.

- Two modes chosen at run time: Full Carrier Messaging (TelephonyMessagingKit, where Apple allows it) and Smart Assistant (SMS filter extension, Apple's send sheet, messages the user brings in).
- Smart inbox, messaging, offline classification tuned for Indian formats, finance from SMS, reminders, OTP handling, Fraud Shield, offers and deliveries, six languages.
- Five tabs: Messages, Reminders, Finance, Protection, Settings.
- Widgets, Siri shortcuts, Spotlight, Face ID, Live Activities, encrypted backup, Apple Intelligence summaries with a fallback.
- Tests with made-up datasets of 1,000 to 100,000 messages; a feature matrix with honest statuses.

Twenty reference screenshots were received. The brief spoke of forty and of an earlier written specification; neither the other twenty nor that specification arrived.

## Rules quoted from the brief

- "Do not attempt to bypass Apple's regional restrictions or application sandbox."
- "The SMS filtering extension must not persist or transfer restricted incoming message content to the main application through unsupported mechanisms."
- "Do not intercept system OTPs or bypass Apple's security mechanisms."
- "Never claim guaranteed fraud prevention."
- "Do not silently transmit private messages to remote translation or AI services."
- "Never extract the protected Apple Messages database, access other applications' private storage or use reference screenshot personal information as test data."
- "No SMS data in analytics or crash reports. No unauthorized upload of personal content. No advertising SDK access to message data."
- "Use only public Apple frameworks. Do not use private APIs, jailbreak-dependent functionality, entitlement spoofing, regional restriction bypasses or other techniques that violate Apple platform requirements."
- "Carrier messaging, real filtering extension behavior, entitlements, provisioning, MMS and RCS require appropriate physical-device verification. Never claim these features have passed based on simulator tests alone."
- "Do not create a visually identical copy of Microsoft SMS Organizer or Apple Messages."
- "Do not present unsupported features as completed."
