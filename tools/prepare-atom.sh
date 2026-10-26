#!/bin/sh
# Extract desktop Atom at the commit build.json pins from the Atom clone into
# build/atom-pinned, with the clone's installed dependencies: the assembler
# that builds TAS.COM and TDB.COM.
set -e
cd "$(dirname "$0")/.."
COMMIT=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("build.json", "utf8")).atom.commit)')
rm -rf build/atom-pinned
mkdir -p build/atom-pinned
git -C upstream/atom archive "$COMMIT" | tar -x -C build/atom-pinned
ln -s ../../upstream/atom/node_modules build/atom-pinned/node_modules
