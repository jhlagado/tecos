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
import { readFileSync, existsSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { buildHwTests, CARD, LOAD, ROUTINES, SHIPPED, T2LINE, TAR, TAR_DIR, TESTS, ZIP, t2Line, zipDocs } from "../tools/hwtest.mjs";
import { untarGz } from "../tools/lib/tar.mjs";
import { PART_BLOCKS, PART_END, PART_START, PATTERN_BLOCKS, patternBlock, testCardImage } from "../tools/lib/testcard.mjs";
import { crc32, unzipStore } from "../tools/lib/zip.mjs";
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
    "# Type on the computer, in CoolTerm, not on the keypad.\r\n",
    "# 1: type hello, press Enter. 2: send T2LINE.TXT. 3: Esc.\r\n",
    "# Wait for READY each time. If nothing comes back, press RESET.\r\n",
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

async function withCardCrc(run) {
  const { SdSpi } = await import(SD_SPI);
  const original = SdSpi.prototype.handleCommand;
  SdSpi.prototype.handleCommand = function (command) {
    original.call(this, command);
    const r = this.pendingResponse;
    if (command.cmd === 17 && r?.length === 516) {
      const crc = crc16(r.slice(2, 514));
      r[514] = crc >> 8;
      r[515] = crc & 0xff;
    }
  };
  try {
    return run();
  } finally {
    SdSpi.prototype.handleCommand = original;
  }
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
const CSD_SC = [0x00, 0x0e, 0, 0, 0, 0x5a, 0, 0, 0, 0x1f, 0xff, 0, 0, 0, 0, 0];

test("T4 reads an SDHC Tecos card: size from the CSD, block 0 seventeen times, blocks 0-63 both ways, the far blocks, and fails past the end", () => {
  // The model's CSD: C_SIZE 31, so 32 x 1024 blocks, 16 MB.
  const image = cardImage(32768);
  tecosHeader(image, 0x4000);
  const text = t4({ sdImage: image, highCapacity: true });
  assert.equal(text, t4Report(image, { csd: CSD_HC, blocks: 32768, container: 0x4000, cardCrc: false }));
});

test("T4 checks each block's CRC: with the CRCs a card sends, every one agrees", async () => {
  const image = cardImage(32768);
  tecosHeader(image, 0x4000);
  const text = await withCardCrc(() => t4({ sdImage: image, highCapacity: true }));
  assert.equal(text, t4Report(image, { csd: CSD_HC, blocks: 32768, container: 0x4000, cardCrc: true }));
});

test("T4 on an SDSC card without a Tecos header: version 1 CSD size, byte addresses", () => {
  // Version 1: C_SIZE 0, C_SIZE_MULT 7, READ_BL_LEN 10: 1 x 512 x 1024 / 512.
  const image = cardImage(1024);
  const text = t4({ sdImage: image, highCapacity: false });
  assert.equal(text, t4Report(image, { csd: CSD_SC, blocks: 1024, container: 0, cardCrc: false }));
});

/** A 16 MB card, as the model's CSD gives, with the test card written to it. */
function testCard() {
  const image = cardImage(32768);
  image.set(testCardImage());
  return image;
}

test("T4 on the test card checks blocks 1-63 and one block for each address bit exactly", () => {
  const image = testCard();
  const text = t4({ sdImage: image, highCapacity: true });
  assert.equal(text, t4Report(image, { csd: CSD_HC, blocks: 32768, container: 0, cardCrc: false, testCard: true }));
});

test("T4 on the test card shows a read of the wrong block: block 4 holding block 5's bytes", () => {
  const image = testCard();
  image.copyWithin(4 * 512, 5 * 512, 6 * 512);
  const text = t4({ sdImage: image, highCapacity: true });
  assert.match(text, /T4 SPAN 0-63 err=000 same=064 crcok=000 exact=062 /);
  assert.match(text, /T4 BITS miss=0004 exact=011\/012\r\n/);
  assert.match(text, /END T4 bad=2 crcbad=\d+\r\n$/);
});

test("T4 with no card stops after SDINIT with one failed check", () => {
  const text = t4({});
  assert.match(text, /T4 SDINIT err=01 sdbyte=00\r\nEND T4 bad=1 crcbad=0\r\n$/);
});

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

test("T5 writes nothing when AD answers its prompt", async () => {
  const image = testCard();
  const before = Uint8Array.from(image);
  const { text, writes } = await t5({ sdImage: image, highCapacity: true }, AD);
  assert.match(text, /T5 CARD test\r\nT5 SCRATCH lba=00007FFF free\r\nT5 SKIPPED\r\nEND T5 bad=0 crcbad=0\r\n$/);
  assert.deepEqual(writes, []);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
});

test("T5 refuses, without asking, any card but the test card", async () => {
  const image = cardImage(32768);
  tecosHeader(image, 0x4000);
  const { text, writes } = await t5({ sdImage: image, highCapacity: true });
  assert.match(text, /T5 CARD other\r\nT5 REFUSED: not the test card\r\nEND T5 bad=1 crcbad=0\r\n$/);
  assert.deepEqual(writes, []);
});

test("T5 refuses, without asking, a card so small its last block is in the test card's drive", async () => {
  // An SDSC card of 1024 blocks, as the model's version 1 CSD gives, holding
  // the test card's first 1024 blocks.
  const { text, writes } = await t5({ sdImage: testCardImage().slice(0, 1024 * 512), highCapacity: false });
  assert.match(text, /T5 CARD test\r\nT5 SCRATCH lba=000003FF in the test drive\r\nT5 REFUSED\r\nEND T5 bad=1 crcbad=0\r\n$/);
  assert.deepEqual(writes, []);
});

test("T5 on a card that stores every byte inverted: each pattern differs, the restore is tried twice, and the saved block is sent in hex", async () => {
  const image = testCard();
  const last = Uint8Array.from(blockOf(image, 32767));
  const { text, writes } = await t5({ sdImage: image, highCapacity: true }, GO, function (commit) {
    this.writeState.buffer = this.writeState.buffer.map((b) => b ^ 0xff);
    commit.call(this);
  });
  assert.equal(text.match(/same=no\r\n/g).length, 7);
  assert.match(text, /T5 RESTORE rom werr=00 rerr=00 [^\r]* same=no\r\nT5 RESTORE again resp=05 rpolls=002 busy=1 werr=00 rerr=00 [^\r]* same=no\r\nT5 RESTORE FAILED: the saved block follows\r\n/);
  const rows = Array.from({ length: 32 }, (_, r) => `T5 SAVED ${hex4(r * 16)} ${hx(last.subarray(r * 16, r * 16 + 16))}`);
  assert.ok(text.includes(rows.join("\r\n") + "\r\n"), text.slice(-3000));
  assert.match(text, /END T5 bad=7 crcbad=\d+\r\n$/);
  assert.equal(writes.length, 7);
});

test("HWTEST.ZIP holds the guides as README.md and REPORTS.md, every test's HEX and BIN as built, T2LINE.TXT, the test card and hwtest.json", () => {
  const out = resolve(ROOT, "build", "hwtest");
  const zip = readFileSync(resolve(out, ZIP));
  const files = unzipStore(zip);
  const names = ["README.md", "REPORTS.md", ...TESTS.map(({ name }) => `${name}.HEX`), T2LINE, CARD, ...TESTS.map(({ name }) => `${name}.BIN`), "hwtest.json"];
  assert.deepEqual(files.map((f) => f.name), names);
  const { readme, reports } = zipDocs();
  for (const f of files) {
    const want = f.name === "README.md" ? readme : f.name === "REPORTS.md" ? reports : readFileSync(resolve(out, f.name));
    assert.ok(Buffer.from(f.bytes).equals(want), f.name);
    assert.equal(f.crc, crc32(want), `${f.name} CRC`);
  }
  // The system's unzip, where there is one, accepts it.
  if (existsSync("/usr/bin/unzip")) execFileSync("/usr/bin/unzip", ["-tq", resolve(out, ZIP)]);
});

test("the guides in the zip link to each other by their names there", () => {
  const { readme, reports } = zipDocs();
  assert.match(readme.toString(), /\]\(REPORTS\.md\)/);
  assert.doesNotMatch(readme.toString(), /hwtest-reports\.md\)/);
  assert.match(reports.toString(), /\]\(README\.md\)/);
  assert.equal(t2Line().toString("latin1"), `${PRINTABLE}\r`);
});

test("the test card: a partition table with one FAT16 drive from block 2048, README.TXT on it, and each block 1-2047 its own pattern", () => {
  const card = Buffer.from(testCardImage());
  const block = (n) => card.subarray(n * 512, n * 512 + 512);
  // The partition table: one entry, FAT16 with LBA, from 2048 for 16384 blocks.
  const mbr = block(0);
  assert.equal(mbr.readUInt16LE(510), 0xaa55);
  assert.equal(mbr[446 + 4], 0x0e);
  assert.equal(mbr.readUInt32LE(446 + 8), PART_START);
  assert.equal(mbr.readUInt32LE(446 + 12), PART_BLOCKS);
  assert.ok(mbr.subarray(462, 510).every((b) => b === 0), "the other three entries are empty");
  // The drive's boot sector, and a cluster count that makes it FAT16.
  const boot = block(PART_START);
  assert.equal(boot.readUInt16LE(510), 0xaa55);
  assert.equal(boot.readUInt16LE(11), 512);
  const perCluster = boot[13];
  const reserved = boot.readUInt16LE(14);
  const fats = boot[16];
  const rootEntries = boot.readUInt16LE(17);
  const total = boot.readUInt16LE(19);
  const perFat = boot.readUInt16LE(22);
  assert.equal(total, PART_BLOCKS);
  assert.equal(boot.readUInt32LE(28), PART_START);
  assert.equal(boot.toString("latin1", 43, 54), "TECOS TEST ");
  assert.equal(boot.toString("latin1", 54, 62), "FAT16   ");
  const rootBlocks = (rootEntries * 32) / 512;
  const clusters = Math.floor((total - reserved - fats * perFat - rootBlocks) / perCluster);
  assert.ok(clusters >= 4085 && clusters < 65525, `FAT16 needs 4085-65524 clusters: ${clusters}`);
  assert.ok((clusters + 2) * 2 <= perFat * 512, "the FAT holds every cluster");
  // Both FATs alike; the root holds the label and README.TXT.
  const fatAt = PART_START + reserved;
  const fat = card.subarray(fatAt * 512, (fatAt + perFat) * 512);
  assert.ok(fat.equals(card.subarray((fatAt + perFat) * 512, (fatAt + 2 * perFat) * 512)));
  assert.equal(fat.readUInt16LE(0), 0xfff8);
  const rootAt = fatAt + fats * perFat;
  const root = block(rootAt);
  assert.equal(root.toString("latin1", 0, 11), "TECOS TEST ");
  assert.equal(root[11], 0x08);
  assert.equal(root.toString("latin1", 32, 43), "README  TXT");
  const size = root.readUInt32LE(32 + 28);
  const first = root.readUInt16LE(32 + 26);
  const dataAt = rootAt + rootBlocks + (first - 2) * perCluster;
  assert.match(card.toString("latin1", dataAt * 512, dataAt * 512 + size), /^Tecos hardware test card\r\n[^]*format it as usual\.\r\n$/);
  // The patterns, each block different from every other.
  const seen = new Set();
  for (let n = 1; n <= PATTERN_BLOCKS; n += 1) {
    assert.ok(block(n).equals(patternBlock(n)), `block ${n}`);
    seen.add(block(n).toString("hex"));
  }
  assert.equal(seen.size, PATTERN_BLOCKS);
  assert.ok(card.length <= PART_END * 512, "the image ends inside the drive");
});

test("HWTEST.tar.gz holds the zip's files, in the same order, in a folder HWTEST", () => {
  const out = resolve(ROOT, "build", "hwtest");
  const zip = unzipStore(readFileSync(resolve(out, ZIP)));
  const tar = untarGz(readFileSync(resolve(out, TAR)));
  assert.deepEqual(tar[0], { name: `${TAR_DIR}/`, type: "5", bytes: new Uint8Array(0) });
  assert.deepEqual(tar.slice(1).map((e) => e.name), zip.map((f) => `${TAR_DIR}/${f.name}`));
  for (const [i, f] of zip.entries()) {
    assert.equal(tar[i + 1].type, "0");
    assert.ok(Buffer.from(tar[i + 1].bytes).equals(Buffer.from(f.bytes)), f.name);
  }
  // The system's tar, where there is one, lists the same and finds no fault.
  if (existsSync("/usr/bin/tar") || existsSync("/bin/tar")) {
    const listed = execFileSync("tar", ["-tzf", resolve(out, TAR)], { encoding: "utf8" }).trim().split("\n");
    assert.deepEqual(listed, tar.map((e) => e.name));
  }
});

test("hwtest/HWTEST.ZIP, the zip testers download, is the one the build makes now", () => {
  const built = readFileSync(resolve(ROOT, "build", "hwtest", ZIP));
  const shipped = readFileSync(SHIPPED);
  assert.ok(shipped.equals(built), "hwtest/HWTEST.ZIP is out of date: run npm run hwtest and commit it");
});
