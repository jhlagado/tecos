// The hardware tests T1 and T2 (hwtest/, docs/hwtest.md) on the Debug80
// TEC-1G model, with test/programs/mon3stub.asm standing in for MON3 at C000h
// and keys scripted on its port 30h. Emulator evidence only: these runs prove
// the programs' own logic and that they carry the ROM's serial code, not the
// board's serial line.

import { test, before } from "node:test";
import assert from "node:assert/strict";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { romFor } from "./lib/fixtures.mjs";
import { assembleProgram } from "../tools/lib/assemble.mjs";
import { buildHwTests, LOAD, ROUTINES } from "../tools/hwtest.mjs";
import { serialTiming } from "../tools/build.mjs";

const ROOT = resolve(import.meta.dirname, "..");
const GO = 0x12;
const AD = 0x13;
const KEYQ = 0x30; // the stub's scripted key port
const PRINTABLE = Array.from({ length: 95 }, (_, i) => String.fromCharCode(32 + i)).join("");
const hex4 = (n) => n.toString(16).toUpperCase().padStart(4, "0");
const pad3 = (n) => String(n).padStart(3, "0");
const sum16 = (text) => [...Buffer.from(text, "latin1")].reduce((a, b) => (a + b) & 0xffff, 0);
let tests;
let stub;
let rom;

before(async () => {
  tests = Object.fromEntries((await buildHwTests()).map((t) => [t.name, t]));
  stub = await assembleProgram(resolve(ROOT, "test/programs/mon3stub.asm"), { base: 0xc000 });
  rom = new Uint8Array(0x4000).fill(0xff);
  rom.set(stub.bytes.subarray(0, 0x4000));
});

/**
 * A board with the stub as MON3 and IMAGE at 4000h. KEYS answers the stub's
 * scans in turn: a key code, or a function of the machine that returns one
 * or null (no key yet). The machine runs to the stub's RST 00h mark.
 */
function machine(image, keys, card = {}) {
  const m = new Machine({ rom, symbols: new Map(), tms: false, matrix: false, ...card });
  for (let i = 0; i < image.length; i += 1) m.write(LOAD + i, image[i]);
  const base = m.tec1g.ioHandlers.read;
  m.tec1g.ioHandlers.read = (port) => {
    if ((port & 0xff) !== KEYQ) return base(port);
    const next = keys[0];
    if (next === undefined) return 0xff;
    const key = typeof next === "function" ? next(m) : next;
    if (key === null || key === undefined) return 0xff;
    keys.shift();
    return key;
  };
  return m;
}
const atExit = (m) => m.pc === stub.symbols.MONRST;

/** T1's report as it should arrive, from BEGIN to END. */
function t1Report(id) {
  const t = serialTiming();
  const lines = [
    `BEGIN T1 SEROUT v1.0 id=${id}`,
    `T1 INFO 4800 8N2 bit=${t.txBitCycles}T txdly=${t.txdly} txstop=${t.txstop} sp=087E`,
    `T1 U ${"U".repeat(64)}`,
    ...Array(3).fill(`T1 ASCII ${PRINTABLE}`),
  ];
  for (let n = 1; n <= 100; n += 1) {
    const chars = Array.from({ length: 64 }, (_, i) => PRINTABLE[(n - 1 + i) % 95]).join("");
    lines.push(`T1 L${pad3(n)} [${chars}] ${hex4(sum16(chars))}`);
  }
  const body = lines.join("\r\n") + "\r\n";
  return `${body}T1 SUM bytes=${body.length} sum=${hex4(sum16(body))}\r\nEND T1\r\n`;
}

test("the tests carry the ROM's own IFFGET, RXBITS and TXBYTE, byte for byte but for IFFGET's address", () => {
  const { rom: tecos, symbols } = romFor();
  for (const t of Object.values(tests)) {
    for (const [, label] of ROUTINES) {
      const at = t.symbols[label] - LOAD;
      const romAt = symbols.get(label) - 0xc000;
      const next = Object.values(t.symbols).filter((v) => v > t.symbols[label]).sort((a, b) => a - b)[0];
      const length = Math.min(next ?? LOAD + t.image.length, LOAD + t.image.length) - t.symbols[label];
      const mine = [...t.image.subarray(at, at + length)];
      const theirs = [...tecos.subarray(romAt, romAt + length)];
      // CALL IFFGET (CDh, then its address) is the one difference allowed.
      for (let i = 0; i < length; i += 1) {
        if (mine[i - 1] === 0xcd || mine[i - 2] === 0xcd) continue;
        assert.equal(mine[i], theirs[i], `${t.name} ${label}+${i}`);
      }
    }
  }
});

test("T1 waits for GO, sends its report, sends it again on GO and leaves on AD", () => {
  const t1 = tests.T1SEROUT;
  const m = machine(t1.image, [GO, (mm) => (/END T1\r\n$/.test(mm.serialText()) ? GO : null), (mm) => (mm.serialText().split("END T1").length === 3 ? AD : null)]);
  m.runUntil(() => atExit(m), 4_000_000_000, "T1's exit");
  const want = t1Report(t1.id);
  assert.equal(m.serialText(), `\r\n${want}\r\n${want}`);
  assert.deepEqual(m.violations, []);
});

test("T1 mutant: TXBYTE 15% slow a bit garbles the report", () => {
  const t1 = tests.T1SEROUT;
  const image = Uint8Array.from(t1.image);
  const at = t1.symbols.TXBYTE - LOAD;
  const ld = image.subarray(at, at + 40).findIndex((b, i, a) => b === 0x16 && a[i + 1] === serialTiming().txdly);
  assert.ok(ld > 0, "TXBYTE's LD D,TXDLY");
  image[at + ld + 1] += 8; // 128 T-states a bit slow, 15%
  // The report takes some 90 million T-states; AD after twice that.
  const m = machine(image, [GO, (mm) => (mm.cycles > 200_000_000 ? AD : null)]);
  m.runUntil(() => atExit(m), 4_000_000_000, "T1's exit");
  assert.notEqual(m.serialText(), `\r\n${t1Report(t1.id)}`);
});

/** Run T2, sending each of LINES (bytes) after a READY, then return its text. */
function t2(lines) {
  const t2 = tests.T2SERIN;
  let sent = 0;
  const m = machine(t2.image, [GO, (mm) => (/END T2 lines=\d+\r\n$/.test(mm.serialText()) ? AD : null)]);
  m.runUntil(() => {
    if (atExit(m)) return true;
    const ready = m.serialText().split("T2 READY\r\n").length - 1;
    if (ready > sent && sent < lines.length && m.serialText().endsWith("T2 READY\r\n")) m.tec1g.queueSerial(lines[sent++]);
    return false;
  }, 4_000_000_000, "T2's exit");
  assert.deepEqual(m.violations, []);
  return m.serialText();
}

const bytes = (text) => [...Buffer.from(text, "latin1")];
const report = (b, { ferr = 0, after = 0, full = false } = {}) => {
  const hi = b.filter((x) => x & 0x80).length;
  const rows = [];
  for (let i = 0; i < b.length; i += 16) rows.push(`T2 HEX ${b.slice(i, i + 16).map((x) => x.toString(16).toUpperCase().padStart(2, "0")).join(" ")}`);
  const text = b.map((x) => (x >= 32 && x < 127 ? String.fromCharCode(x) : ".")).join("");
  const s = b.reduce((a, x) => (a + x) & 0xffff, 0);
  return `T2 RX n=${pad3(b.length)} sum=${hex4(s)} ferr=${pad3(ferr)} hi=${pad3(hi)} after=${pad3(after)}${full ? " full" : ""}\r\n${rows.join("\r\n")}\r\nT2 TXT ${text}\r\n`;
};

test("T2 reports each line it receives, counts the LF after a CR, and ends at Esc", () => {
  const t = serialTiming();
  const fox = "The quick brown fox jumps over the lazy dog 0123456789";
  // The model sends a NUL ahead of the first byte it is ever given.
  const text = t2([bytes("Hello\r"), bytes(`${fox}\r\n`), bytes(`${PRINTABLE}\r`), [0x1b]]);
  const id = tests.T2SERIN.id;
  assert.equal(text, [
    "\r\n",
    `BEGIN T2 SERIN v1.0 id=${id}\r\n`,
    `T2 INFO 4800 rxbit=${t.rxBitCycles}T rxdly=${t.rxdly} rxhalf=${t.rxhalf} sp=087E\r\n`,
    "# Send one line, then wait for READY.\r\n",
    "# Esc alone ends. If nothing comes back, press RESET.\r\n",
    "# Try: The quick brown fox jumps over the lazy dog 0123456789\r\n",
    "T2 READY\r\n",
    report([0, ...bytes("Hello")]),
    "T2 READY\r\n",
    report(bytes(fox), { after: 1 }),
    "T2 READY\r\n",
    report(bytes(PRINTABLE)),
    "T2 READY\r\n",
    "END T2 lines=003\r\n",
  ].join(""));
});

test("T2 ends a line at 128 bytes as full, and reports bit 7 and control bytes", () => {
  const long = Array.from({ length: 130 }, (_, i) => 0x40 + (i % 26));
  const odd = [0x41, 0xc1, 0x07, 0x7f, 0x42];
  const text = t2([bytes("x\r"), [...long, 0x0d], [...odd, 0x0d], [0x1b]]);
  assert.ok(text.includes(report([0, ...bytes("x")])), text);
  // The two bytes past 128 and the CR come within the drain: three after.
  assert.ok(text.includes(report(long.slice(0, 128), { after: 3, full: true })), text);
  assert.ok(text.includes(report(odd)), text);
  assert.match(text, /END T2 lines=003\r\n$/);
});

/** Run T3 on CARD (Machine options: sdImage, highCapacity) and return its text from BEGIN. */
function t3(card) {
  const m = machine(tests.T3SDINIT.image, [GO, (mm) => (/END T3 [^\r]*\r\n$/.test(mm.serialText()) ? AD : null)], card);
  m.runUntil(() => atExit(m), 4_000_000_000, "T3's exit");
  assert.deepEqual(m.violations, []);
  return m.serialText().replace(/^\r\n/, "");
}

test("T3 starts an SDHC card three times step by step, reads its CSD and CID, then runs the ROM's SDINIT three times", () => {
  const image = new Uint8Array(64 * 1024);
  const text = t3({ sdImage: image, highCapacity: true });
  // The model answers one byte after each command, and ACMD41 on its second
  // try. Its CSD and CID, as debug80-runtime's SdSpi makes them:
  const csd = [0x40, 0x0e, 0, 0, 0, 0x5a, 0, 0, 0, 0x1f, 0xff, 0, 0, 0, 0, 0];
  const cid = [0x03, 0x44, 0x38, 0x44, 0x45, 0x42, 0x38, 0x30, 0x10, 0, 0, 0, 0, 0, 0, 0];
  const hexOf = (b) => b.map((x) => x.toString(16).toUpperCase().padStart(2, "0")).join("");
  const run = (n) => [
    `T3 RUN ${pad3(n)}`,
    "T3 CMD0 tries=001 r1=01 polls=002",
    "T3 CMD8 r1=01 polls=002 r7=000001AA",
    "T3 ACMD41 tries=2 cmd55=01 r1=00 polls=002",
    "T3 CMD58 r1=00 polls=002 ocr=C0000000 type=SDHC",
    `T3 CMD9 r1=00 polls=002 tok=FE tpolls=1 data=${hexOf(csd)}`,
    `T3 CMD10 r1=00 polls=002 tok=FE tpolls=1 data=${hexOf(cid)}`,
    `T3 RUN ${pad3(n)} err=00`,
  ];
  assert.equal(text, [
    `BEGIN T3 SDINIT v1.0 id=${tests.T3SDINIT.id}`,
    "T3 INFO cmd0=10 r1=16 acmd41=256 tok=65536 sp=087E",
    "T3 MISO high=016/16",
    ...run(1), ...run(2), ...run(3),
    "T3 SDINIT 001 err=00 sdbyte=00",
    "T3 SDINIT 002 err=00 sdbyte=00",
    "T3 SDINIT 003 err=00 sdbyte=00",
    "END T3 runs=003/3 sdinit=003/3",
    "",
  ].join("\r\n"));
});

test("T3 on an SDSC card sets 512-byte blocks with CMD16 and the ROM's SDINIT chooses byte addresses", () => {
  const text = t3({ sdImage: new Uint8Array(64 * 1024), highCapacity: false });
  assert.match(text, /T3 CMD58 r1=00 polls=002 ocr=80000000 type=SDSC\r\nT3 CMD16 r1=00 polls=002\r\n/);
  assert.equal(text.match(/T3 SDINIT 00\d err=00 sdbyte=01\r\n/g).length, 3);
  assert.match(text, /END T3 runs=003\/3 sdinit=003\/3\r\n$/);
});

test("T3 with no card: CMD0 is never answered, each run and SDINIT fails with code 01, and nothing hangs", () => {
  const text = t3({});
  assert.equal(text.match(/T3 CMD0 tries=010 r1=FF polls=016\r\nT3 RUN 00\d err=01\r\n/g).length, 3);
  assert.doesNotMatch(text, /CMD8|ACMD41/);
  assert.equal(text.match(/T3 SDINIT 00\d err=01 sdbyte=00\r\n/g).length, 3);
  assert.match(text, /END T3 runs=000\/3 sdinit=000\/3\r\n$/);
});
