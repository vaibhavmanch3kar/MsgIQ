# App Store listing (draft)

Draft written on 27 December 2026. Nothing here has been entered in App Store
Connect. The owner must read and approve every line before it is used.

## Name and subtitle

- Name: MsgIQ
- Subtitle (30 characters at most): Smart Messages. Simplified Life.

## Promotional text (170 characters at most)

Sort bank alerts, bills, codes and offers you bring in, see reminders before they are due, and get a warning when a message looks like a scam. Works offline.

## Description

MsgIQ is an organiser for text messages. Add your messages by pasting them or importing a file, and MsgIQ sorts them on your iPhone into Personal, Transactions, Promotions and one-time codes.

What it does

- Sorts messages you add, with search, star, archive, pin and private conversations.
- Finds bills, recharges, travel, deliveries and appointments and turns them into reminders.
- Shows estimated spending, accounts and cards from the bank and wallet messages you add. Figures are estimates from message text and may differ from your statement.
- Warns when a message shows common signs of a scam and says why. It cannot catch every scam.
- Includes an SMS filter that sorts texts from unknown senders into folders inside Apple's Messages.
- Menus in English, Marathi, Hindi, Gujarati, Tamil and Telugu.
- Lock Finance and private conversations with Face ID.
- Save an encrypted backup file wherever you choose.

What to know

- Your texts keep arriving in Apple's Messages. MsgIQ works with the messages you bring into it.
- Sending a message uses Apple's own send sheet; you press Send.
- MsgIQ does not connect to the internet. Your messages stay on your iPhone.

## Keywords (100 characters at most)

sms,organiser,organizer,bills,reminders,otp,spam,filter,bank,upi,expenses,scam,marathi,hindi

## Category

Primary: Productivity. Secondary: Utilities.

## Privacy

- Privacy label: Data Not Collected.
- Privacy policy URL: needed, not yet published.
- Support URL: needed, not yet published.

## Notes for App Review

- MsgIQ does not read Apple's Messages. People add messages by paste, by file or through Shortcuts. In Settings, "Add 300 made-up messages" fills the app with sample data.
- The SMS filter extension (IdentityLookup) classifies on the device. It has no network address and stores nothing.
- Sending uses MFMessageComposeViewController.
- The app makes no network calls and has no account or sign-in.
- Default Messaging App: when chosen, the app opens a new message to the number in an im: or sms: link.
- Finance figures are estimates from message text and are labelled so in the app.

## Still to decide or supply

- Whether the App Store build should carry the Default Carrier Messaging App entitlement (see STATUS.md and KNOWN_ISSUES.md).
- Price and the countries where it is sold.
- Age rating answers.
- Contact name, phone and email for App Review.
- Copyright line.
- Screenshots from the current build (the ones in `AppStoreScreenshots/` predate the colour changes).

## Entered in App Store Connect on 27 December 2026 (version 1.0, build 15)

Nothing has been submitted for review yet.

- Subtitle: "Smart Messages. Simpler Life." (the longer line is 32 characters; the limit is 30).
- Categories: Productivity, then Utilities. Content rights: no third-party content.
- Age rating: 4+ in 172 regions (Brazil A12, Korea ALL, Vietnam 00+). Every answer was "no" or "none" except "Messaging and Chat: yes", because the app can open a new text to another person.
- Privacy policy: https://vaibhavmanchekar.com/msgiq/privacy. Data collection answer: none collected.
- Support: https://vaibhavmanchekar.com/msgiq/support.
- Price: free. Availability: 147 of 175 regions. Left out: the 27 EU member states (the carrier messaging entitlement is declared but that mode has never run on a device) and China mainland (Apple asks for a Security Assessment and an AI content filing there).
- Screenshots: the seven 1206 x 2622 pictures from CI run 52090435355, now in `AppStoreScreenshots/iphone-6.3-inch/`. The 6.9-inch and 6.1-inch folders were refreshed from the same run.
- Release: manual. Sign-in required: no. Review notes entered.
- Still empty: the App Review contact (name, phone, email), which the account owner types in.
