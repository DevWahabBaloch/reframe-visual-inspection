#!/usr/bin/env bash
# Builds and runs the C++ core tests on the host with sanitizers.
set -euo pipefail
cd "$(dirname "$0")/.."
cv="$PWD/third_party/opencv/host"
[[ -d "$cv" ]] || { echo "OpenCV missing: run scripts/fetch_opencv.sh host"; exit 1; }
out=$(mktemp -d)
flags=(-std=c++17 -Wall -Wextra -Werror -fsanitize=address,undefined
       -Inative/computer_vision/include -isystem "$cv/include/opencv4")
libs=("$cv"/lib/libopencv_{calib3d,features2d,flann,imgproc,core}.a
      "$cv"/lib/opencv4/3rdparty/*.a -lz)
[[ "$(uname)" == Darwin ]] && libs+=(-framework Accelerate) || libs+=(-lpthread -ldl)
clang++ "${flags[@]}" native/computer_vision/src/reframe_metrics.cpp \
  native/computer_vision/test/metrics_test.cpp -o "$out/metrics_test"
"$out/metrics_test"
clang++ "${flags[@]}" native/computer_vision/src/reframe_align.cpp \
  native/computer_vision/test/align_test.cpp "${libs[@]}" -o "$out/align_test"
"$out/align_test"
clang++ "${flags[@]}" native/computer_vision/src/reframe_change.cpp \
  native/computer_vision/test/change_test.cpp "${libs[@]}" -o "$out/change_test"
"$out/change_test"
rm -rf "${out:?}"
