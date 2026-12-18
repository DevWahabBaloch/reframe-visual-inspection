# Product requirements (summary)

**User:** small vehicle rental operators, inspectors, car-share and small fleet operators.
**Problem:** comparable before/after evidence of a vehicle's condition.
**Core flow:** baseline photos per viewpoint → guided follow-up → aligned comparison →
human review of suggested changes → PDF report.
**Rules:** works offline; detections are suggestions only; no liability decisions; originals
are never modified; nothing uploads silently.

## Implemented in `apps/reframe_inspect`
Assets with named views; one baseline photo per view; inspections (check-out, check-in,
routine, incident) that photograph each view lined up with its baseline; suggested changes the
inspector confirms or dismisses, plus manual marks and notes; signing; a PDF report; offline
storage; onboarding, settings, delete-all. Not implemented: accounts, sync, subscriptions.

## Acceptance criteria for the alignment milestone
1. Synthetic pairs with rotation ≤10°, scale 0.9–1.1 and shift ≤10% align with mean corner
   error < 2% of image width.
2. Unrelated image pairs are rejected in ≥99% of the fixture set.
3. Guidance never shows two conflicting directions and does not flicker between frames.
4. On a mid-range phone, alignment runs at ≥5 Hz with the preview unaffected (to be measured).
