# Computer vision

Each analysed frame is box-averaged to about 320 px wide, then measured:
sharpness = variance of the 4-neighbour Laplacian; mean luma; fraction of clipped shadows and
highlights; contrast = standard deviation; frame difference = mean absolute change.

Thresholds live in `QualityThresholds`. They are **uncalibrated**: sharpness depends heavily
on the scene (a plain white door scores low even when in focus). There is no post-capture
quality check on the full-resolution photo yet.

## Planned (phase 4 and 5)
Features (ORB and AKAZE to be compared), ratio test, RANSAC, similarity or homography with
rejection when confidence is low. A single homography will not model a 3-D car across large
viewpoint changes, so parallax must be detected and reported.
