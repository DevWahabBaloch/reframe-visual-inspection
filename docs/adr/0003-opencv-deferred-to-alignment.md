# 0003. No OpenCV until alignment
**Decision.** Frame metrics are plain C++. OpenCV arrives with feature matching (phase 4).
**Why.** Laplacian variance and histograms do not justify the binary size.
**Open.** Android can use `org.opencv:opencv` from Maven. iOS needs a framework: the official
release download or a source build. To be chosen.

## Update, 2026-12-17: OpenCV 4.14.0 added with alignment
- Android: `org.opencv:opencv:4.14.0` from Maven Central (prefab). Uses its C++ runtime.
- iOS: the official release framework, fetched by `scripts/fetch_opencv.sh ios`, not committed.
- Host tests: built from the release source with core, imgproc, features2d, flann, calib3d.
- Checksums in `scripts/opencv_checksums.txt` were recorded at first download, so they
  detect later changes but are not an independent verification of the first one.
- Cost: `libopencv_java4.so` is about 25 MB for arm64. A trimmed build is a follow-up.
