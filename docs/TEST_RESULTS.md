# Test results

Last updated: 26 December 2026.

## Summary

| What | Where it ran | Result |
|---|---|---|
| Engine unit tests (63) | Swift 6.4.4 on Linux (WSL), developer's laptop | 63 passed, 0 failed |
| Engine on 1,000 to 100,000 generated messages | Same | Completed; figures in PERFORMANCE.md |
| App, SMS filter and widgets: compile | GitHub Mac runner | **Not run.** The first CI run did not start: the account's included Mac minutes for private repositories are used up |
| App unit tests (`MsgIQTests`, 16 tests + 5 dataset sizes) | Simulator on CI | **Not run** |
| UI tests (`MsgIQUITests`, 4 tests) with screenshots and a screen recording | Simulator on CI | **Not run** |
| Unsigned release archive | CI | **Not run** |
| Anything on a physical iPhone | | **Not done** |
| Full Carrier Messaging | | **Never run**; no entitlement |

## What this means

The engine (classification, OTP, finance, reminders, fraud, offers,
deliveries, importers) is tested. All Swift code for the app itself has been
written but has never been through a compiler, because the only Mac available
is GitHub's and it has not been able to run. Expect compile errors on the
first run, and expect some tests to fail before they pass. Until CI is green,
no screen in the app should be described as working.

## How to reproduce

Engine:

    swift test --package-path Packages/MsgIQCore

Everything else: push to GitHub, or Actions, "Build and test", Run workflow.
The run uploads `test-artifacts` (logs, `summary.txt`, screenshots,
`demo/msgiq-simulator-demo.mp4`) and the unsigned archive.

## Checks CI makes besides tests

- no networking API in any target;
- the SMS filter contains no writes or logging;
- the carrier messaging entitlement is not declared.

## Not covered by any automated test

Face ID, notifications arriving, widgets on a Home Screen, the Live Activity,
Siri, Spotlight, Apple's send sheet, Apple's translation sheet, Apple
Intelligence, the SMS filter being called by iOS, MMS, RCS, carrier messaging.
See DEVICE_TESTING.md.
