import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { boot, starterOn, volume } from "./lib/fixtures.mjs";

function keys(m, text) {
  const mark = m.output.length;
  m.enqueueInput(text + "\r", "matrix");
  m.runUntilChecked(() => {
    m.pumpInput();
    return !m.pending?.length && ((m.waitingForInput() && m.text().endsWith("? ")) || m.ready());
  }, 500_000_000, text);
  return m.text(mark);
}

function launch(image) {
  const m = boot(image, { tms: true, matrix: true, width: 80 });
  assert.match(keys(m, "caverns"), /DREAMCARDS presents/i);
  return m;
}

// The card ships Caverns as source: the audit takes the built game.
const image = starterOn("BASIC", Uint8Array.from(readFileSync("dist/starter.img")));
volume(image, "A").write("CAVERNS.COM", readFileSync("programs/CAVERNS.COM"));
const m = launch(image);
assert.match(keys(m, "restore"), /No valid saved game/);
assert.match(keys(m, "take compass"), /compass/i);
assert.match(keys(m, "inventory"), /compass/i);
assert.match(keys(m, "save"), /Game saved/);
const record = volume(image, "A").read("CAVERNS.SAV");
assert.equal(record.length, 128);
const fresh = launch(Uint8Array.from(image));
assert.match(keys(fresh, "inventory"), /carrying nothing/i);
assert.match(keys(fresh, "restore"), /Game restored/);
assert.match(keys(fresh, "inventory"), /compass/i);

const corrupt = Uint8Array.from(image);
const damaged = Uint8Array.from(record);
damaged[2] ^= 1;
const disk = volume(corrupt, "A");
disk.erase("CAVERNS.SAV");
disk.write("CAVERNS.SAV", damaged);
const rejected = launch(corrupt);
assert.match(keys(rejected, "restore"), /No valid saved game/);
assert.match(keys(rejected, "inventory"), /carrying nothing/i);
console.log("Caverns on the starter card: missing save, save, fresh-boot restore and corrupt-record rejection passed");
