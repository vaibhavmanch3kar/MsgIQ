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
- Never declares the carrier messaging entitlement unless Apple has granted
  it. CI fails if it appears in the project.
- Makes no attempt to get around regional checks.

## Getting Full Carrier Messaging

Request the entitlement from Apple, add it to `project.yml`, and test on an EU
device with an EU Apple account. Until that has been done, every row for that
mode is "Entitlement-restricted" or "pending physical-device testing".
