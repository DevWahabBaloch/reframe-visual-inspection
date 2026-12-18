#!/usr/bin/env bash
# Format, analyse and test everything that runs without a device.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/sync_native.sh --check
./scripts/test_native.sh
for p in packages/*/ apps/*/; do
  echo "== $p"
  (cd "$p"
   flutter pub get >/dev/null
   find . -name '*.dart' -not -name '*.g.dart' -not -path '*/.dart_tool/*' \
     -not -path '*/build/*' -not -path '*/ephemeral/*' \
     -exec dart format --output=none --set-exit-if-changed {} +
   flutter analyze
   if ls test/*_test.dart >/dev/null 2>&1; then flutter test; fi)
done
