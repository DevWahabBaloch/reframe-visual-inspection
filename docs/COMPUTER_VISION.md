# Computer vision

Each analysed frame is box-averaged to about 320 px wide, then measured:
sharpness = variance of the 4-neighbour Laplacian; mean luma; fraction of clipped shadows and
highlights; contrast = standard deviation; frame difference = mean absolute change.

Thresholds live in `QualityThresholds`. They are **uncalibrated**: sharpness depends heavily
on the scene (a plain white door scores low even when in focus). There is no post-capture
quality check on the full-resolution photo yet.

## Plant growth
`reframe_growth.cpp`: aligns the new photo to the reference (ORB, RANSAC similarity), masks
green material in both (excess green, Otsu threshold with a floor), compares areas inside the
region both photos cover, and can draw a change picture (green: new, red: lost). Synthetic
tests only: grown leaves read about +96 % against a true value from the same scene, dimmer
light reads about 0 %, other places and plant-free scenes are refused. Real leaves, shadows,
soil and flowers are untested. It measures coverage, not height or health.

## Alignment
`reframe_align.cpp`: ORB (700 features, images scaled to 480 px on the long side), ratio test,
RANSAC similarity transform (shift, scale, in-plane rotation). Results are rejected below 18
inliers or a 35 % inlier ratio. Runs on every second analysed frame. `GuidanceEngine` (Dart)
smooths readings and shows one instruction, with hysteresis. Auto capture requires "aligned".

Host tests on **synthetic** scenes: known transforms recovered, 0 of 300 unrelated scenes
accepted. All thresholds are uncalibrated and nothing has been measured on real subjects.

Limits: a similarity transform does not model perspective, so there is no guidance for
walking around an object, and large viewpoint changes on 3-D subjects will be rejected or
misread. Rear camera and portrait only. AKAZE and homography have not been compared.
