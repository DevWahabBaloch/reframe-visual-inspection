# 0002. One C++ core, synced into each plugin
**Decision.** `native/computer_vision` is the source; `scripts/sync_native.sh` copies it into
each plugin and `--check` fails CI on drift.
**Why.** Identical numbers on both platforms, host-testable, and each plugin stays
self-contained for publishing (CocoaPods cannot reference files outside the pod).
