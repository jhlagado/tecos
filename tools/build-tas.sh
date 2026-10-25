#!/bin/sh
# Assemble TAS.COM from Thorium's clone of Atom with desktop Atom at the pin.
set -e
cd "$(dirname "$0")/.."
mkdir -p build/tas
node build/atom-pinned/bin/atom.mjs -t cpm22 upstream/atom/src/z80/cpm22.asm build/tas/TAS.COM build/tas/tas.lst build/tas/tas.sym
