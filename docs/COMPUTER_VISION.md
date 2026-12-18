# Computer vision

Each analysed frame is box-averaged to about 320 px wide, then measured:
sharpness = variance of the 4-neighbour Laplacian; mean luma; fraction of clipped shadows and
highlights; contrast = standard deviation; frame difference = mean absolute change.

Thresholds live in `QualityThresholds`. They are **uncalibrated**: sharpness depends heavily
on the scene (a plain white door scores low even when in focus). There is no post-capture
quality check on the full-resolution photo yet.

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

## Change detection
`reframe_change.cpp`: aligns the new photo to the reference (ORB on contrast-normalised
images; homography if it has clearly more support than a similarity), then compares the two
in Lab. Lightness is compared after removing its slow variation, so exposure changes, soft
shadows and gradients do not count; colour is compared after matching each photo's average.
The threshold comes from each photo pair's own noise (median plus 6 MAD, with a floor). Small
regions are dropped and the rest are returned as boxes plus a tinted overlay. Suggestions only.

Host tests on **synthetic** images: an added mark is found within 6 % of its position, also
with the second photo a little off; a +35 brightness change and a 45 % shadow gradient give 0 %
change; an unrelated scene is refused. On iPhone 16 Pro Max: 72-110 ms per pair.

Limits: reflections, wet surfaces, dirt, moving shadows and parts that differ in 3-D (doors,
mirrors, people) will be marked. Real damage with low contrast can be missed. Thresholds are
uncalibrated against real vehicle photos. The first regions are boxes, not damage classes.
