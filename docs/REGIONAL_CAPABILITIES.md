# What Apple allows, by region

Sources: Apple's developer documentation for TelephonyMessagingKit,
IdentityLookup and MessageUI, read in December 2026. Apple can change these
rules; check before each release.

| Capability | India and most regions | European Union | Framework |
|---|---|---|---|
| Be the default app for SMS, MMS and RCS | Not available | Available to apps Apple has granted the Default Carrier Messaging App entitlement, iOS 26+, EU account and device | TelephonyMessagingKit |
| Read incoming SMS in the app | No | Only as the default carrier messaging app | TelephonyMessagingKit |
| Read Apple Messages history or iMessage | No | No | none |
| Sort SMS from unknown senders into folders in Apple's Messages | Yes, user enables the filter in Settings | Yes | IdentityLookup |
| Keep or forward filtered message text | Not permitted | Not permitted | IdentityLookup rules |
| Send a text | Through Apple's sheet; the user presses Send | Same, or directly as the default app | MessageUI |
| Schedule a text to send by itself | No | Not implemented in MsgIQ | none |
| Read one-time codes from Apple's Messages | No (iOS offers them on the keyboard itself) | No | none |
| Block a number system-wide | No (only by the user, in Phone or Messages) | No | none |

## What MsgIQ does about it

- Decides the mode when it starts and whenever it returns to the foreground.
- In India: Smart Assistant mode. MsgIQ says so in onboarding and in Settings,
  "What works on this iPhone".
- Declares the carrier messaging entitlement for the app only. CI fails if
  the SMS filter or the widgets carry it.
- Makes no attempt to get around regional checks.

## Getting Full Carrier Messaging

Done on 27 December 2026: the Default Carrier Messaging App capability is an
ordinary checkbox on the app identifier (no request form), and the app is
signed with `com.apple.developer.carrier-messaging-app` from build 14.
Still open: a test on an EU device with an EU Apple account. Apple's guide
also mentions an Apple-provided provisioning profile for testing in other
regions; how to obtain it is not known. Until one of these has been done,
every row for that mode is "pending physical-device testing".
