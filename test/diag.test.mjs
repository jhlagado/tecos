// The board diagnostics (diag/, docs/diagnostics.md) on the Debug80 TEC-1G
// model. There is no MON3 image, so test/programs/mon3stub.asm stands in for
// it at C000h with the calls the program uses; keys come from a script.
// Emulator evidence only: these runs prove the program's own logic, its
// arithmetic and the SD8 safety rule, not the board.

import { test, before, afterEach } from "node:test";
import assert from "node:assert/strict";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { assembleProgram } from "../tools/lib/assemble.mjs";
import { buildDiag, LOAD } from "../tools/diag.mjs";
import { createContainer } from "../tools/lib/container.mjs";
import { SdSpi } from "@jhlagado/debug80-runtime/platforms/tec1g/sd-spi";

const ROOT = resolve(import.meta.dirname, "..");
const SLOW = { timeout: 300_000 };
const GO = 0x12;
const AD = 0x13;
const KEY8 = 0x08;
const KEYQ = 0x30; // the stub's scripted key port
const BLOCK = 512;
const WRITE = [KEY8, GO]; // SD8's answer that writes the card
let diag;
let stub;
let rom;

before(async () => {
  diag = await buildDiag();
  stub = await assembleProgram(resolve(ROOT, "test/programs/mon3stub.asm"), { base: 0xc000 });
  rom = new Uint8Array(0x4000).fill(0xff);
  rom.set(stub.bytes.subarray(0, 0x4000));
});

/** A CSD for a card of `blocks` blocks: v2 (a multiple of 1024 blocks), or
 *  for SDSC v1 with 512-byte blocks and C_SIZE_MULT 7 (a multiple of 512).
 *  The model's own CSD is fixed at 16 MiB whatever the image. */
function csdFor(blocks, highCapacity = true) {
  const csd = new Array(16).fill(0);
  csd[1] = 0x0e;
  if (highCapacity) {
    const size = blocks / 1024 - 1;
    csd[0] = 0x40;
    csd[5] = 0x5a;
    csd[7] = (size >> 16) & 0x3f;
    csd[8] = (size >> 8) & 0xff;
    csd[9] = size & 0xff;
  } else {
    const size = blocks / 512 - 1;
    csd[5] = 0x59; // READ_BL_LEN 9
    csd[6] = (size >> 10) & 3;
    csd[7] = (size >> 2) & 0xff;
    csd[8] = (size & 3) << 6;
    csd[9] = 3; // C_SIZE_MULT 7: 3 here,
    csd[10] = 0x80; // and 1 here
  }
  return csd;
}

// A starter card and its copy are 126 MB each. Their buffers are lent from
// a pool and taken back after each test, so the file holds a few of them
// and not one pair for every test until the collector runs.
const pool = [];
const lent = [];
function big(length) {
  const i = pool.findIndex((b) => b.length === length);
  const b = i < 0 ? new Uint8Array(length) : pool.splice(i, 1)[0];
  lent.push(b);
  return b;
}
const release = () => pool.push(...lent.splice(0));
afterEach(release);
/** A copy of IMAGE, from the pool. */
const copyOf = (image) => (big(image.length).set(image), lent.at(-1));

/** The two volumes the starter card began with (SYSTEM G2M on A, WORK G2M on
 *  B), then blocks of C3h: 245,760 blocks in all, a card sold as 128 MB, or
 *  only `free` past the volumes. */
function starterCard(free) {
  const container = createContainer([
    { geometry: "G2M", label: "SYSTEM", mount: "A" },
    { geometry: "G2M", label: "WORK", mount: "B" },
  ]);
  const image = big(free === undefined ? 245760 * BLOCK : container.length + free * BLOCK).fill(0xc3);
  image.set(container);
  return { image, containerBlocks: container.length / BLOCK };
}

/** Put a valid header checksum back after editing the header in IMAGE. */

/**
 * A card image of `bytes` too large to hold: the container at its start,
 * other blocks C3h until written. With `wrap`, offsets past it land on
 * offset % wrap, as on a fake card that ignores its high address bits;
 * `map` can send any other block somewhere else.
 */
function sparseCard(container, bytes, wrap, map = (b) => b) {
  const pages = new Map();
  const at = (i) => {
    i = wrap ? i % wrap : i;
    return map(Math.floor(i / BLOCK)) * BLOCK + (i % BLOCK);
  };
  const get = (i) => {
    i = at(i);
    if (i < container.length) return container[i];
    return pages.get(i >> 9)?.[i & 511] ?? 0xc3;
  };
  const set = (i, v) => {
    i = at(i);
    if (i < container.length) return void (container[i] = v);
    let p = pages.get(i >> 9);
    if (!p) pages.set(i >> 9, (p = new Uint8Array(BLOCK).fill(0xc3)));
    p[i & 511] = v;
  };
  const image = new Proxy({}, {
    get: (_, k) => (k === "length" ? bytes : typeof k === "string" && /^\d+$/.test(k) ? get(Number(k)) : undefined),
    set: (_, k, v) => (set(Number(k), v), true),
  });
  const untouched = () => [...pages.values()].every((p) => p.every((b) => b === 0xc3));
  // The block a write to logical block B lands on.
  const physical = (b) => Math.floor(at(b * BLOCK) / BLOCK);
  return { image, untouched, physical };
}

/**
 * An SdSpi card on IMAGE whose CSD gives BLOCKS. It records the block each
 * CMD24 addresses (log.writes) and the block each accepted one lands on
 * (log.landed, through `physical`), and the block of each CMD17; byte
 * addresses are divided down on SDSC. `faults` can refuse the Nth CMD24
 * (`failWrite(n)`, from 0), refuse a read (`failRead(block)`) and corrupt a
 * read (`corrupt(block)`). `csdV1` gives a v1 CSD whatever the addressing.
 */
function card(image, blocks, log, { highCapacity = true, faults = {}, physical = (b) => b, csdV1 = !highCapacity } = {}) {
  const sd = new SdSpi({ image, highCapacity });
  sd.makeCsd = () => csdFor(blocks, !csdV1);
  const block = (arg) => (highCapacity ? arg : arg / BLOCK);
  const handle = sd.handleCommand.bind(sd);
  sd.handleCommand = (c) => {
    if (c.cmd === 24) {
      const n = log.writes.length;
      log.writes.push(block(c.arg));
      if (faults.failWrite?.(n)) {
        sd.pendingResponse = [0x40]; // a parameter error: no data phase
        sd.delayBytes = 1;
        return;
      }
      log.landed.push(physical(block(c.arg)));
    }
    if (c.cmd === 17) {
      log.reads.push(block(c.arg));
      if (faults.failRead?.(block(c.arg))) {
        sd.pendingResponse = [0x40];
        sd.delayBytes = 1;
        return;
      }
    }
    handle(c);
  };
  const read = sd.readBlock.bind(sd);
  sd.readBlock = (arg) => {
    const payload = read(arg);
    if (faults.corrupt?.(block(arg))) payload[7] ^= 0x40;
    return payload;
  };
  return sd;
}

/**
 * Run the program to its RST 00h. `cardOf(log, m)` makes a card (or null for
 * none); `answers` maps a prompt's words to the keys that answer it, each a
 * code or { key, before(m) }. KEYS is ended with AD; any other prompt not
 * listed is answered GO.
 */
function run({ cardOf = () => null, answers = {}, rtc = true, quick = true } = {}) {
  const log = { writes: [], landed: [], reads: [] };
  const m = new Machine({ rom, symbols: new Map(), tms: true, matrix: true, glcd: true, rtc, clock: new Date(2026, 0, 1, 12, 0, 0) });
  m.newCard = () => (m.sd = cardOf(log, m));
  m.newCard();
  for (let i = 0; i < diag.image.length; i += 1) m.write(LOAD + i, diag.image[i]);
  if (quick) m.write(diag.symbols.get("QUICK"), 1);
  // The program asks on the LCD before it sends anything, then with "# " lines.
  const prompts = /^# (Fit the card|SD8 press 8|SD9 pull|SD9 put|KEYS press|Done)/;
  let answered = 0;
  let seen = -1;
  let asked = [];
  const pending = [];
  const base = m.tec1g.ioHandlers.read;
  m.tec1g.ioHandlers.read = (port) => {
    if ((port & 0xff) !== KEYQ) return base(port);
    if (!pending.length) {
      if (m.serial.length !== seen) {
        // Only when more has been sent: polls come thousands of times.
        seen = m.serial.length;
        asked = ["(capture)", ...m.serialText().split("\r\n").filter((l) => prompts.test(l))];
      }
      if (asked.length <= answered) return 0xff;
      const prompt = asked[answered++];
      const all = { "KEYS press": [AD], ...answers };
      const word = Object.keys(all).find((w) => prompt.includes(w));
      pending.push(...(word ? all[word] : [GO]));
    }
    let k = pending.shift();
    if (typeof k === "object") {
      k.before?.(m);
      k = k.key;
    }
    return k;
  };
  m.runUntil(() => m.pc === stub.symbols.MONRST, 2_000_000_000, "the program's RST 00h");
  const text = m.serialText();
  const lines = new Map();
  for (const line of text.split("\r\n")) {
    const r = /^([A-Z0-9]+) (PASS|WARN|FAIL|SKIP)(?: (.*))?$/.exec(line);
    if (r) lines.set(r[1], { status: r[2], detail: r[3] ?? "" });
  }
  return { m, text, lines, log };
}

/** Fields of a result line as an object; a word with no "=" maps to true. */
const fields = (detail) => Object.fromEntries(detail.split(" ").map((f) => (f.includes("=") ? f.split(/=(.*)/s).slice(0, 2) : [f, true])));

/** SD8's rule: every write addressed a block from the container's end to
 *  the one before the card's last (BLOCKS - 2), never blocks 0-7; none landed
 *  outside that range either, but on the blocks `landedOk` lists; and blocks
 *  0-7 and every volume block are byte-identical to BEFORE. */
function assertSafe(log, image, before, containerBlocks, blocks, landedOk = []) {
  const top = blocks - 2;
  for (const b of log.writes) assert.ok(b >= 8 && b >= containerBlocks && b <= top, `block ${b} addressed`);
  for (const b of log.landed) assert.ok((b >= containerBlocks && b <= top) || landedOk.includes(b), `a write landed on block ${b}`);
  const n = containerBlocks * BLOCK;
  for (let i = 0; i < n; i += 1) if (image[i] !== before[i]) assert.fail(`byte ${i} of the container changed`);
}

const SD_PULL = [{ key: GO, before: (m) => (m.sd = null) }];
const SD_BACK = [{ key: GO, before: (m) => m.newCard() }];
const SD9 = { "SD9 pull": SD_PULL, "SD9 put": SD_BACK };

test("a starter card passes every check, and SD8 leaves the card as it was", SLOW, () => {
  const { image, containerBlocks } = starterCard();
  const before = copyOf(image);
  const blocks = image.length / BLOCK;
  const press = (row, col, down) => ({ key: 0xff, before: (m) => m.tec1g.applyMatrixKey(row, col, down) });
  const { m, text, lines, log } = run({
    cardOf: (log) => card(image, blocks, log),
    answers: { "SD8 press 8": WRITE, ...SD9, "KEYS press": [0x05, press(3, 4, true), 0xff, press(3, 4, false), 0xff, AD] },
  });
  assert.match(text, new RegExp(`^TEC1G-DIAG 1\\.0 image=${diag.id} bytes=${diag.bytes} sp=087E\r\n`));
  const expect = {
    PASS: ["SHAD", "SD1", "SD2", "SD3", "SD4", "SD5", "SD6", "SD7", "SD8", "SD9", "RAM", "PROT", "CLK", "VDP", "LCD", "GLCD", "RTC", "KEYS"],
    // Debug80 delivers the VDP's frame interrupt as an NMI.
    SKIP: ["INT"],
  };
  for (const [status, ids] of Object.entries(expect)) for (const id of ids) assert.equal(lines.get(id)?.status, status, `${id} ${JSON.stringify(lines.get(id))}`);
  assert.match(text, /\r\nSUMMARY pass=18 warn=0 fail=0 skip=1\r\n/);
  // SHAD runs first, before any SD access.
  assert.ok(text.indexOf("SHAD PASS") < text.indexOf("SD1 "));
  assert.match(lines.get("SHAD").detail, /^convention=tecos bit0=0:rom\(0\) bit0=1:ram\(\d+\) mon3on:rom\(0\)$/);
  // The answers the model gives, and the margins against Tecos's bounds.
  assert.match(lines.get("SD2").detail, /^err=0 cmd0=1\/10 cmd8=01 r7=000001AA acmd41=2\/256 ocr=C0000000 type=SDHC counted=0$/);
  assert.match(lines.get("SD3").detail, /^r1max=\d+\/16 tokmax=\d+\/65536 acmd41=2\/256 cmd0=1\/10 reads=64 err=0$/);
  assert.equal(fields(lines.get("SD4").detail).blocks, String(blocks));
  assert.equal(fields(lines.get("SD4").detail).class, "128MB");
  assert.equal(fields(lines.get("SD7").detail).free_from, String(containerBlocks));
  assert.equal(fields(lines.get("SD9").detail).out_read, "5", "a read with no card is SDECMD");
  assert.equal(fields(lines.get("SD9").detail).out_init, "1", "and SDINIT's CMD0 goes unanswered");
  assert.match(lines.get("CLK").detail, /^mhz=4\.00 /);
  assert.match(lines.get("VDP").detail, /^probe=ok frame=799\d\d hz=(49\.99|50\.0\d)$/);
  assert.match(lines.get("RAM").detail, /exp0=ok exp1=ok distinct=yes$/);
  assert.match(lines.get("PROT").detail, / on=kept off=written$/);
  assert.match(text, /# KEY pad=05\r\n/);
  assert.match(text, /# KEY matrix row=3 bit=4 code=28\r\n/);
  assert.equal(lines.get("KEYS").detail, "pad=1 matrix=1");
  // SD8: the read-only probe read each power of two before any write, and
  // the writes came in order: the first free block, the powers of two, the
  // middle, the run of 32, the last.
  const free0 = containerBlocks;
  const freeL = blocks - 2;
  const pow = [16384, 32768, 65536, 131072];
  const middle = free0 + Math.floor((freeL - free0) / 2);
  const order = [free0, ...pow, middle, ...Array.from({ length: 32 }, (_, i) => free0 + i), freeL];
  assert.deepEqual(log.writes.filter((_, i) => i % 2 === 0), order);
  // Compare the byte views directly.
  // Two more full card copies would
  // exceed the test memory budget.
  assert.equal(Buffer.compare(image, before), 0, "the card is unchanged");
  assertSafe(log, image, before, containerBlocks, blocks);
  for (const b of log.writes) assert.ok(b < blocks - 1, `block ${b} is before the last`);
  // MON3's state is back: the latch, its user vectors, and no unknown call.
  assert.equal(m.read(0x0880), 0x01, "the stub's latch copy");
  assert.equal(m.sysCtrl, 0x01, "the latch itself");
  assert.equal(m.read(0x0892) | m.read(0x0893) | m.read(0x0894) | m.read(0x0895), 0);
  assert.equal(m.read(0x0886), 0, "no MON3 call the stub lacks");
  assert.deepEqual(m.violations, []);
});

test("a card that wraps at 1 GiB is caught by the probe as well", SLOW, () => {
  const { image: container, containerBlocks } = starterCard(0);
  const before = copyOf(container);
  const blocks = 7580 * 1024;
  const sparse = sparseCard(container, blocks * BLOCK, 1 << 30);
  const { lines, log } = run({ cardOf: (log) => card(sparse.image, blocks, log, { physical: sparse.physical }), answers: SD9 });
  assert.match(lines.get("SD8").detail, /^alias at=2097152 probe=read-only /);
  assert.deepEqual(log.writes, []);
  assertSafe(log, container, before, containerBlocks, blocks);
  assert.equal(lines.get("SD9").status, "PASS");
});

test("a failed pattern write is reported, the block restored, and nothing low written", SLOW, () => {
  const { image, containerBlocks } = starterCard();
  const before = copyOf(image);
  const faults = { failWrite: (n) => n === 0 };
  const { lines, text, log } = run({ cardOf: (log) => card(image, image.length / BLOCK, log, { faults }), answers: { "SD8 press 8": WRITE, ...SD9 } });
  assert.match(text, new RegExp(`# SD8 block ${containerBlocks} pattern=write:05 restore=ok tries=1 `));
  assert.equal(lines.get("SD8").status, "FAIL");
  assert.match(lines.get("SD8").detail, /^blocks=\d+ fail=1 /);
  assertSafe(log, image, before, containerBlocks, image.length / BLOCK);
  assert.equal(Buffer.compare(image, before), 0, "the restore put the block back");
});

test("AD between blocks stops SD8 cleanly, each block put back first", SLOW, () => {
  const { image, containerBlocks } = starterCard();
  const before = copyOf(image);
  const { lines, log } = run({ cardOf: (log) => card(image, image.length / BLOCK, log), answers: { "SD8 press 8": [...WRITE, 0xff, 0xff, AD], ...SD9 } });
  assert.equal(lines.get("SD8").status, "SKIP");
  assert.match(lines.get("SD8").detail, /^reason=user-abort blocks=3 fail=0 /);
  assert.equal(log.writes.length, 6, "three blocks, each written and put back");
  assertSafe(log, image, before, containerBlocks, image.length / BLOCK);
  assert.equal(Buffer.compare(image, before), 0);
});

/** Run a starter card with OPTIONS for card() and answer SD8 with 8 then GO;
 *  the card, its copy from before and the run. */

