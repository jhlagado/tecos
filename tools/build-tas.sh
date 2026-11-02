#!/bin/sh
# Assemble TAS.COM from src/tas with desktop Atom at the pin, then check the
# fixed point: TAS.COM, run on plain CP/M, assembles its own source to itself.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
mkdir -p build/tas
cd src/tas
node "$ROOT/build/atom-pinned/bin/atom.mjs" -t cpm22 TAS.ASM "$ROOT/build/tas/TAS.COM" "$ROOT/build/tas/TAS.LST" "$ROOT/build/tas/TAS.SYM"
cd "$ROOT"
node tools/tas-self.mjs
mkdir -p dist
cp build/tas/TAS.COM dist/TAS.COM
