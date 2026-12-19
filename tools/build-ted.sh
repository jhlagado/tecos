#!/bin/sh
# Build the local, self-contained TED source using committed TAS. Upstream Edit
# is provenance, never reset, cleaned or overlaid by this build. Fresh source
# stages are retained.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
RECORD=
NAME=TED
for a in "$@"; do
  case "$a" in
    --record) RECORD=--record ;;
    *) echo "usage: tools/build-ted.sh [--record]" >&2; exit 64 ;;
  esac
done
LOWER=$(echo "$NAME" | tr A-Z a-z)
# Current compact checker; its source/control qualification is still pending.
# A failed static check is not bypassed by the retained legacy tabbed checker.
node tools/fmtcheck.mjs tools/fmtdata/ted.dat
# Names (Origo MD-16) on every source the sweep has reached.
node tools/fmtnames.mjs tools/fmtdata/names.json
mkdir -p build dist
STAGE=$(mktemp -d "$ROOT/build/ted-src.XXXXXX")
cp ted/src/*.asm ted/src/*.inc "$STAGE/"
# Override only the private stage, never local or upstream ABI source.
if [ -n "${TECOS_ABI:-}" ]; then cp "$TECOS_ABI" "$STAGE/abi.inc"; fi
mkdir -p "build/$LOWER"
node tools/tas.mjs "$STAGE" "$LOWER.asm" "$NAME.COM" --to "build/$LOWER"
node tools/dbg-sym.mjs "build/$LOWER/$NAME.TBG" "build/$LOWER/$LOWER.sym"
cp "build/$LOWER/$NAME.COM" "dist/$NAME.COM"
# The map beside the image: the tests read the workspace from it.
cp "build/$LOWER/$LOWER.sym" "dist/$LOWER.sym"
node tools/check-build.mjs "$NAME" $RECORD
echo "$NAME source stage retained: $STAGE"
