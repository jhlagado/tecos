#!/bin/sh
# Assemble TED.COM: Edit at the commit build.json pins, on upstream/edit's branch
# thorium, with ted/ laid over it. ted/ holds every file TED changes or adds, so the
# clone itself needs no remote. Edit's own tests then run from upstream/edit.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
COMMIT=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("build.json", "utf8")).edit.commit)')
git -C upstream/edit checkout -q thorium
git -C upstream/edit reset -q --hard "$COMMIT"
git -C upstream/edit clean -fdq src test tools
cp -R ted/. upstream/edit/
# TEC-OS's abi.inc names every address and service number TED uses. TECOS_ABI
# builds against another, such as a TEC-OS whose table has moved.
if [ -n "$TECOS_ABI" ]; then cp "$TECOS_ABI" upstream/edit/src/abi.inc; fi
mkdir -p build/ted dist
cd upstream/edit/src
node "$ROOT/build/atom-pinned/bin/atom.mjs" editor.asm "$ROOT/build/ted/TED.COM" "$ROOT/build/ted/ted.lst" "$ROOT/build/ted/ted.sym"
cd "$ROOT"
node tools/source-check.mjs ted/src/editor-project.asm ted/src/editor-data.asm ted/src/editor-start*.asm
cp build/ted/TED.COM dist/TED.COM
node tools/check-build.mjs TED "$@"
