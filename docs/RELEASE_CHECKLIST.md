# Release checklist

Legend: **Done** was run and passed as described. **Mine** I can do. **Owner** only you can do.

## Built and tested
| Item | State |
| --- | --- |
| Camera SDK on Android and iOS | Done; capture verified on Pixel 8 and iPhone 16 Pro Max |
| Alignment and guidance | Partly: Pixel 8 passes; iPhone passed 10/10 once, then 4/10 and 6/10 on reruns with an unsteady prop; unresolved |
| Change detection | Done on synthetic images and iPhone; no real photos |
| Inspection app: assets, baselines, inspections, review, signing, report, settings, onboarding | Done; 18 app tests; pipeline verified on iPhone with drawn images |
| Evidence: hashing, signing, tamper detection | Done; verified on iPhone |
| Release builds | iOS release builds and runs on the iPhone; Android release APK builds (arm64 48 MB); Android not run on a phone |

## Before anyone relies on it (Owner, with my help)
1. **Real-vehicle trial.** Baseline and re-inspect at least 3 different vehicles, in daylight and
   shade, hours apart; record false alarms and misses. Tune thresholds from that. Nothing in
   the comparison is calibrated until this is done.
2. **Phones.** Repeat on at least 4 Android makes and 4 iPhones. Fix the iPhone alignment
   flakiness first (steady the phone and rerun `integration_test/alignment_device_test.dart`).
3. **Android run.** Reconnect the Pixel and run the app and `integration_test/device_test.dart`.

## Accounts and money (Owner only)
- Product name and trademark check (the code uses "Reframe" as a working title).
- Apple Developer Program (paid) and Google Play developer account (paid).
- Final bundle ids (currently `dev.reframe.reframeInspect`), app icon and store screenshots.
- Release signing keys: create, back up, never commit.
- Privacy policy and terms: finish the draft in SECURITY_AND_PRIVACY.md with a lawyer; host the
  policy at a public URL; support email address.
- Pricing and any subscription (nothing is built; offline use is free of servers).
- GitHub (or other) remote, public/private choice, and permission to publish.
- Store submission and review responses.

## Mine, once you decide
- Move CI to a remote and make it green (workflow exists, never run).
- App icon and launch screen from your artwork; screenshots.
- Translations once you pick languages; PDF font for non-Latin names.
- Accounts/sync/subscriptions if you want them (needs a backend and your approval for paid hosting).
- App-level lock, encrypted database, crash reporting (opt-in) if you want them.
