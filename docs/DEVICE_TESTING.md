# Testing on a real iPhone

None of this has been done yet. A simulator cannot receive SMS, has no SIM, no
Face ID hardware and does not run SMS filters, so these checks need a phone.
Record the result of each line with the date, iPhone model and iOS version.

You need: an iPhone on iOS 18 or later with a SIM, a TestFlight build (see
TESTFLIGHT.md), and a second phone that is **not** in the iPhone's contacts.

## 1. Install and onboarding

1. Install from TestFlight and open MsgIQ.
2. Go through onboarding. The "How MsgIQ works" page must say Smart Assistant
   in India.
3. Choose "Try it with 300 made-up messages". The last page must show counts.

## 2. SMS filter

1. Settings app, Apps, Messages, Unknown & Spam, SMS Filtering: choose MsgIQ.
   Pass: MsgIQ is listed and can be chosen.
2. From the second phone send: `Rs.500 debited from A/c XX1234 to TEST. Avl Bal Rs.1,000`.
   Pass: it appears under Transactions in Apple's Messages.
3. Send: `Flat 50% OFF today only! Use code SAVE50. T&C apply`.
   Pass: Promotions.
4. Send: `123456 is your OTP for login. Do not share it.`
   Pass: it is **not** filtered away, and iOS offers the code on the keyboard.
5. Send: `Dear customer your KYC is pending, account will be blocked today. Update at http://bit.ly/x`.
   Pass: Junk.
6. In MsgIQ block the second phone's number, then send any text. Pass: Junk.
7. Open MsgIQ. Pass: none of these five texts appear in MsgIQ. (They must not:
   the filter may not pass messages to the app.)

## 3. Import and inbox

1. In Apple's Messages copy a bank text; in MsgIQ, Messages, More, Import,
   Paste, Add. Pass: it appears under Transactions and in Finance.
2. Share a `.csv` or SMS Backup & Restore `.xml` file to the Files app and
   import it. Note how long 10,000 messages take.
3. Search for a sender, an amount and a word.
4. Swipe both ways, pin, archive, make private, move to another tab.

## 4. Sending

1. New message, pick a contact, type, Continue to send. Pass: Apple's sheet
   opens with the number and text filled in; after Send the message shows in
   the MsgIQ conversation as sent.
2. Attach a photo. Pass: Apple's sheet shows the photo.
3. "Remind me to send it later", two minutes ahead, lock the phone. Pass: a
   notification arrives; tapping it opens the message ready to send.

## 5. Finance lock

1. Open Finance. Pass: Face ID is asked for.
2. Leave the app and return. Pass: locked again.
3. Add the spending widget while the lock is on. Pass: it shows "Locked".
4. Ask Siri "Show my spending in MsgIQ". Pass: it says Finance is locked.

## 6. Reminders, widgets, Live Activity

1. Add a manual reminder 3 minutes ahead with "At the time". Pass: notification.
2. Add the reminders widget to the Home Screen and Lock Screen.
3. Open a reminder due within 8 hours, "Show a countdown on the Lock Screen".
4. Pull down Spotlight and search the reminder's title.

## 7. Other

- Touch and hold a message, Translate.
- Catch me up (with and without Apple Intelligence on a supported iPhone).
- Make a backup, erase everything, restore it.
- VoiceOver through each tab; largest Dynamic Type size; dark mode.
- Switch the language to Marathi and Hindi and read every tab.

## Full Carrier Messaging (EU only)

Cannot be tested without Apple's entitlement, an EU Apple account and an EU
device. If those exist: set MsgIQ as the default messaging app, receive and
send SMS on each SIM, then MMS and RCS. Until then that mode stays untested.
