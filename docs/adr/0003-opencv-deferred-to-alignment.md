# 0003. No OpenCV until alignment
**Decision.** Frame metrics are plain C++. OpenCV arrives with feature matching (phase 4).
**Why.** Laplacian variance and histograms do not justify the binary size.
**Open.** Android can use `org.opencv:opencv` from Maven. iOS needs a framework: the official
release download or a source build. To be chosen.
