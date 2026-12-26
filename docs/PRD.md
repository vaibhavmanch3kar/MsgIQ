# MsgIQ: product requirements

**MsgIQ – Smart Messages. Simplified Life.** An iPhone app that sorts
messages, turns bills and bookings into reminders, summarises money movement
reported by SMS, and warns about scam signs. Everything runs on the device.

## Who it is for

People in India (first) who get a heavy mix of bank alerts, OTPs, delivery
updates and promotions by SMS and want them organised, in English, Marathi,
Hindi, Gujarati, Tamil or Telugu.

## The constraint that shapes the product

iOS gives no app access to the texts in Apple's Messages app, to iMessage, or
to incoming SMS, with one exception: apps Apple has approved as a Default
Carrier Messaging App, for EU accounts and devices, on iOS 26 or later. MsgIQ
therefore has two modes and picks between them when it starts.

| | Smart Assistant (India and most regions) | Full Carrier Messaging (EU, approved apps) |
|---|---|---|
| New SMS reach MsgIQ | No. They stay in Apple's Messages | Yes |
| Sorting new SMS | The MsgIQ SMS filter sorts unknown senders inside Apple's Messages | Inside MsgIQ |
| Messages inside MsgIQ | What the user pastes, shares, imports or restores | Everything received |
| Sending | Apple's message sheet; the user presses Send | From MsgIQ |
| Status | Built; see TEST_RESULTS.md | Code written, never run |

## Features

1. **Smart inbox.** Personal, Transactions, Promotions, OTP, Starred, Archived,
   Blocked, Suspicious, Private (Face ID). Unread counts, search, pin,
   multi-select, configurable swipe actions, re-filing that teaches the app
   about a sender, and user rules.
2. **Messaging.** Compose with contacts, photos, quick replies, signature,
   drafts, copy, forward, share, and "remind me to send later".
3. **Classification.** Offline rules tuned for Indian sender headers and
   formats, with a confidence figure, the reasons, and a "check the tab" mark
   when unsure.
4. **Finance.** Accounts, cards, wallets, UPI, refunds, last balance a message
   mentioned, categories, monthly trend, repeating payments, CSV export, Face
   ID lock. Always labelled as estimates from SMS.
5. **Reminders.** Train, flight, bus, hotel, movie, doctor, school, electricity,
   card due, insurance, EMI, subscription, delivery; manual reminders; snooze;
   done; history; notifications; links to official sites only.
6. **OTP.** Code shown large with a copy button; the copy clears after two
   minutes. MsgIQ never reads codes from Apple's Messages.
7. **Fraud Shield.** A score with plain-language reasons and a link check. It
   never claims to prevent fraud.
8. **Offers and deliveries.** Coupon codes with expiry; delivery status by
   tracking number.
9. **Languages.** Menus in six languages; on-device language detection; Apple's
   on-device translation sheet.
10. **iPhone extras.** Reminder and spending widgets, Lock Screen widget, Live
    Activity countdown started by the user, Siri and Shortcuts, Spotlight for
    reminders, encrypted backup file, Apple Intelligence summaries with a
    built-in fallback.

## Not in this version

Live train or flight status (needs a network source; MsgIQ makes no network
calls), iCloud sync of the database (the encrypted backup file can be saved to
iCloud Drive by hand), group MMS composition beyond what Apple's sheet offers,
and anything that would need access to Apple's Messages data.

## Success measures

Accuracy on a held-out set of real, consented messages (not yet available; the
current figures come from generated data), import of 100,000 messages without
running out of memory, and zero network calls.
