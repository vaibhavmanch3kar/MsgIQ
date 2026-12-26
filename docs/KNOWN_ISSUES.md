# Known issues

Last updated 26 December 2026. The ones that matter most first.

1. **No person has used the app, and it has never run on a real iPhone.** The SMS filter being called by iOS, notifications, Face ID, widgets, the Live Activity, Siri, Spotlight, Apple's send sheet, translation and Apple Intelligence are all unverified. `docs/DEVICE_TESTING.md` is the list to work through.
2. **In India the app cannot receive SMS.** That is Apple's rule, not a fault. New texts stay in Apple's Messages; MsgIQ holds only what the user brings in.
3. **Full Carrier Messaging has never run.** The code is behind an iOS 26 check and needs Apple's entitlement, an EU account and an EU device.
4. **Accuracy on real messages is unmeasured.** The 100% figures in `docs/PERFORMANCE.md` compare the engine with its own generator of made-up messages.
5. **Fraud Shield is a set of rules.** It will miss scams and will sometimes flag genuine messages.
6. Finance figures are estimates from message text. A missed or duplicated bank text makes them wrong.
7. Gujarati, Tamil and Telugu menus were written without a native speaker's review. Marathi and Hindi need one too. Detailed screens are in English only.
8. Text search scans message bodies. It may be slow on a phone with 100,000 messages.
9. The backup file is protected only by its passphrase. A short passphrase can be guessed by someone who has the file.
10. There is no automatic iCloud sync; a backup file can be saved to iCloud Drive by hand.
11. The app icon was drawn by a script, not by a designer.
12. Finance "Spent" is spending minus refunds, while the category list shows spending before refunds, so the two can differ. A refund is not shown under "Received".
13. The accessibility audit (run 51944917012) made 57 remarks that are not fixed: contrast failures (the "Received" label in Finance, the selected chip in Messages, the Check button and its note in Protection), clipped text (Finance totals and notice, a reminder title, three Settings rows, the search field) and large text sizes only partly supported (Select button, Protection fields, three Settings rows). The layout test passed on three simulator sizes, but compose, search, swipe actions, multi-select, the rule editor, backup and file import have compiled without any test or person using them. In the App Store pictures the compose button overlaps the date of the last visible row, and Finance shows "Received 0" in a month with a refund.
14. The TestFlight workflow has never run to the end for this app.
15. Only 20 of the 40 reference screenshots, and no earlier written specification, were received. Screens that appear only in the missing material are not covered.
