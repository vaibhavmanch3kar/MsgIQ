# Test results

Last updated: 26 December 2026. Run 51942024133 on commit 85dd9fc, GitHub-hosted Mac, Xcode 26.6, iPhone 17e simulator.

## Summary

| What | Where it ran | Result |
|---|---|---|
| Engine unit tests | Mac runner; also Swift 6.4.4 on Linux (WSL) | 63 of 63 passed |
| App, SMS filter, widgets: compile, Debug and Release | Mac runner | Compiled |
| App unit tests (`MsgIQTests/StoreTests`) | Simulator | 16 of 16 passed |
| Datasets of 1,000, 10,000, 20,000, 50,000, 100,000 made-up messages (`ScaleTests`) | Simulator | 5 of 5 passed |
| UI tests (`MsgIQUITests`) with 18 screenshots and a screen recording | Simulator | 4 of 4 passed |
| Unsigned Release archive for a real iPhone | Mac runner | Made; 3.4 MB app, both extensions inside, privacy manifest present |
| No networking code; no write or log in the SMS filter; carrier entitlement not declared | Mac runner | All three checks passed |
| Small and large iPhone layouts; accessibility audit | | **Not run** |
| Anything on a physical iPhone | | **Not done** |
| Signed build, TestFlight | | **Not done** |
| Full Carrier Messaging | | **Never run**; no entitlement |

## History

- Run 51936623737: one compile error (an engine type without a public initialiser).
- Run 51937712094: compiled; 2 of 16 unit tests failed. Clean-up and sample removal threw because the database could not run one query. Fixed by matching in memory.
- The first screenshots showed Finance opening on the oldest month. Fixed; a test now checks the order.
- Run 51942024133: everything above passed.

## What the UI tests do

1. Start with 300 made-up messages; visit Messages (Transactions, Personal, OTP), open a conversation, then Reminders, Deliveries, Offers, Finance, Protection, Settings and the feature list.
2. Go through onboarding to the last page with the sample data.
3. Start in Marathi and read the tab names.
4. Add a reminder by hand.

They do not use compose, search, swipe actions, multi-select, the rule editor, backup, file import or the Finance lock. Those screens have compiled and nothing more.

## How to reproduce

Engine: `swift test --package-path Packages/MsgIQCore`

Everything else: push to GitHub, or Actions, "Build and test", Run workflow. The run uploads `test-artifacts` (logs, `summary.txt`, screenshots, `demo/msgiq-simulator-demo.mp4`) and the unsigned archive.

## Not covered by any automated test

Face ID, notifications arriving, widgets on a Home Screen, the Live Activity, Siri, Spotlight, Apple's send sheet, Apple's translation sheet, Apple Intelligence, the SMS filter being called by iOS, MMS, RCS, carrier messaging. See DEVICE_TESTING.md.
