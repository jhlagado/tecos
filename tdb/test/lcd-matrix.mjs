// Run the standalone matrix probe against the TEC-OS ROM and test card.
// Usage: node tdb/test/lcd-matrix.mjs ../tec-os
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const [tecosPath, mode] = process.argv.slice(2);
assert.ok(tecosPath, "pass a TEC-OS test checkout");
const { card, machine, runFor } = await import(
  pathToFileURL(resolve(tecosPath, "test/lib/mon3.mjs")));

const { volume } = await import(pathToFileURL(resolve(tecosPath, "test/lib/fixtures.mjs")));
const service = mode === "--service";
const name = service ? "TBG.SVC" : "TDB.COM";
const tdb = readFileSync(service ? "build/tbg/TBG.SVC" : "build/tdb-matrix/TDB.COM");
// LD HL,1234h / PUSH HL / POP DE / RET.
const fixture = Buffer.from([0x21, 0x34, 0x12, 0xe5, 0xd1, 0xc9]);
const files = { [name]: tdb, "STEP.COM": fixture };
if (service) {
  const sidecar = Buffer.alloc(256);
  sidecar.writeUInt16LE(1600, 0); // A, packed in the first global symbol.
  sidecar[5] = 0x50; // Defined label.
  sidecar.writeUInt16LE(0x104, 6);
  sidecar.write("TDBG", 128);
  sidecar[132] = 2;
  sidecar.writeUInt16LE(0x100, 134);
  sidecar.writeUInt16LE(0x100 + fixture.length, 136);
  sidecar.writeUInt16LE(fixture.reduce((sum, byte) => sum + byte, 0), 138);
  sidecar.writeUInt16LE(1, 142);
  delete files["STEP.COM"];
  files["TED.COM"] = readFileSync(new URL("../../dist/TED.COM", import.meta.url));
  files["TAS.COM"] = readFileSync(new URL("../../dist/TAS.COM", import.meta.url));
  files["STEP.ASM"] = Buffer.from(
    "        ORG $0100\r\nSTART:  LD HL,$1234\r\n        PUSH HL\r\nTAKE:   POP DE\r\n        RET\r\n\x1a",
  );
  files["STALE.COM"] = Buffer.from(fixture);
  files["STALE.COM"][1] ^= 1; // Same length, different checksum.
  files["STALE.TBG"] = sidecar;
  files["ALIAS.COM"] = fixture;
  files["MATCHED.COM"] = fixture;
  files["MATCHED.TBG"] = sidecar;
}
const m = machine(card(files),
  { tms: true, matrix: true });

function row(index) {
  const start = index * 20;
  return String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(start, start + 20));
}

function video() {
  const { registers, vram } = m.tec1g.state.display.tms9918.stateSnapshot();
  return { registers: Array.from(registers), vram: Array.from(vram) };
}

function key(column, row = 6) {
  m.tec1g.applyMatrixKey(row, column, true);
  runFor(m, 100_000);
  m.tec1g.applyMatrixKey(row, column, false);
  runFor(m, 250_000);
}

if (service) {
  m.typeMatrix("ted step.asm\r");
  m.runUntil(() => m.waitingForInput() && m.screen()[0]?.includes("ORG $0100"),
    100_000_000, "TED opens the manual example");
  m.typeMatrix("; TED\r");
  m.typeMatrix("\x13"); // Ctrl-S saves the edit.
  m.runUntil(() => m.waitingForInput() && Buffer.from(
    volume(m.sdImage, "A").read("STEP.ASM", { text: true }),
  ).toString().startsWith("; TED\n"), 100_000_000, "TED saved the source");
  m.typeMatrix("\x11"); // Ctrl-Q quits to the CCP.
  m.runUntil(() => m.ready(), 100_000_000, "return after TED");
  m.command("TAS STEP");
  const disk = volume(m.sdImage, "A");
  assert.deepEqual(Buffer.from(disk.read("STEP.COM")).subarray(0, fixture.length), fixture);
  assert.ok(disk.read("STEP.TBG").length >= 256, "guest TAS writes the sidecar");
}
m.type(service ? "TBG.SVC STEP\r" : "TDB STEP\r");
m.runUntil(() => row(3).includes("HL: 0000"),
  45_000_000, "the first LCD register page");
assert.match(row(0), /^PC: 0100/);
if (service) assert.match(row(0), /^PC: 0100SY/, "matching sidecar loads automatically");
const sp = Number.parseInt(row(1).slice(4, 8), 16);
const before = video();
key(0);
key(0);
assert.match(row(0), /^0100:>LD +HL,\$1234/);
assert.match(row(1), /^0103: PUSH +HL/);
assert.match(row(2), /^0104: POP +DE/);
assert.match(row(3), /^0105: RET/);
if (service) {
  key(6, 0); // Right in Code opens the symbol browser.
  assert.match(row(0), /^0100   START /);
  key(4, 0); // Down selects TAKE.
  key(5, 4); // B sets the named breakpoint.
  assert.match(row(0), /^0104 \* TAKE /);
  key(5, 0); // Left returns to Code.
}
key(4, 0);
assert.match(row(0), /^0103:>PUSH/);
key(4, 0);
assert.match(row(0), service ? /^0104:\*POP/ : /^0104:>POP/);
if (!service) key(5, 4);
assert.match(row(0), /^0104:\*POP/);
key(5, 4);
assert.match(row(0), /^0104:>POP/);
key(3, 0);
assert.match(row(0), /^0103:>PUSH/);
key(5, 0);
assert.match(row(0), /^0100:>LD/);
key(0);
m.tec1g.applyMatrixKey(6, 6, true); // Hold S across many scans.
runFor(m, 250_000);
assert.match(row(0), /^PC: 0100/, "held Step waits for release");
m.tec1g.applyMatrixKey(6, 6, false);
runFor(m, 250_000);
assert.match(row(0), /^PC: 0103/, "release steps once");
assert.match(row(3), /HL: 1234/);
key(5, 4); // B sets the next instruction
key(5); // R runs to it
assert.match(row(0), /^PC: 0104.*BP$/);
key(3); // P opens memory at the saved PC.
assert.match(row(0), /^0104: D1 C9 .*PC$/);
key(4, 0); // Down scrolls four bytes.
assert.match(row(0), /^0108: .*PC$/);
key(3, 0); // Up restores the original row.
assert.match(row(0), /^0104: .*PC$/);
key(6, 0); // Right selects SP and resets the offset.
assert.match(row(0), /^[0-9A-F]{4}: 34 12 .*SP$/);
key(6, 0); // Right selects HL.
assert.match(row(0), /^1234: .*HL$/);
key(5, 0); // Left goes back to SP.
assert.match(row(0), /^[0-9A-F]{4}: 34 12 .*SP$/);
key(3); // P returns to registers.
assert.equal(m.read(0x104), 0xd1, "breakpoint restored POP DE");
assert.equal(Number.parseInt(row(1).slice(4, 8), 16), sp - 2);
assert.deepEqual([m.read(sp - 2), m.read(sp - 1)], [0x34, 0x12]);
key(2, 7); // W saves the stopped register image.
m.runUntil(() => /^(Saved TBGSTATE\.BIN|Snapshot write error)/.test(row(3)), 20_000_000, "snapshot write status");
assert.equal(row(3).trim(), "Saved TBGSTATE.BIN");
const dma = m.sym("CURDMA");
assert.equal(m.read(dma) | (m.read(dma + 1) << 8), 0x80);
key(2, 7);
m.runUntil(() => /exists/.test(row(3)), 20_000_000, "snapshot exists status");
assert.equal(row(3).trim(), "TBGSTATE.BIN exists");
key(0); // M follows the saved SP.
assert.match(row(0), /^SP> [0-9A-F]{4}: 1234/);
assert.equal(Number.parseInt(row(0).slice(4, 8), 16), sp - 2);
key(6); // S executes POP while the stack view stays open.
assert.equal(Number.parseInt(row(0).slice(4, 8), 16), sp);
key(0); // M switches to Code.
assert.match(row(0), /^0105:>RET/);
assert.match(row(1), /^0106: NOP/); // CP/M loads padded records.
key(0); // M returns to Registers.
assert.match(row(0), /^PC: 0105/);
assert.match(row(2), /DE: 1234/);
assert.deepEqual(video(), before);
key(5); // R
assert.match(row(0), /^PC: ----.*EX$/);
assert.match(row(2), /DE: 1234/);
assert.deepEqual(video(), before);
key(4); // Q
m.runUntil(() => m.ready(), 45_000_000, "return to the CCP");
const snapshot = Buffer.from(volume(m.sdImage, "A").read("TBGSTATE.BIN"));
assert.equal(snapshot.length, 128);
assert.equal(snapshot.readUInt16LE(6), 0x1234);
assert.equal(snapshot.readUInt16LE(12), sp - 2);
assert.equal(snapshot.readUInt16LE(14), 0x0104);
if (service) {
  const head = m.sym("SVCHEAD");
  const installed = m.read(head);
  assert.notEqual(installed, 0);
  m.type("TBG.SVC STEP\r");
  m.runUntil(() => /^PC: 0100/.test(row(0)),
    45_000_000, "the re-entered LCD register page");
  assert.equal(m.read(head), installed, "re-entry uses the same resident pages");
  key(4);
  m.runUntil(() => m.ready(), 45_000_000, "return after re-entry");
}
if (service && m.symbols.has("COMHOOK")) {
  m.command("TBG.SVC ARM");
  m.command("MISSING");
  m.type("STEP ARG\r");
  const targetTail = () => String.fromCharCode(...Array.from({ length: 4 }, (_, i) => m.read(0x81 + i)));
  m.runUntil(() => /^PC: 0100/.test(row(0)) && targetTail() === " ARG",
    45_000_000, "armed COM stops at its entry");
  runFor(m, 250_000);
  assert.equal(targetTail(), " ARG");
  assert.match(row(0), /^PC: 0100SY/, "armed launch finds the COM sidecar");
  assert.equal(m.read(0x100), fixture[0]);
  key(6);
  assert.match(row(0), /^PC: 0103/);
  key(5);
  assert.match(row(0), /^PC: ----.*EX$/);
  key(4);
  m.runUntil(() => m.ready(), 45_000_000, "return after armed launch");
  m.command("STEP ARG");
  assert.match(row(0), /^PC: ----.*EX$/, "the next COM runs normally");
}
if (service) {
  for (const [target, symbols] of [["STALE", false], ["ALIAS", false], ["MATCHED", true]]) {
    m.type(`TBG.SVC ${target}\r`);
    m.runUntil(() => /^PC: 0100/.test(row(0)), 45_000_000, `${target} entry stop`);
    runFor(m, 250_000);
    assert.equal(row(0).startsWith("PC: 0100SY"), symbols, `${target} symbol availability`);
    key(6); // Numeric stepping works with or without symbols.
    assert.match(row(0), /^PC: 0103/);
    key(4);
    m.runUntil(() => m.ready(), 45_000_000, `return from ${target}`);
  }
}
console.log("LCD matrix probe passed: step, run, quit and unchanged 9918.");
