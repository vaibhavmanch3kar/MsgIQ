# Status

Last updated 27 December 2026.

## Validation so far

Every build and test below ran on a GitHub-hosted Mac (Xcode 27.2 since 27 December 2026, Xcode 26.6 before) in iPhone simulators, except the engine tests, which also run in WSL on the owner's PC. **Nothing has run on a physical iPhone, and no person has used the app.** The app is launched and driven by automated UI tests, and I have looked at the screenshots they take.

| Step | Commit | Run | Result |
|---|---|---|---|
| First push | 89112e4, d3742f9 | 51935963854, 51936334539 | Did not start: the account had no Mac minutes left for private repositories. The owner made the repository public |
| First compile | d3742f9 | 51936623737 | One compile error (an engine type had no public initialiser). The run then hung in the UI-test step and was cancelled |
| Second compile | 5b79c04 | 51937712094 | Compiled. Engine 63 of 63. Unit tests: 2 of 16 failed (clean-up and sample removal threw: a database query the store cannot run). Large datasets 5 of 5, UI tests 4 of 4, unsigned Release archive made |
| Fixes | 85dd9fc | 51942024133 | **All green.** Engine 63 of 63; unit tests 16 of 16; datasets of 1,000, 10,000, 20,000, 50,000 and 100,000 messages 5 of 5; UI tests 4 of 4; unsigned Release archive made (3.4 MB app, both extensions inside, privacy manifest present) |
| Layout runs and audit | b6a8d59 | 51944917012 | **All green.** Layout test passed on iPhone 17, iPhone 17e (small) and iPhone 17 Pro Max (large). Accessibility audit ran on the five main screens: 57 remarks (a report, not a gate). App Store pictures made on the large simulator |
| Signed, no upload | same | 51952201341 | Never ran: GitHub had no Mac runner and cancelled it after 15 minutes |
| Signed, no upload | same | 51953983427 | **Green.** First signed build. App, SMS filter and widgets all keep the shared-space entitlement after signing |
| Upload | same | 51954929979 | Signed, then **refused by App Store Connect**: portrait-only, and Apple wants all four orientations declared for iPad multitasking |
| Upload | 124630d | 51955486936 | Never ran: no Mac runner |
| Upload | 124630d | 51957234847 | Uploaded as 1.0.0 (5), then **rejected by Apple during processing**: error 90626, a Siri shortcut description contained the word "iPhone". Tag `testflight-5` |
| Accessibility changes | 41392c9 | 52031795582 | Audit remarks down from 57 to 22. Everything passed except the large-iPhone layout step, where the test never started before the 20-minute limit (the simulator, not the app) |
| Upload | 0f03729 | 52032169093, 52033845919, 52035576794 | Never ran: no Mac runner, three times |
| Upload | 0f03729 | 52037286744 | **Build 1.0.0 (9) accepted by TestFlight** (status Complete, in the internal group "Owner"). Tag `testflight-9` |
| First run with Xcode 27.2 and iOS 27.2 | 37b52c1 | 52060395683 | All passed except the onboarding test: after the 300 sample messages were saved the page did not move on (KNOWN_ISSUES 14) |
| Import no longer waits for widgets and notifications | 5570dc4 | 52070109969 | Build, engine, database, large datasets, all UI tests and the small-iPhone layout passed on iOS 27.2; the large-iPhone layout and the archive passed too |
| Upload | 5570dc4 | 52073485196 | **Build 1.0.0 (10) accepted by TestFlight**, built with Xcode 27.2 and the iOS 27 SDK. Tag `testflight-10` |
| Wording fix, upload | 6b6a50b | 52082566776 | **Build 1.0.0 (11) accepted by TestFlight**. Tag `testflight-11`. The owner reported it works as expected on an iPhone; no checks were recorded |
| Carrier messaging entitlement and the Default messaging app row | c672a11 | 52085540475 | Build, all tests, both layout runs and the archive passed on iOS 27.2 |
| Upload | c672a11 | 52085776110 | **Build 1.0.0 (14) accepted by TestFlight**, signed with the Default Carrier Messaging App entitlement (app only). Tag `testflight-14`. Builds 12 and 13 were signed without upload |

Two faults were found by running, not by reading:

1. Deleting what was derived from messages (used by clean-up rules, sample removal and deleting a conversation) threw an error. Found by two unit tests. Fixed.
2. Finance opened on the oldest month instead of the latest. Found in the first screenshots. Fixed, and a test now holds the order.

| Check | Result |
|---|---|
| Compiles in Xcode, Debug and Release | Yes |
| Engine tests (classification, OTP, finance, reminders, fraud, importers) | Passed, on the Mac runner and in WSL |
| Database, backup and SMS-filter decision tests | Passed in a simulator |
| 1,000 to 100,000 made-up messages imported | Passed in a simulator; timings in `docs/PERFORMANCE.md` |
| UI tests driving the app in a simulator | Passed |
| Layout test on a standard, a small and a large iPhone | Passed in simulators |
| Accessibility audit | Ran; 22 remarks left of 57 (KNOWN_ISSUES 13) |
| Signed build, shared space kept by app, filter and widgets | Yes |
| In TestFlight | Build 1.0.0 (14), 27 December 2026, accepted by Apple, iOS 27 SDK. The owner reported that builds 9 and 11 work as expected on an iPhone; no checks were recorded. Carrier messaging has not run on any device |
| A person tapping through the app | **Not done** |
| Physical iPhone | **Not done** |
| Signed build, TestFlight | **Not done**; needs the owner's Apple details |
| Full Carrier Messaging | **Never run**; no entitlement |

## What the tests prove

- The engine's rules, on made-up messages.
- Import files each message once; conversation totals match; old imports arrive read; moving a conversation keeps its messages; a blocked sender stays out of the inbox; clean-up keeps starred messages; erase removes everything; sample data can be removed without touching other messages.
- A backup is encrypted, opens with the right passphrase and refuses a wrong one or a changed file.
- The SMS filter's decision code never hides a one-time code, honours blocks and rules, and maps to Apple's actions. This tests the decision, not iOS calling the extension.
- The app launches; all five tabs show seeded data; a conversation opens; onboarding ends in the app; the menus switch to Marathi; a reminder can be added by hand.

## What they do not prove

Anything in `docs/DEVICE_TESTING.md`: the filter inside Apple's Messages, notifications, Face ID, widgets, the Live Activity, Siri, Spotlight, Apple's send and translation sheets, Apple Intelligence, MMS, RCS, carrier messaging. Also untested by any automated test: compose, search typing, swipe actions, multi-select, the rule editor, backup from the screen, file import from the screen, the Finance lock.

## What is left

1. Owner: App IDs, app group, App Store Connect record, four repository secrets (`docs/TESTFLIGHT.md`).
2. First signed build with upload switched off, to check the shared-space entitlement survives signing.
3. `docs/DEVICE_TESTING.md` on a real iPhone.
4. UI tests for the untested screens above; layout runs on a small and a large iPhone; the accessibility audit.
5. Native review of Marathi, Hindi, Gujarati, Tamil and Telugu.
6. Privacy policy and support pages; trademark check for the name.
