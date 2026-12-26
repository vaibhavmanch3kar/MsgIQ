# Feature coverage

Status words used here, and nowhere else:

- **Supported and tested**: covered by automated tests that have passed. See
  TEST_RESULTS.md for which tests and where they ran.
- **Pending device**: built, not yet checked on a real iPhone.
- **Region-restricted / Entitlement-restricted**: Apple allows it only in some
  regions or for approved apps.
- **User-assisted**: works, with a step the user does by hand.
- **Unsupported by Apple**: iOS gives no public way to do it.
- **Not yet implemented**.

Nothing in this project has been run on a physical iPhone. No row below
should be read as "works on a phone" until DEVICE_TESTING.md has been
carried out.

## By feature

| Feature | Smart Assistant (India) | Full Carrier (EU) | Notes |
|---|---|---|---|
| Receive SMS, MMS, RCS in MsgIQ | Unsupported by Apple | Entitlement-restricted | Code exists behind an iOS 26 check; never run |
| Read Apple Messages history, iMessage | Unsupported by Apple | Unsupported by Apple | |
| Sort unknown-sender SMS inside Apple's Messages | Pending device | Pending device | Filter logic has unit tests; iOS calling it does not |
| Import by paste, file, Siri or Shortcuts | User-assisted | User-assisted | Parsers have engine tests |
| Inbox tabs, unread counts, search, star, archive, pin, private, multi-select, swipe actions | See TEST_RESULTS.md | Pending device | |
| Re-file a message or a sender; user rules | See TEST_RESULTS.md | Pending device | Engine tests cover rules and learning |
| Compose and send | User-assisted | Entitlement-restricted | Apple's sheet cannot open in a simulator: Pending device |
| Attach photos | User-assisted, Pending device | Not yet implemented | MMS is up to the carrier and Apple's sheet |
| Drafts, quick replies, signature | See TEST_RESULTS.md | Pending device | |
| Voice to text | User-assisted | User-assisted | The keyboard's own dictation |
| Scheduled send | User-assisted | Not yet implemented | A notification at the chosen time; the user presses Send |
| Delivery status of a sent text | Unsupported by Apple | Not yet implemented | Apple's sheet reports only sent, cancelled or failed |
| Dual-SIM choice | Unsupported by Apple | Entitlement-restricted | |
| Classification (4 categories, 6 languages) | Engine tested on generated data | same | Real-world accuracy is unmeasured |
| Finance: accounts, UPI, cards, wallets, refunds, categories, trends, repeating payments, CSV | See TEST_RESULTS.md | Pending device | Estimates from SMS, labelled as such |
| Finance lock with Face ID | Pending device | Pending device | A simulator has no Face ID hardware |
| Reminders: 13 kinds, manual, edit, snooze, done, history | See TEST_RESULTS.md | Pending device | |
| Reminder notifications | Pending device | Pending device | |
| OTP shown with copy button | See TEST_RESULTS.md | Pending device | Only for messages MsgIQ holds |
| Read system OTPs | Unsupported by Apple | Unsupported by Apple | Not attempted |
| Fraud Shield with reasons; link check | Engine tested on generated data | same | Warnings, never a guarantee |
| Offers and deliveries | Engine tested on generated data | same | |
| Menus in en, mr, hi, gu, ta, te | mr, hi written by the developer; gu, ta, te need native review | same | Detailed screens are English only |
| Translate a message | Pending device | Pending device | Apple's on-device sheet |
| Widgets (reminders, spending, Lock Screen) | Pending device | Pending device | |
| Live Activity countdown | Pending device | Pending device | Started by the user from a reminder |
| Siri and Shortcuts (4 actions) | Pending device | Pending device | |
| Spotlight for reminders | Pending device | Pending device | |
| Encrypted backup file and restore | See TEST_RESULTS.md | Pending device | Saved to iCloud Drive or Files by hand |
| Automatic iCloud sync | Not yet implemented | Not yet implemented | Would need CloudKit, which is a network service |
| Apple Intelligence summaries | Pending device | Pending device | Built-in summary otherwise |
| Liquid Glass look | Pending device (iOS 26) | same | Plain materials on iOS 18 |
| Live train or flight status | Not yet implemented | Not yet implemented | MsgIQ makes no network calls; it links to official sites |
| Block a sender system-wide | Unsupported by Apple | Unsupported by Apple | Hidden in MsgIQ and marked junk by the filter |

## By reference screenshot

Twenty SMS Organizer screenshots were received. The brief mentioned forty and
an earlier written specification; the other twenty and that specification
never arrived, so they are not covered here. The screenshots show a real
person's messages and were used only to see which screens exist. None of
their content is in the app, the tests or this repository.

| Screen in the reference | MsgIQ | Status |
|---|---|---|
| Inbox with Personal, Transactions, Promotions, Starred tabs | Messages tab with chips for Personal, Transactions, Promotions, OTP, Starred | Built |
| Retirement banner | Not applicable | Left out on purpose |
| Compose button | Round compose button, bottom right | Built |
| Bottom tabs Messages, Reminders, Finance | Five tabs: Messages, Reminders, Finance, Protection, Settings | Built |
| Overflow menu (mark all read, archived, blocked, settings…) | "More" menu: unread only, mark all read, catch me up, import, drafts, archived, blocked, suspicious, private | Built |
| Archive, empty | Archived list with its own empty state | Built |
| Conversation lists | Conversation rows with avatar, preview, unread count, pin and risk badge | Built, own design |
| Reminders: All Reminders, History | Reminders tab: Upcoming, Deliveries, Offers, History | Built |
| Finance: Show balance, accounts, "Balance powered from SMS, actual may vary" | Finance tab with Show balances, accounts and cards, the same warning in MsgIQ's words | Built |
| Settings list | Settings tab | Built |
| General: signature, default folder, MMS size, font size, 24-hour | General: signature, default folder, text size, 24-hour, quick replies | Built. MMS size: Unsupported by Apple (the system sheet decides) |
| Message rules: delete older OTP, promotional, blocked | Message rules: the same three, plus custom rules | Built |
| Notifications toggles | Notifications: reminders, lead time, send-later | Built. New-message notifications: Unsupported by Apple in Smart Assistant mode |
| Swipe actions | Swipe actions: left and right | Built |
| Backup & restore (Google Drive) | Backup and restore: encrypted file, saved wherever the user chooses | Built, different by design |
| Default SIM dialog | Line picker when sending | Entitlement-restricted |
| AutoStart dialog | Not applicable | Android only |
| Onboarding "You're ready!" with counts | Last onboarding page with counts per category | Built |

"Built" means the screen exists in the code. Whether it has been compiled, run
and tested is recorded in TEST_RESULTS.md.
