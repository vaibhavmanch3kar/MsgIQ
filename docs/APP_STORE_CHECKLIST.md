# App Store checklist

Nothing here has been submitted. Tick items only when done.

## Build

- [ ] CI green on the commit being released (TEST_RESULTS.md)
- [ ] DEVICE_TESTING.md carried out on a real iPhone
- [ ] Version and build number set
- [ ] App icon 1024 px, no transparency (present in the asset catalog)
- [ ] Privacy manifests in the app, filter and widgets (present)
- [ ] `ITSAppUsesNonExemptEncryption` is `false`. MsgIQ uses AES-GCM from
      Apple's CryptoKit for the user's own backup file. Confirm with Apple's
      export-compliance questions that this counts as exempt before relying on it.

## App Store Connect

- [ ] App record for `com.nirvaish.msgiq`; check the name is free
- [ ] Subtitle: Smart Messages. Simplified Life.
- [ ] Category: Productivity (second: Utilities)
- [ ] Privacy label: Data Not Collected
- [ ] Privacy policy URL (required; not written yet)
- [ ] Support URL
- [ ] Screenshots for 6.9" and 6.5" iPhones, made from the made-up sample data only
- [ ] Age rating questionnaire

## Review notes to give Apple

- The app has an SMS filter extension (IdentityLookup). It classifies on the
  device, has no network URL and stores nothing.
- The app does not read Apple Messages. Users add messages by paste, file or
  Shortcuts.
- Sending uses `MFMessageComposeViewController`.
- "Add 300 made-up messages" in Settings gives the reviewer data to look at.
- Finance figures are estimates from SMS text and are labelled so.

## Wording rules for the listing

- Do not say MsgIQ replaces Messages, reads your SMS automatically, or blocks
  fraud. Say it sorts unknown senders through an SMS filter, organises
  messages you add, and warns about scam signs.
- Do not mention other companies' apps or use their names or artwork.
- Gujarati, Tamil and Telugu menus need a native speaker's review before they
  are advertised.

## Legal checks still open

- [ ] Trademark search for "MsgIQ"
- [ ] Privacy policy and terms
- [ ] India: confirm nothing in the Finance wording amounts to financial advice
