# Getting MsgIQ onto an iPhone through TestFlight

The workflow `.github/workflows/testflight.yml` makes a signed build on a
GitHub Mac runner and uploads it. The first build Apple accepted was 1.0.0 (9) on 27 December 2026; build 5 uploaded but was rejected in processing. Check the build status in App Store Connect, not only the upload.

## One-time setup (done on 26 December 2026)

1. **Apple Developer portal, Identifiers.** Register three App IDs:
   `com.nirvaish.msgiq`, `com.nirvaish.msgiq.filter`,
   `com.nirvaish.msgiq.widgets`. Register the App Group
   `group.com.nirvaish.msgiq` and switch on App Groups for all three,
   choosing that group. (Xcode may create these by itself during the first
   run; doing it by hand removes the doubt.)
2. **App Store Connect, Apps, +.** Create the app record with bundle id
   `com.nirvaish.msgiq`. If the name "MsgIQ" is taken, pick another display
   name; the bundle id does not change.
3. **GitHub, repository Settings, Secrets and variables, Actions.** Add:
   - `APPLE_TEAM_ID`
   - `APP_STORE_CONNECT_KEY_ID`
   - `APP_STORE_CONNECT_ISSUER_ID`
   - `APP_STORE_CONNECT_KEY` (the whole text of the `.p8` file)

   The API key needs the Admin role so that it can create signing
   certificates and profiles. Secrets cannot be copied from another
   repository; they have to be entered again here.

## Running it

Actions, "Signed build for TestFlight", Run workflow.

- First run: untick "Send the build to TestFlight". The workflow then keeps the
  signed `.ipa` for three days and prints whether each part (app, filter,
  widgets) still has its shared-space entitlement after signing. All three
  lines must say "shared space present". If one does not, the filter rules and
  widgets will not work on the phone; fix the identifiers in step 1 first.
- Second run: leave it ticked. The build appears in App Store Connect,
  TestFlight, after Apple has processed it.

The build number is the workflow's run number, so each run is newer than the
last.

## Before inviting testers

Carry out DEVICE_TESTING.md on your own iPhone and write the results into
TEST_RESULTS.md.
