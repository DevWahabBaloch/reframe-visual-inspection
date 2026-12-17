#!/usr/bin/env bash
# Downloads OpenCV from the official GitHub releases into third_party/ (not committed).
#   ios   framework used by the iOS plugin
#   host  source, built for the C++ tests with only the modules we use
# Android gets OpenCV from Maven Central through Gradle.
set -euo pipefail
cd "$(dirname "$0")/.."
version=4.14.0
base=https://github.com/opencv/opencv
dest=third_party/opencv
mkdir -p "$dest"

fetch() { # url file
  [[ -f "$dest/$2" ]] || curl -fL --retry 3 -o "$dest/$2" "$1"
  local sum="scripts/opencv_checksums.txt"
  if grep -q " $2\$" "$sum" 2>/dev/null; then
    (cd "$dest" && grep " $2\$" "../../$sum" | shasum -a 256 -c -)
  else
    (cd "$dest" && shasum -a 256 "$2") >> "$sum"
  fi
}

case "${1:-}" in
  ios)
    fetch "$base/releases/download/$version/opencv-$version-ios-framework.zip" "ios-$version.zip"
    frameworks=packages/reframe_camera_ios/ios/Frameworks
    mkdir -p "$frameworks"
    unzip -q -o "$dest/ios-$version.zip" -d "$frameworks"
    ;;
  host)
    fetch "$base/archive/refs/tags/$version.tar.gz" "src-$version.tar.gz"
    [[ -d "$dest/opencv-$version" ]] || tar -xzf "$dest/src-$version.tar.gz" -C "$dest"
    cmake=$(command -v cmake || ls -d "$HOME"/Library/Android/sdk/cmake/*/bin/cmake | tail -1)
    "$cmake" -S "$dest/opencv-$version" -B "$dest/build-host" \
      -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PWD/$dest/host" \
      -DBUILD_LIST=core,imgproc,features2d,flann,calib3d -DBUILD_SHARED_LIBS=OFF \
      -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_opencv_apps=OFF \
      -DWITH_OPENCL=OFF -DWITH_FFMPEG=OFF -DWITH_ITT=OFF -DWITH_IPP=OFF -DWITH_LAPACK=OFF \
      > "$dest/configure.log"
    "$cmake" --build "$dest/build-host" --parallel 8 --target install > "$dest/build.log"
    rm -rf "${dest:?}/build-host"
    ;;
  *) echo "usage: $0 ios|host"; exit 1 ;;
esac
