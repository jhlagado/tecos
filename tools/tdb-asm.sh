#!/bin/sh
# Assemble the TDB body at 0200h plus HIGH pages into build/tdb: HIGH=0 for
# 0200h, 1 for 0300h, and the page of the loader's base for the check.
set -e
cd "$(dirname "$0")/.."
mkdir -p build/tdb
rm -f build/tdb/*.ASM
cp tdb/*.ASM build/tdb/
cd build/tdb
printf '    ORG  $%04X\n' $((0x200 + $1 * 256)) > BODYORG.ASM
node ../atom-pinned/bin/atom.mjs TDB.ASM b$1.bin b$1.lst b$1.sym
