#!/usr/bin/env bash
# native/computer_vision is the single source of truth. Each plugin needs its own
# copy to be publishable. `--check` fails when a copy is stale.
set -euo pipefail
cd "$(dirname "$0")/.."
src=native/computer_vision
for dest in packages/reframe_camera_android/android/src/main/cpp/core \
            packages/reframe_camera_ios/ios/Classes/core; do
  if [[ "${1:-}" == "--check" ]]; then
    diff -r <(cd "$src" && cat include/* src/*) <(cd "$dest" && cat *.h *.cpp) >/dev/null \
      || { echo "stale: $dest (run scripts/sync_native.sh)"; exit 1; }
  else
    mkdir -p "$dest"
    cp "$src"/include/*.h "$src"/src/*.cpp "$dest"/
  fi
done
