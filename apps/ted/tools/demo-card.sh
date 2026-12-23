#!/bin/sh
# A card for the TED and TAS loop on Tecos: a scratch copy of Tecos at its
# latest commit, built and its media made with its own tools, then TED.COM and
# a small project put on the starter card. Nothing in the Tecos checkout is
# changed: the copy comes from its git objects.
#
#   tools/demo-card.sh        makes build/demo/card.img and prints its SHA-256
#
# TECOS names the Tecos checkout, ~/projects/tecos by default (or the
# older ~/projects/tec-os when only that exists), and
# TECOS_COMMIT a commit or branch in it, its HEAD by default. PROJECT_DRIVE puts
# the project on another drive, B for a loop run logged on to B:, with the
# tools on A: alone. The starter card's pinned TAS.COM and TED.COM are taken
# from the Thorium commits Tecos's test/inputs.json names, then this tree's
# TED.COM goes over them.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
if [ -z "$TECOS" ]; then
  TECOS=$HOME/projects/tecos
  [ -d "$TECOS" ] || TECOS=$HOME/projects/tec-os
fi
COMMIT=$(git -C "$TECOS" rev-parse "${TECOS_COMMIT:-HEAD}")
DRIVE=${PROJECT_DRIVE:-A}
OUT="$ROOT/build/demo"
rm -rf "$OUT/tec-os"
mkdir -p "$OUT/tec-os"
git -C "$TECOS" archive "$COMMIT" | tar -x -C "$OUT/tec-os"
ln -s "$TECOS/node_modules" "$OUT/tec-os/node_modules"
cd "$OUT/tec-os"
npm run build >/dev/null
# The pinned starter files, from the Thorium commits Tecos names for them.
mkdir -p "$OUT/pins"
for name in TAS TED; do
  at=$(node -e "const i=require('./test/inputs.json').inputs['$name.COM'];console.log(i?(/thorium (\w+),/.exec(i.source)||[])[1]||'':'')")
  if [ -z "$at" ]; then cp "$ROOT/dist/$name.COM" "$OUT/pins/$name.COM"
  elif ! git -C "$ROOT" show "$at:dist/$name.COM" > "$OUT/pins/$name.COM" 2>/dev/null; then
    # A pin from before dist/ was committed: built from its own source by tools/tas.mjs, cut to the pin's length.
    rm -rf "$OUT/pins/src" && mkdir -p "$OUT/pins/src"
    git -C "$ROOT" archive "$at" src/tas | tar -x -C "$OUT/pins/src"
    node "$ROOT/tools/tas.mjs" "$OUT/pins/src/src/tas" TAS.ASM TAS.COM --to "$OUT/pins" >/dev/null 2>&1
    len=$(node -e "console.log(require('./test/inputs.json').inputs['$name.COM'].bytes)")
    head -c "$len" "$OUT/pins/TAS.COM" > "$OUT/pins/$name.cut" && mv "$OUT/pins/$name.cut" "$OUT/pins/$name.COM"
  fi
done
TAS_COM="$OUT/pins/TAS.COM" TED_COM="$OUT/pins/TED.COM" npm run media >/dev/null
cp dist/starter.img "$OUT/card.img"
node tools/tecvol.mjs era "$OUT/card.img" A TED.COM >/dev/null 2>&1 || true
node tools/tecvol.mjs put "$OUT/card.img" A "$ROOT/dist/TED.COM" >/dev/null
for f in "$ROOT/demo/project/hello.asm" "$ROOT/demo/project/msg.asm" "$ROOT/demo/project/thor.prj"; do
  node tools/tecvol.mjs put "$OUT/card.img" "$DRIVE" "$f" --text >/dev/null
done
node tools/tecvol.mjs dir "$OUT/card.img" A
[ "$DRIVE" = A ] || node tools/tecvol.mjs dir "$OUT/card.img" "$DRIVE"
echo "Tecos $COMMIT"
shasum -a 256 "$OUT/card.img"
