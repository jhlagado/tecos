#!/bin/sh
# Assemble TED.COM: Edit at the commit build.json pins, on upstream/edit's branch
# thorium, with ted/ laid over it. ted/ holds every file TED changes or adds, so the
# clone itself needs no remote. Edit's own tests then run from upstream/edit.
# dist/TAS.COM assembles it on the host, by tools/tas.mjs, with no desktop Atom;
# ted.sym, the addresses by name, comes from its debug file.
#
# --atom also assembles it with desktop Atom at the pin, into build/atom-ref/ted
# with its listing, and fails if a byte or a symbol differs. It needs
# tools/prepare-atom.sh first.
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
COMMIT=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("build.json", "utf8")).edit.commit)')
git -C upstream/edit checkout -q thorium
git -C upstream/edit reset -q --hard "$COMMIT"
git -C upstream/edit clean -fdq src test tools
cp -R ted/. upstream/edit/
# TEC-OS's abi.inc names every address and service number TED uses. TECOS_ABI
# builds against another, such as a TEC-OS whose table has moved.
if [ -n "$TECOS_ABI" ]; then cp "$TECOS_ABI" upstream/edit/src/abi.inc; fi
rm -rf build/ted
mkdir -p build/ted dist
node tools/tas.mjs upstream/edit/src editor.asm TED.COM --to build/ted
node tools/dbg-sym.mjs build/ted/TED.DBG build/ted/ted.sym
if [ -n "$ATOM" ]; then
  mkdir -p build/atom-ref/ted
  (cd upstream/edit/src && node "$ROOT/build/atom-pinned/bin/atom.mjs" editor.asm "$ROOT/build/atom-ref/ted/TED.COM" "$ROOT/build/atom-ref/ted/ted.lst" "$ROOT/build/atom-ref/ted/ted.sym")
  cmp build/ted/TED.COM build/atom-ref/ted/TED.COM
  tr -d '\r\032' < build/atom-ref/ted/ted.sym | awk NF | sort > build/atom-ref/ted/atom.sorted
  sort build/ted/ted.sym | cmp - build/atom-ref/ted/atom.sorted
  echo "TED.COM and ted.sym: desktop Atom's are the same"
fi
node tools/source-check.mjs ted/src/editor-project.asm ted/src/editor-data.asm ted/src/editor-start*.asm
cp build/ted/TED.COM dist/TED.COM
node tools/check-build.mjs TED $RECORD
