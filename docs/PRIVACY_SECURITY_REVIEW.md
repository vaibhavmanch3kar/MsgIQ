# Privacy and security review

A self-review by the developer. It is not an independent audit.

## Data MsgIQ holds

Message text the user brings in, and what is derived from it (payments,
reminders, offers, deliveries). Draft messages. Settings.

## Where it is

| Data | Place | Who can read it |
|---|---|---|
| Messages and derived rows | SwiftData store in the app's own container (`groupContainer: .none`) | The app only |
| Rules, re-filed senders, blocked senders | App preferences, mirrored to the app group | App, SMS filter |
| Widget summary: up to six reminder titles and dates, month totals | App group | App, widgets |
| Backup passphrase, only if the user chooses "Remember" | Keychain, this device only, available when unlocked | The app |
| Backup file | Wherever the user saves it | Anyone with the file and the passphrase |

Message text is never written to the app group, to logs, or to analytics
(there are none).

## Network

There is no networking code in the app, the filter, the widgets or the
engine. CI greps for networking APIs on every push and fails the build if any
appear. The app opens web links (official report sites, railway enquiry) in
the browser; that is the browser's traffic and the user starts it.

Translation uses Apple's translation sheet, which works on the device with
downloaded languages. Summaries use Apple's on-device model when available.
Neither is given to a remote service by MsgIQ.

## The SMS filter

- Classifies in memory and returns an action. No writes, no logs (CI check).
- No `ILMessageFilterExtensionNetworkURL`, so iOS will not let it defer to a
  server.
- Cannot reach the app's database (different container).
- A message containing a one-time code is always allowed through.

## Things checked

| Risk | Handling |
|---|---|
| Finance visible to someone holding the unlocked phone | Face ID or passcode lock, on by default; re-locks when the app leaves the foreground; turning the lock off needs the same unlock |
| Finance leaking through the widget or Siri | Widget shows "Locked" and carries no amounts while the lock is on; the spending shortcut refuses while locked |
| Private conversations in search | Left out of search results |
| Screen contents in the app switcher | A cover is drawn whenever the app is not active |
| OTP left on the clipboard | Copied as local-only with a two-minute expiry |
| Weak backup passphrase | Eight characters minimum, PBKDF2 at 210,000 rounds; a short passphrase is still guessable offline, and the app says the file cannot be recovered without it |
| Backup tampering | AES-GCM authentication; a changed file fails to open (unit test) |
| Malicious import file | Parsers are plain Swift with no code execution; regex rules from the user are validated before saving |
| Contacts | The system picker returns one number; the app never asks for address-book access |
| Entitlement spoofing | The carrier entitlement is not declared; CI fails if it appears |
| Reference screenshots | Not in the repository (ignored), not used as test data |

## Known gaps

1. Nothing has been checked on a real iPhone: Face ID, notification privacy on
   the Lock Screen, and the filter's behaviour are unverified.
2. Reminder notifications show the reminder title on the Lock Screen, subject
   to the user's iOS notification-preview setting.
3. Spotlight indexes reminder titles and dates (not message text).
4. The database is protected by iOS file encryption, not by a second layer of
   app-level encryption.
5. Fraud Shield is a set of rules. It will miss scams and will sometimes flag
   genuine messages. The app says so wherever a verdict is shown.
6. No third-party security review has been done.

## App Store privacy label (proposed)

Data Not Collected. No tracking. Required-reason API: UserDefaults (CA92.1,
1C8F.1), declared in each target's privacy manifest.
