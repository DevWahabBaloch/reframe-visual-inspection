#!/usr/bin/env bash
# Unsigned iOS compile using a project-local DerivedData folder, so it does not
# depend on the machine's global Xcode cache location.
set -euo pipefail
cd "$(dirname "$0")/../packages/reframe_camera/example"
export LANG=en_US.UTF-8
flutter build ios --release --config-only --no-codesign
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build/dd" \
  CODE_SIGNING_ALLOWED=NO -quiet build
