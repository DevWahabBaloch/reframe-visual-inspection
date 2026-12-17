#!/usr/bin/env bash
# Builds and runs the C++ core tests on the host with sanitizers.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
clang++ -std=c++17 -Wall -Wextra -Werror -fsanitize=address,undefined \
  -Inative/computer_vision/include native/computer_vision/src/*.cpp \
  native/computer_vision/test/metrics_test.cpp -o "$out/metrics_test"
"$out/metrics_test"
rm -rf "$out"
