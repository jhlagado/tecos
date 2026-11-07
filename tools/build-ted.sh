#!/bin/sh
# Build the local, self-contained TED source using committed TAS; --atom also
# compares the separately pinned desktop compiler. Upstream Edit is provenance,
# never reset, cleaned or overlaid by this build. Fresh source stages are retained.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
ATOM=
RECORD=
for a in "$@"; do
  case "$a" in
    --atom) ATOM=1 ;;
    --record) RECORD=--record ;;
    *) echo "usage: tools/build-ted.sh [--atom] [--record]" >&2; exit 64 ;;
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
if [ -n "$ATOM" ]; then
  mkdir -p build/atom-ref/ted
  (cd "$STAGE" && node "$ROOT/build/atom-pinned/bin/atom.mjs" ted.asm "$ROOT/build/atom-ref/ted/TED.COM" "$ROOT/build/atom-ref/ted/ted.lst" "$ROOT/build/atom-ref/ted/ted.sym")
  cmp build/ted/TED.COM build/atom-ref/ted/TED.COM
  tr -d '\r\032' < build/atom-ref/ted/ted.sym | awk NF | sort > build/atom-ref/ted/atom.sorted
  sort build/ted/ted.sym | cmp - build/atom-ref/ted/atom.sorted
  echo "TED.COM and ted.sym: desktop Atom's are the same"
fi
cp build/ted/TED.COM dist/TED.COM
node tools/check-build.mjs TED $RECORD
echo "TED source stage retained: $STAGE"
