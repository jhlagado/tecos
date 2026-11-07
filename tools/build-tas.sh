#!/bin/sh
# Assemble TAS.COM from tas/src with TAS itself: dist/TAS.COM run on the host
# by tools/tas.mjs, with no desktop Atom. Then check the fixed point: the new
# TAS.COM, run on plain CP/M, assembles its own source to itself. Then the COM
# must be the one build.json records: after a change to the source,
# tools/build-tas.sh --record writes the new figures.
#
# --atom also assembles the source with desktop Atom at the pin, into
# build/atom-ref/tas with its listing and symbols, the references T7's gates read,
# and fails if a byte differs. It needs tools/prepare-atom.sh first.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
ATOM=
RECORD=
for a in "$@"; do
  case "$a" in
    --atom) ATOM=1 ;;
    --record) RECORD=--record ;;
    *) echo "usage: tools/build-tas.sh [--atom] [--record]" >&2; exit 64 ;;
  esac
done
node tools/fmtcheck.mjs tools/fmtdata/tas.dat
mkdir -p build/tas dist
node tools/tas.mjs tas/src tas.asm TAS.COM --to build/tas
node tools/dbg-sym.mjs build/tas/TAS.DBG build/tas/TAS.SYM
if [ -n "$ATOM" ]; then
  mkdir -p build/atom-ref/tas
  (cd tas/src && node "$ROOT/build/atom-pinned/bin/atom.mjs" -t cpm22 tas.asm "$ROOT/build/atom-ref/tas/TAS.COM" "$ROOT/build/atom-ref/tas/TAS.LST" "$ROOT/build/atom-ref/tas/TAS.SYM")
  cmp build/tas/TAS.COM build/atom-ref/tas/TAS.COM
  echo "TAS.COM: desktop Atom's bytes are the same"
fi
node tools/tas-self.mjs
cp build/tas/TAS.COM dist/TAS.COM
node tools/check-build.mjs TAS $RECORD
