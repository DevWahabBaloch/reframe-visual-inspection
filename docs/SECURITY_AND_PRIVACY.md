# Security and privacy (draft, needs legal review)

## What the app stores
- Baseline photos, inspection photos, change tints, notes, findings and PDF reports, in the
  app's private storage. A SQLite database in the same place.
- A signing key (Ed25519 seed) in the iOS Keychain (this device only, after first unlock) or
  the Android keystore-backed secure storage.
- Nothing is sent anywhere. There is no account, server, analytics or crash reporting. The only
  outbound path is the share sheet, which the user starts for a report.

## Threat model
| Threat | What the app does | What remains |
| --- | --- | --- |
| Photo or record edited after the inspection | SHA-256 per photo, signed manifest; the detail screen and report show whether it still verifies | Anyone with the phone can create a new, valid inspection |
| Edited PDF | The PDF prints the manifest hash and signature so a copy can be compared with the phone | PDFs themselves are not signed |
| Wrong clock | Times are stored and shown | Not protected: the clock is the phone's |
| Lost or stolen phone | Files are in app-private storage under the OS lock screen | No app-level lock, no remote wipe |
| Another app reads the files | OS sandbox | Rooted/jailbroken devices |
| Camera misuse | The camera runs only on the capture screen | - |
| Wrong comparison results | Every suggestion needs a person's decision; reports say so | Missed damage is not detectable by the app |
| Malformed images | Decoding is done by the platform; native code checks sizes before use; C++ tests run with ASan/UBSan | No fuzzing |

## Not done
- Independent security review; penetration test.
- App-level lock (biometrics/PIN); encrypted database.
- Time-stamping by a trusted authority; hardware-backed attestation of the key.
- Data export of everything at once (individual reports can be shared).

## Draft privacy notice (for the owner and a lawyer to finish)
"Reframe stores the photos, notes and reports you create only on your phone. It has no account
and does not send data to us or anyone else. The camera is used only while you take photos.
When you share a report, the PDF goes where you send it, and its handling is then up to the
recipient. Deleting the app, or using Settings > Delete all data, removes everything the app
stored. Photos can show people and number plates; you are responsible for having the right to
photograph and share them."

Store forms (App Store privacy "nutrition label", Google Play data safety) can truthfully say
"no data collected" for this build. Re-check whenever any network feature is added.
