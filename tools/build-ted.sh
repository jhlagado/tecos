#!/bin/sh
# Build the local, self-contained TED source using committed TAS. Upstream Edit
# is provenance, never reset, cleaned or overlaid by this build. Fresh source
# stages are retained.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
RECORD=
for a in "$@"; do
  case "$a" in
    --record) RECORD=--record ;;
    *) echo "usage: tools/build-ted.sh [--record]" >&2; exit 64 ;;
  esac
done
# Current compact checker; its source/control qualification is still pending.
# A failed static check is not bypassed by the retained legacy tabbed checker.
node tools/fmtcheck.mjs tools/fmtdata/ted.dat
mkdir -p build dist
STAGE=$(mktemp -d "$ROOT/build/ted-src.XXXXXX")
cp ted/src/*.asm ted/src/*.inc "$STAGE/"
# Override only the private stage, never local or upstream ABI source.
if [ -n "${TECOS_ABI:-}" ]; then cp "$TECOS_ABI" "$STAGE/abi.inc"; fi
mkdir -p build/ted
node tools/tas.mjs "$STAGE" ted.asm TED.COM --to build/ted
node tools/dbg-sym.mjs build/ted/TED.DBG build/ted/ted.sym
cp build/ted/TED.COM dist/TED.COM
node tools/check-build.mjs TED $RECORD
echo "TED source stage retained: $STAGE"
