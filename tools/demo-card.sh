#!/bin/sh
# A card for the TED and TAS loop on TEC-OS: a scratch copy of TEC-OS at its
# latest commit, built and its media made with its own tools, then TED.COM and
# a small project put on the starter card. Nothing in the TEC-OS checkout is
# changed: the copy comes from its git objects.
#
#   tools/demo-card.sh        makes build/demo/card.img and prints its SHA-256
#
# TECOS names the TEC-OS checkout, ~/projects/tec-os by default.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
TECOS=${TECOS:-$HOME/projects/tec-os}
COMMIT=$(git -C "$TECOS" rev-parse HEAD)
OUT="$ROOT/build/demo"
rm -rf "$OUT/tec-os"
mkdir -p "$OUT/tec-os"
git -C "$TECOS" archive "$COMMIT" | tar -x -C "$OUT/tec-os"
ln -s "$TECOS/node_modules" "$OUT/tec-os/node_modules"
cd "$OUT/tec-os"
npm run build >/dev/null
TAS_COM="$ROOT/dist/TAS.COM" npm run media >/dev/null
cp dist/starter.img "$OUT/card.img"
for f in "$ROOT/dist/TED.COM" "$ROOT/demo/project/HELLO.ASM" "$ROOT/demo/project/MSG.ASM" "$ROOT/demo/project/THOR.PRJ"; do
  case "$f" in *.COM) T="";; *) T="--text";; esac
  node tools/tecvol.mjs put "$OUT/card.img" A "$f" $T >/dev/null
done
node tools/tecvol.mjs dir "$OUT/card.img" A
echo "TEC-OS $COMMIT"
shasum -a 256 "$OUT/card.img"
