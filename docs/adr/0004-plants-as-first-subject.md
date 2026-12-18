# 0004. Plants as the first subject (2026-12-18)
**Decision.** The product pivots from vehicle inspection to tracking plant growth over time.
The camera SDK is unchanged. Change detection becomes growth measurement.

**Why.** The owner has plants to test with and no vehicle. Growth needs a simpler comparison
(green area) than damage detection.

**Consequences.**
- Leaves move and grow, so alignment relies on fixed things in frame (pot, shelf, wall). The
  guidance should tell users to include one.
- `reframe_growth.cpp` aligns two photos and compares excess-green area. Tested on synthetic
  plants only; not yet on real ones.
- The research in `docs/research/` and the PRD describe vehicle inspections and are out of date.
  They need rewriting before any plant positioning is used.
