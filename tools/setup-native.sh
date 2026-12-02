#!/usr/bin/env bash
# Prepare the pinned native Tecos harness in WORK, ready for
# build-native.mjs and the qualify-*.mjs tools. PACKET is the reviewed
# Tecos output archive kept in Origo at
# studies/p3-tec-os/evidence/ks48-strict-successor-result/complete-output.tar.gz.
# Node 24.22.1 must be first on PATH: the generated runtime hashes in
# test/native-inputs.json were made with it.
#
#   tools/setup-native.sh WORK PACKET
#
# On success it prints the arguments the native tools take:
#   TECOS_ROOT=WORK/tecos-root PACKET_OUTPUT=WORK/packet/output
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "usage: tools/setup-native.sh WORK PACKET" >&2
  exit 2
fi

BAZC=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$1"
WORK=$(cd "$1" && pwd)
PACKET=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")

TECOS_COMMIT=962853f499f05faf281f6cdff1deca8959f58c2b
RUNTIME_COMMIT=3e535de64aad36f6d958d45e4d27c28e33658aac
# The style checker comes from a later Tecos commit than the harness:
# the one with checkNames, for Origo MD-16's Names, comments at
# column 21 for code past column 15, for MD-19, and private labels in
# the case rules of their kind, for MD-22.
STYLE_COMMIT=e2e46df68dff1494716d1c7debf54e3f2153e748
# Native builds use this TAS, from its own repository: the capacity
# change that lets BAZC hold more symbols.
TAS_COMMIT=9f3fa5c1a640fe43a82a2ea75711741f501c4fae
TAS_SHA256=570b76704691d59b86bbfc557a568457e3fcba91d03c04bf6b645cba8dc3be0d
PACKET_SHA256=52c8d0314ad6f1e160327eda9480a60928e07412ae6f2d4f5f20d37bff113494

node -e 'process.exit(process.version==="v24.22.1"?0:1)' || {
  echo "Node 24.22.1 required, found $(node --version)" >&2
  exit 1
}

node -e 'const c=require("crypto"),f=require("fs");process.exit(c.createHash("sha256").update(f.readFileSync(process.argv[1])).digest("hex")===process.argv[2]?0:1)' "$PACKET" "$PACKET_SHA256" || {
  echo "packet hash differs from the reviewed archive" >&2
  exit 1
}

fetch() {
  # fetch NAME COMMIT: a pinned checkout of jhlagado/NAME in WORK/NAME
  if [ ! -d "$WORK/$1/.git" ]; then
    git init -q "$WORK/$1"
    git -C "$WORK/$1" remote add origin "https://github.com/jhlagado/$1"
  fi
  git -C "$WORK/$1" fetch -q --depth=1 origin "$2"
  git -C "$WORK/$1" checkout -q --detach "$2"
  test "$(git -C "$WORK/$1" rev-parse HEAD)" = "$2"
}

fetch tec-os "$TECOS_COMMIT"
git -C "$WORK/tec-os" fetch -q --depth=1 origin "$STYLE_COMMIT"
fetch debug80-runtime "$RUNTIME_COMMIT"
fetch tas "$TAS_COMMIT"
node -e 'const c=require("crypto"),f=require("fs");process.exit(c.createHash("sha256").update(f.readFileSync(process.argv[1])).digest("hex")===process.argv[2]?0:1)' "$WORK/tas/dist/TAS.COM" "$TAS_SHA256" || {
  echo "TAS $TAS_COMMIT differs from its pin" >&2
  exit 1
}

rm -rf "$WORK/packet" "$WORK/tecos-root" "$WORK/runtime-src"
mkdir -p "$WORK/packet" "$WORK/tecos-root" "$WORK/runtime-src"
tar -xzf "$PACKET" -C "$WORK/packet" --no-same-owner --no-same-permissions

# Every packet artifact must match its manifest before use.
(cd "$WORK/packet/output" && node -e '
const fs=require("fs"),c=require("crypto");
const m=JSON.parse(fs.readFileSync("artifact-hashes.json"));
for(const[p,h]of Object.entries(m)){
 const d=c.createHash("sha256").update(fs.readFileSync("artifacts/"+p)).digest("hex");
 if(d!==h){console.error("artifact "+p+" differs");process.exit(1);}
}
console.log("packet artifacts verified: "+Object.keys(m).length);')

git -C "$WORK/tec-os" archive HEAD | tar -x -C "$WORK/tecos-root"
mkdir -p "$WORK/tecos-root/style"
git -C "$WORK/tec-os" archive "$STYLE_COMMIT" tools/lib/style.mjs tools/lib/style-compact.mjs |
  tar -x -C "$WORK/tecos-root/style"
cp -R "$WORK/packet/output/artifacts/build" "$WORK/packet/output/artifacts/dist" "$WORK/tecos-root/"

git -C "$WORK/debug80-runtime" archive HEAD src package.json LICENSE |
  tar -x -C "$WORK/runtime-src"
node "$BAZC/tools/prepare-debug80-study.mjs" "$WORK/runtime-src" "$WORK/runtime-src/dist" >/dev/null
mkdir -p "$WORK/tecos-root/node_modules/@jhlagado"
ln -sfn "$WORK/runtime-src" "$WORK/tecos-root/node_modules/@jhlagado/debug80-runtime"

# The qualification tools write proof programs here.
mkdir -p "$BAZC/build"

echo "TECOS_ROOT=$WORK/tecos-root"
echo "PACKET_OUTPUT=$WORK/packet/output"
