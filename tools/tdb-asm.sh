#!/bin/sh
# Assemble the TDB body at 0200h (HIGH=0) or 0300h (HIGH=1) into build/tdb.
set -e
cd "$(dirname "$0")/.."
mkdir -p build/tdb
rm -f build/tdb/*.ASM
cp tdb/*.ASM build/tdb/
cd build/tdb
node ../atom-pinned/bin/atom.mjs -DHIGH=$1 TDB.ASM b$1.bin b$1.lst b$1.sym
