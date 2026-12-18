# Product requirements (summary)

**Subject:** anything photographed repeatedly from the same place: equipment, rooms, vehicles,
building sites, shelves, displays, a plant. The product does not assume a subject; nothing in
the camera, alignment or comparison code is specific to one. Subject-specific features (for
example damage labels) would be optional add-ons, not the core.
**User:** anyone who needs to show what changed between two visits: inspectors, property and
facility managers, rental and fleet operators, site supervisors, hobbyists. The first paying
group is not chosen yet (see `research/product_validation.md`).
**Problem:** comparable before/after evidence of a subject's condition.
**Core flow:** baseline photos per viewpoint → guided follow-up → aligned comparison →
human review of suggested changes → PDF report.
**Rules:** works offline; detections are suggestions only; no liability decisions; originals
are never modified; nothing uploads silently.

## Acceptance criteria for the next milestone (alignment)
1. Synthetic pairs with rotation ≤10°, scale 0.9–1.1 and shift ≤10% align with mean corner
   error < 2% of image width.
2. Unrelated image pairs are rejected in ≥99% of the fixture set.
3. Guidance never shows two conflicting directions and does not flicker between frames.
4. On a mid-range phone, alignment runs at ≥5 Hz with the preview unaffected (to be measured).
