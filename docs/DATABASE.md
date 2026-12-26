# Database

SwiftData, one store in the app's private container
(`Application Support/MsgIQ.store`), no CloudKit. iOS encrypts the file while
the phone is locked (default data protection).

| Model | Unique key | Holds | Indexed on |
|---|---|---|---|
| `MessageRecord` | `fingerprint` | sender, body, date, direction, category, confidence, read, starred, risk (0–3), OTP, language, amount, source, whether the user filed it | thread+date, date, category+date, risk+date, starred+date |
| `ThreadRecord` | `key` = sender key + category | title, last body and date, unread, count, pin, archived, blocked, private, highest risk | category+date, sender |
| `LedgerRecord` | `fingerprint` | one payment: kind, amount (paise), instrument, institution, masked account, counterparty, balance, limit, reference, category | date, account+date |
| `ReminderRecord` | `id` | kind, title, due, amount, reference, notes, done, manual, source fingerprint, merge key | due |
| `OfferRecord` | `fingerprint` | merchant, code, discount, expiry | date |
| `DeliveryRecord` | `key` (tracking number or merchant) | merchant, courier, status, expected date | date |
| `DraftRecord` | `id` | recipients, body, optional send-later time | updated |

Rules:

- Money is stored as whole paise (`Int64`), never floating point.
- A conversation is one sender in one category, so a bank's OTPs and its
  transaction alerts appear as separate conversations under their own tabs.
- Ledger, reminder, offer and delivery rows carry the fingerprint of the
  message they came from, so deleting a message removes what was derived from it.
- Re-importing the same message is a no-op (fingerprint match).
- Settings (rules, re-filed senders, blocked senders, swipe choices, quick
  replies) live in `UserDefaults`, not in the database.

## Backup file

`*.msgiqbackup` = an `MSGIQBK1` header, a random salt, then an AES-256-GCM sealed box. The key
is PBKDF2-HMAC-SHA256 of the user's passphrase, 210,000 rounds. The payload is
zlib-compressed JSON of messages, manual reminders and portable settings.
Sample (made-up) messages are left out. There is no recovery without the
passphrase.

## Migration

Schema version 1. Any later change must add a `VersionedSchema` and migration
plan before release; none exists yet because there is nothing to migrate from.
