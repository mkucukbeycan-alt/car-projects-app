#!/bin/sh
# Test-only (BA-V5): builds the diecast harness page from a read-only clone
# of diecast-inventory-app. The clone is not changed except for the copied
# harness file under integration_test/ (never committed there).
# Usage: tool/emulator/diecast/build.sh <diecast clone> <firebase npm package dir> <out dir>
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
CLONE="$1"; PKG="$2"; OUT="$3"
mkdir -p "$CLONE/integration_test"
cp "$HERE/emulator_main.dart" "$CLONE/integration_test/emulator_main.dart"
cd "$CLONE" && flutter pub get >/dev/null && sh "$HERE/../build_site.sh" "$PKG" "$OUT"
