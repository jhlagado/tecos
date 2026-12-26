// The hardware tests T1 and T2 (hwtest/, docs/hwtest.md) on the Debug80
// TEC-1G model, with test/programs/mon3stub.asm standing in for MON3 at C000h
// and keys scripted on its port 30h. Emulator evidence only: these runs prove
// the programs' own logic and that they carry the ROM's serial code, not the
// board's serial line.

import { test, before } from "node:test";
import assert from "node:assert/strict";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { assembleProgram } from "../tools/lib/assemble.mjs";
import { buildHwTests, LOAD } from "../tools/hwtest.mjs";
import { testCardImage } from "../tools/lib/testcard.mjs";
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

test("T1 waits for GO, sends its report, sends it again on GO and leaves on AD", () => {
  const t1 = tests.T1SEROUT;
  const m = machine(t1.image, [GO, (mm) => (/END T1\r\n$/.test(mm.serialText()) ? GO : null), (mm) => (mm.serialText().split("END T1").length === 3 ? AD : null)]);
  m.runUntil(() => atExit(m), 4_000_000_000, "T1's exit");
  const want = t1Report(t1.id);
  assert.equal(m.serialText(), `\r\n${want}\r\n${want}`);
  assert.deepEqual(m.violations, []);
});

/** Run T2, sending each of LINES (bytes) after a READY, then return its text. */

const bytes = (text) => [...Buffer.from(text, "latin1")];

/** Run T3 on CARD (Machine options: sdImage, highCapacity) and return its text from BEGIN. */

// The SD model sends FFFFh where a card sends each block's CRC. CRC_CARD
// patches it, for the duration of one run, to send the right CRC after each
// block read, as a card does.
const SD_SPI = resolve(ROOT, "node_modules/@jhlagado/debug80-runtime/dist/platforms/tec1g/sd-spi.js");

/** The CRC-16 a card sends after a block: polynomial 1021h, starting at 0. */
function crc16(block) {
  let crc = 0;
  for (const byte of block) {
    crc ^= byte << 8;
    for (let i = 0; i < 8; i += 1) crc = crc & 0x8000 ? ((crc << 1) ^ 0x1021) & 0xffff : (crc << 1) & 0xffff;
  }
  return crc;
}

/** A card image of BLOCKS blocks, each byte from a fixed pseudo-random run. */
function cardImage(blocks) {
  const image = new Uint8Array(blocks * 512);
  let x = 0x2545f491;
  for (let i = 0; i < image.length; i += 1) {
    x ^= x << 13;
    x ^= x >>> 17;
    x ^= x << 5;
    image[i] = x & 0xff;
  }
  return image;
}

/** Give IMAGE a Tecos header in block 0 with CONTAINER blocks. */
function tecosHeader(image, container) {
  image.set(Buffer.from("TECOSVOL", "latin1"), 0);
  image[8] = 1;
  image[9] = 1;
  new DataView(image.buffer).setUint32(16, container, true);
}

/** Run T4 on CARD and return its text from BEGIN. */
function t4(card) {
  const m = machine(tests.T4SDREAD.image, [GO, (mm) => (/END T4 [^\r]*\r\n$/.test(mm.serialText()) ? AD : null)], card);
  m.runUntil(() => atExit(m), 8_000_000_000, "T4's exit");
  assert.deepEqual(m.violations, []);
  return m.serialText().replace(/^\r\n/, "");
}

const hx = (b) => [...b].map((x) => x.toString(16).toUpperCase().padStart(2, "0")).join("");
const hex8 = (n) => n.toString(16).toUpperCase().padStart(8, "0");
const blockOf = (image, n) => image.subarray(n * 512, n * 512 + 512);
const sumOf = (b) => b.reduce((a, x) => (a + x) & 0xffff, 0);

/** T4's report for IMAGE (whole blocks) with the CSD the model gives. */
function t4Report(image, { csd, blocks, container, cardCrc, testCard = false }) {
  const card = (b) => (cardCrc ? hex4(crc16(b)) : "FFFF");
  const read = (b) => `err=00 r1=00 polls=002 tpolls=1 crc=${hex4(crc16(b))} card=${card(b)}`;
  const far = (name, n) => `T4 ${name} lba=${hex8(n)} ${read(blockOf(image, n))} sum=${hex4(sumOf(blockOf(image, n)))} again=00 same=yes`;
  const b0 = blockOf(image, 0);
  const ok = cardCrc ? "016" : "000";
  const span = Array.from({ length: 64 }, (_, n) => sumOf(blockOf(image, n))).reduce((a, s) => (a + s) & 0xffff, 0);
  // CRCs checked: block 0 seventeen times, blocks 0-63, the bits, the far blocks.
  const crcBad = cardCrc ? 0 : 17 + 64 + (testCard ? 12 : 0) + (container ? 6 : 4);
  return [
    `BEGIN T4 SDREAD v1.0 id=${tests.T4SDREAD.id}`,
    "T4 INFO latch=01 sp=087E",
    `T4 SDINIT err=00 sdbyte=${csd[0] ? "00" : "01"}`,
    `T4 CSD err=00 data=${hx(csd)} blocks=${hex8(blocks)}`,
    `T4 B0 FIRST ${read(b0)}`,
    `T4 B0 reads=016 err=000 same=016 crcok=${ok} r1max=002 tokmin=1 tokmax=1`,
    `T4 B0 head=${hx(b0.subarray(0, 32))} sig=${hx(b0.subarray(510))}`,
    container ? `T4 VOL TECOSVOL major=001 minor=001 blocks=${hex8(container)}` : "T4 VOL none",
    `T4 CARD ${testCard ? "test" : "other"}`,
    `T4 SPAN 0-63 err=000 same=064 crcok=${cardCrc ? "064" : "000"}${testCard ? " exact=063" : ""} sum=${hex4(span)}`,
    ...(testCard ? ["T4 BITS exact=012/012"] : []),
    far("MID", blocks / 2),
    far("LAST", blocks - 1),
    ...(container ? [far("VEND", container - 1)] : []),
    `T4 PAST lba=${hex8(blocks)} err=05`,
    `END T4 bad=0 crcbad=${crcBad}`,
    "",
  ].join("\r\n");
}

const CSD_HC = [0x40, 0x0e, 0, 0, 0, 0x5a, 0, 0, 0, 0x1f, 0xff, 0, 0, 0, 0, 0];

test("T4 reads an SDHC Tecos card: size from the CSD, block 0 seventeen times, blocks 0-63 both ways, the far blocks, and fails past the end", () => {
  // The model's CSD: C_SIZE 31, so 32 x 1024 blocks, 16 MB.
  const image = cardImage(32768);
  tecosHeader(image, 0x4000);
  const text = t4({ sdImage: image, highCapacity: true });
  assert.equal(text, t4Report(image, { csd: CSD_HC, blocks: 32768, container: 0x4000, cardCrc: false }));
});

/** A 16 MB card, as the model's CSD gives, with the test card written to it. */
function testCard() {
  const image = cardImage(32768);
  image.set(testCardImage());
  return image;
}

/**
 * Run T5 on CARD, answering ASK (GO or AD) at its prompt, and return its text
 * from BEGIN with the blocks written, by byte offset. COMMIT, if given,
 * replaces the model's commitWrite for the run.
 */
async function t5(card, ask = GO, commit) {
  const { SdSpi } = await import(SD_SPI);
  const original = SdSpi.prototype.commitWrite;
  const writes = [];
  SdSpi.prototype.commitWrite = function () {
    writes.push(this.writeState?.start);
    if (commit) commit.call(this, original);
    else original.call(this);
  };
  try {
    // GO starts it; then ASK at the prompt, or AD at the end if there is none.
    const ended = (mm) => /END T5 [^\r]*\r\n$/.test(mm.serialText());
    const asked = (mm) => (/T5 SCRATCH [^\r]*free\r\n$/.test(mm.serialText()) ? ask : ended(mm) ? AD : null);
    const m = machine(tests.T5SDWRIT.image, [GO, asked, (mm) => (ended(mm) ? AD : null)], card);
    m.runUntil(() => atExit(m), 8_000_000_000, "T5's exit");
    assert.deepEqual(m.violations, []);
    return { text: m.serialText().replace(/^\r\n/, ""), writes };
  } finally {
    SdSpi.prototype.commitWrite = original;
  }
}

const pattern = (byte) => new Uint8Array(512).fill(byte);
const addrPattern = () => Uint8Array.from({ length: 512 }, (_, i) => (i & 0xff) ^ (i & 0x100 ? 0xa5 : 0));

test("T5 on the test card saves the card's last block, writes four patterns counted and one through SDWRITE, reads each back, then puts the block back", async () => {
  const image = testCard();
  const before = Uint8Array.from(image);
  const { text, writes } = await t5({ sdImage: image, highCapacity: true });
  const last = blockOf(before, 32767);
  const back = (b) => `rerr=00 crc=${hex4(crc16(b))} card=FFFF same=yes`;
  const read = (b) => `err=00 r1=00 polls=002 tpolls=1 crc=${hex4(crc16(b))} card=FFFF`;
  assert.equal(text, [
    `BEGIN T5 SDWRIT v1.0 id=${tests.T5SDWRIT.id}`,
    "T5 INFO latch=01 sp=087E",
    "T5 SDINIT err=00 sdbyte=00",
    `T5 CSD err=00 data=${hx(CSD_HC)} blocks=00008000`,
    "T5 CARD test",
    "T5 SCRATCH lba=00007FFF free",
    `T5 SAVE lba=00007FFF ${read(last)} sum=${hex4(sumOf(last))} again=00 same=yes`,
    ...[0x00, 0xff, 0x55, 0xaa].map((p) => `T5 W ${p.toString(16).toUpperCase().padStart(2, "0")} resp=05 rpolls=002 busy=1 werr=00 ${back(pattern(p))}`),
    `T5 W ADDR rom werr=00 ${back(addrPattern())}`,
    `T5 RESTORE rom werr=00 ${back(last)}`,
    "END T5 bad=0 crcbad=8",
    "",
  ].join("\r\n"));
  // Six writes, every one to the last block, and the card as it was.
  assert.deepEqual(writes, Array(6).fill(32767 * 512));
  assert.ok(Buffer.from(image).equals(Buffer.from(before)), "the card is as it was");
});

