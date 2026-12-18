# Plan to a production release (plants)

"Production ready" here means a signed app a stranger can install from a store, use for months
without losing photos, and get support for. Status as of 2026-12-18: the camera SDK is an
early prototype; everything below the SDK is not started.

## Definition of done
1. Capture and alignment verified on at least 8 phones (4 Android makes, 4 iPhones), in
   daylight, indoor light and dim light.
2. A real plant tracked for 4 weeks: alignment reaches "Aligned" on at least 9 of 10 visits,
   and growth readings agree with a manual measurement within an agreed tolerance.
3. No data loss: photos and measurements survive app updates, crashes and full storage.
4. Privacy policy, store listings, crash reporting and a support address are in place.
5. Release builds pass CI on every change, and a release can be rebuilt from a tag.

## Phases
| # | Work | Who | Status |
| --- | --- | --- | --- |
| A | Growth measurement in the C++ core | Claude | Done on synthetic images |
| B | Wire growth to Android and iOS; show a change picture | Claude | Done. Runs on iPhone 16 Pro Max (synthetic plants); Android builds, not run on a phone |
| C | Plant library, saved references, photo timeline (offline database) | Claude | Done in `apps/reframe_plants`. Database tested on iPhone; screens tested with a stand-in camera; not yet used with a real plant |
| D | Growth chart, notes, reminders, export (PDF, CSV) | Claude | Not started |
| E | Onboarding, accessibility, languages, icon, name | Claude + owner | Not started |
| F | Real-plant trial, threshold tuning, 8-phone test | Owner + Claude | Not started |
| G | Security and privacy review, policy text | Claude + a lawyer | Not started |
| H | CI running on a remote, release signing, store submission | Owner | Not started |
| I | Accounts, sync, subscriptions (only if wanted) | Owner decides | Not started |

## Only the owner can do
- Choose the product name and check it is free (trademark and store).
- Apple Developer Program (paid), Google Play developer account (one-off fee), and the
  accounts and keys they need. Claude does not create accounts or handle payments.
- Create the GitHub remote and approve any publishing (nothing is published today).
- Run the 4-week trial with real plants and several phones.
- Legal: privacy policy review, terms, and a patent search before selling.
- Decide pricing, and whether there are accounts and cloud at all.

## Risks, in order
1. Alignment on real plants over weeks has never been tried. If it fails, guidance must lean
   on a printed marker placed next to the plant.
2. Growth from green area ignores height, leaf angle and wilting. It measures coverage only.
3. Thresholds are uncalibrated guesses.
4. Android device variety is large; two phones were tested.
5. OpenCV adds about 25 MB per Android architecture.
