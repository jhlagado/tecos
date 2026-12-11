#!/bin/sh
# Assemble TAS.COM from tas/src with TAS itself: dist/TAS.COM run on the host
# by tools/tas.mjs. Then check the fixed point: the new TAS.COM, run on plain
# CP/M, assembles its own source to itself. Then the COM must be the one
# build.json records: after a change to the source, tools/build-tas.sh
# --record writes the new figures.
set -e
cd "$(dirname "$0")/.."
RECORD=
for a in "$@"; do
  case "$a" in
    --record) RECORD=--record ;;
    *) echo "usage: tools/build-tas.sh [--record]" >&2; exit 64 ;;
  esac
done
node tools/house.mjs tas/src/*.asm
node tools/msgs.mjs --check
mkdir -p build/tas dist
node tools/tas.mjs tas/src tas.asm TAS.COM --to build/tas
node tools/dbg-sym.mjs build/tas/TAS.TBG build/tas/TAS.SYM
node tools/tas-self.mjs
cp build/tas/TAS.COM dist/TAS.COM
node tools/check-build.mjs TAS $RECORD
