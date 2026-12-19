// Shell stage 2: SHELL.SVC's CD on four equal drives, the drive and volume
// in the prompt, DIR with each file's size and its cost, CLS, ECHO and
// PAUSE, a script's own drive, the shell's size, stacks and TPA, and the
// console read's cost with write-behind on the logged drive, and the
// starter card of four drives. Emulator evidence; each mutant is built and
// run here, one at a time.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { createContainer, descriptorAt, headerChecksum, parseContainer } from "../tools/lib/container.mjs";
import { Machine } from "./lib/machine.mjs";
import { GLCD_SVC, VDP_SVC, TEST_CLOCK, boot, romFor, standardCard, startupFile, volume, withDisplay } from "./lib/fixtures.mjs";
import { mon3Svc } from "./lib/mon3.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { MUTANTS } from "./lib/coalesce.mjs";
import { cacheState, fileBlock } from "./lib/cache-pending.mjs";
import { publicContext } from "./lib/public-caller.mjs";
import { SHELL_COM, withTransient } from "./lib/transient.mjs";
import { SHELL, at, code, find, owners, pageOf, romMutant, shellCard, shellMachine, shellVariant, word } from "./lib/shell.mjs";

const P = /\r\n\d*[A-P](:\S*)?>$/;
const sym = SHELL.symbols;
const run = (m, line) => at(m, line, { re: P });

/** The starter card's volumes on four drives: SYSTEM A:, WORK B:, PROJECTS C:, GAMES and SPARE on none. */
const four = ({ drives = 4 } = {}) =>
  createContainer(
    [
      { geometry: "G1M", label: "SYSTEM", mount: "A" },
      { geometry: "G8M", label: "WORK", mount: "B" },
      { geometry: "G1M", label: "PROJECTS", mount: "C" },
      { geometry: "G1M", label: "GAMES" },
      { geometry: "G1M", label: "SPARE" },
    ],
    drives ? { drives } : {},
  );
const script = (...lines) => Buffer.from(lines.map((l) => `${l}\r\n`).join("") + "\x1a", "latin1");

/** A four-drive card with the shell, FILES on A:, and STARTUP's lines after SHELL.SVC; SHELL a variant's file. */
function machine({ files = {}, startup = [], shell, image = four(), opts = {} } = {}) {
  shellCard(files, { startup: ["SHELL.SVC", ...startup], image, ...(shell ? { shell } : {}) });
  return shellMachine(image, opts);
}

/** A four-drive card whose shell is A:SHELL.COM, FILES on A:, and STARTUP's lines after SHELL.COM. */
function transientMachine({ files = {}, startup = [], opts = {} } = {}) {
  const image = four();
  shellCard(files, { image, startup: [] });
  return shellMachine(withTransient(image, ...startup), opts);
}

/** How often M's PC is at PC while F runs, where TEST holds. */
function hits(m, pc, f, test = () => true) {
  let n = 0;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === pc && test()) n += 1;
    return step();
  };
  try {
    f();
  } finally {
    m.step = step;
  }
  return n;
}

/** Whether the line and all it started are done: no piece, script or startup file left. */
function quiet(m, s = sym) {
  const p = pageOf(m);
  return !m.read(m.sym("SOPEN")) && (!p || word(m, p + s.LPOS) === 0); // no script open in the ROM, no piece left in the shell
}
/** Type LINE and run until it and every line it started are done. */
function runAll(m, line, s) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => m.ready() && quiet(m, s) && P.test(m.text(m.mark)), 900_000_000, line);
  return m.text(m.mark);
}

/** The card refusing every block write while the flag's on is true. */
function refusing(m) {
  const sd = m.sd;
  const commit = sd.commitWrite.bind(sd);
  const f = { on: false };
  sd.commitWrite = () => {
    if (!f.on) return commit();
    sd.writeState = null;
    sd.pendingResponse = [0x0d, 0xff];
    sd.delayBytes = 1;
  };
  return f;
}

// --- S2-6 CD -----------------------------------------------------------------

test("S2-6 cd name", () => {
  const m = machine();
  assert.match(run(m, "CD GAMES"), /CD GAMES\r\r\nA:GAMES>$/, "on the current drive, A: included, shown by the prompt alone");
  assert.equal(code(m), 0);
  run(m, "B:");
  assert.match(run(m, "cd spare"), /cd spare\r\r\nB:SPARE>$/, "folded, on B:");
});

test("S2-6 cd drive name", () => {
  const m = machine();
  assert.match(run(m, "CD D:SPARE"), /\r\nD:SPARE\r\nA:SYSTEM>$/, "D: changed, the logged drive kept");
  assert.equal(code(m), 0);
  assert.match(run(m, "CD ?"), /SPARE +D:/);
});

test("S2-6 cd shows", () => {
  const m = machine();
  assert.match(run(m, "CD"), /\r\nA:SYSTEM\r\nA:SYSTEM>$/, "CD alone");
  assert.match(run(m, "CD C:"), /\r\nC:PROJECTS\r\nA:SYSTEM>$/, "CD C:");
  assert.match(run(m, "CD D:"), /\r\nD:\r\nA:SYSTEM>$/, "a drive with no volume");
  assert.equal(code(m), 0);
});

test("S2-6 cd list", () => {
  const m = machine();
  const t = run(m, "CD ?");
  assert.match(t, /\r\nSYSTEM +A:\r\nWORK +B:\r\nPROJECTS +C:\r\nGAMES *\r\nSPARE *\r\nA:SYSTEM>$/, "each volume in table order, with its drive");
  assert.equal(code(m), 0);
});

test("S2-6 already there", () => {
  const m = machine();
  const bentry = m.sym("BENTRY");
  const resets = (line) => hits(m, bentry, () => run(m, line), () => m.cpu.cpu.c === 37);
  assert.equal(resets("CD SYSTEM"), 0, "the volume already there: no BDOS 37");
  assert.match(m.text(m.mark), /CD SYSTEM\r\r\nA:SYSTEM>$/);
  assert.equal(code(m), 0);
  assert.equal(resets("CD C:GAMES"), 1, "a mount: one BDOS 37");
});

test("S2-6 on another drive", () => {
  const m = machine();
  run(m, "B:");
  assert.match(run(m, "CD SYSTEM"), /\r\nSYSTEM is on A:\r\n/);
  assert.equal(code(m), 0xff00);
  assert.match(run(m, "CD"), /\r\nB:WORK\r\n/, "B: keeps its volume");
});

test("S2-6 refusals", () => {
  const m = machine();
  for (const [line, want] of [
    ["CD NOSUCH", /\r\nNOSUCH\?\r\n/],
    ["CD TOOLONGNAME1", /\r\nCD\?\r\n/],
    ["CD E:GAMES", /\r\nCD\?\r\n/],
    ["CD GAMES X", /\r\nCD\?\r\n/],
    ["CD ? X", /\r\nCD\?\r\n/],
  ]) {
    assert.match(run(m, line), want, line);
    assert.equal(code(m), 0xff00, `${line}: FF00h`);
  }
  assert.match(run(m, "CD ?"), /SYSTEM +A:\r\nWORK +B:\r\nPROJECTS +C:\r\nGAMES *\r\nSPARE *\r\n/, "nothing moved");
});

test("S2-6 cannot mount", () => {
  // With no drives field, C: has a G1M-sized vector: WORK, a G8M, cannot go there.
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "PROJECTS", mount: "C" },
    { geometry: "G8M", label: "WORK" },
  ]);
  const m = machine({ image });
  assert.match(run(m, "CD C:WORK"), /\r\nCD FAILED\r\n/);
  assert.equal(code(m), 0xff00);
  assert.match(run(m, "CD C:"), /\r\nC:PROJECTS\r\n/, "C: keeps its volume");
});

test("S2-6 cd a:", () => {
  const m = machine();
  run(m, "B:");
  assert.match(run(m, "CD A:WORK"), /\r\nWORK is on B:\r\n/);
  run(m, "CD B:GAMES");
  assert.match(run(m, "CD A:WORK"), /\r\nA:WORK\r\n/);
  assert.match(run(m, "SAY"), /\r\nSAY\?\r\n/, "a command on SYSTEM is gone with it");
  run(m, "CD A:SYSTEM");
  assert.doesNotMatch(run(m, "SAY"), /SAY\?/, "and back");
});

test("S2-6 cd a: and reset", () => {
  const image = four();
  const m = machine({ image });
  run(m, "CD A:GAMES");
  m.reset();
  m.runUntil(() => m.ready() && /\r\nA:GAMES>$/.test(m.text(m.mark)), 900_000_000, "the prompt after the reset");
  assert.equal(pageOf(m), 0, "a recognised reset keeps GAMES on A:, which has no SHELL.SVC");
  assert.match(m.text(m.mark), /\r\nA:GAMES>$/, "the bare prompt, with its volume as the shell's has it");
  // Power off and on: the card's own drives, and the shell again.
  const { rom, symbols } = romFor();
  const n = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK });
  n.runUntil(() => n.ready() && /\r\nA:SYSTEM>$/.test(n.text(0)), 900_000_000, "the prompt after power on");
  assert.ok(pageOf(n) > 0, "the shell installed");
});

/** CD alone after CD ?, under SHELL (a variant's file): its text. */
function cdAfterList(shell) {
  const m = machine({ shell });
  run(m, "CD ?");
  return run(m, "CD");
}

test("S2-6 cd after cd ?", () => {
  assert.match(cdAfterList(), /^CD\r\r\nA:SYSTEM\r\nA:SYSTEM>$/, "d:NAME alone, no list");
});

// --- S2-4's CD row: a mount whose flush fails --------------------------------

test("S2-4 cd refused on a failed flush", () => {
  const main = romFor().symbols.get("MAINLOOP");
  // WR writes 32 records to A:, logged and so held behind, and returns with
  // no warm boot; the card refuses from its return, so the lines are kept.
  const wr = Uint8Array.from([0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x06, 32,
    0xc5, 0x11, 0x5c, 0x00, 0x0e, 21, 0xcd, 0x05, 0x00, 0xc1, 0x10, 0xf4, 0xc3, main & 0xff, main >> 8]);
  const m = machine({ files: { "WR.COM": wr } });
  const f = refusing(m);
  m.mark = m.output.length;
  m.type("WR W.DAT\r");
  m.runUntil(() => m.pc === main, 400_000_000, "WR's return");
  f.on = true;
  m.runUntil(() => m.ready() && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 400_000_000, "the prompt");
  assert.match(run(m, "CD D:SPARE"), /\r\nCD FAILED\r\n/);
  assert.equal(code(m), 0xff00);
  f.on = false;
  assert.match(run(m, "CD D:"), /\r\nD:\r\n/, "D: keeps its volume, none");
});

// --- S2-7 CD in scripts, and the script's drive ------------------------------

test("S2-7 cd of the script's drive", () => {
  const m = machine({ files: { "G.CMD": script("CD A:GAMES", "ECHO after", "CD D:GAMES", "ECHO done") } });
  const t = runAll(m, "G.CMD");
  assert.match(t, /CD\?\r\n[\s\S]*after\r\n[\s\S]*D:GAMES\r\n[\s\S]*done\r\n/, "refused, and the script goes on");
  assert.match(run(m, "CD"), /\r\nA:SYSTEM\r\n/);
});

/** A script of more than one record that changes drive: what of it runs, under the shell, on ROM (a mutant's image and symbols). */
function driveChangeScript(rom) {
  const lines = ["ECHO one", "B:", ...Array.from({ length: 4 }, (_, i) => `; ${"-".repeat(60)} ${i}`), "ECHO two", "A:"];
  const m = machine({ files: { "S.CMD": script(...lines) }, opts: rom ?? {} });
  return runAll(m, "S.CMD");
}

test("S2-7 drive change in a script", () => {
  const t = driveChangeScript();
  assert.match(t, /one\r\n[\s\S]*B:WORK>[\s\S]*two\r\n[\s\S]*A:SYSTEM>$/, "every line from the script's own drive");
});

test("S2-7 mutant: M5, the script's FCB left on drive 0, reads its next record from the new drive", () => {
  // CMDSCR's JR NZ,CMDS1 made JR: a NAME.CMD with no drive keeps drive 0.
  const rom = romMutant((b, at) => { b[find(b, at("CMDSCR"), [0x7e, 0xb7, 0x20, null], 24) + 2] = 0x18; });
  assert.doesNotMatch(driveChangeScript(rom), /two\r\n/);
});

test("S2-7 mutant: without the script-drive refusal, CD of the script's own drive is taken", () => {
  // RCDNAM's JP Z,BADCMD after CP B made NOPs.
  const rom = romMutant((b, at) => {
    const i = find(b, at("RCDNAM"), [0xb8, 0xca, null, null], 32);
    b.fill(0, i + 1, i + 4);
  });
  const m = machine({ files: { "G.CMD": script("CD A:GAMES", "ECHO after") }, opts: rom });
  m.mark = m.output.length;
  m.type("G.CMD\r");
  m.runUntil(() => m.ready() && P.test(m.text(m.mark)), 900_000_000, "the script");
  assert.doesNotMatch(m.text(m.mark), /CD\?/);
});

test("S2-7 cd in startup", () => {
  const image = four();
  shellCard({}, { image, startup: ["SHELL.SVC", "CD C:GAMES", "ECHO after"] });
  const m = shellMachine(image, { noWait: true });
  m.runUntil(() => m.ready() && quiet(m) && P.test(m.text(0)), 900_000_000, "the startup file's end");
  assert.match(m.text(0), /C:GAMES\r\n[\s\S]*after\r\n/);
});

// --- S2-8 The prompt -----------------------------------------------------------

test("S2-8 prompt", () => {
  const m = machine();
  assert.match(m.text(0), /\r\nA:SYSTEM>$/, "the first prompt");
  run(m, "B:");
  run(m, "CD GAMES");
  assert.match(m.text(m.mark), /\r\nB:GAMES>$/);
  // A drive with no volume: its label blank in the ROM's table (ABI 5.6).
  for (let i = 0; i < 11; i += 1) m.write(m.sym("RLBL") + 11 + i, 0x20);
  assert.match(run(m, ""), /\r\nB:>$/, "d:>");
});

test("S2-8 bare prompt", () => {
  const image = four();
  shellCard({}, { image, startup: [] });
  const m = shellMachine(image);
  assert.match(m.text(0), /\r\nA:SYSTEM>$/, "with no shell, the ROM's prompt, the same from ABI 5.6");
  assert.match(run(m, "B:"), /\r\nB:WORK>$/);
});

/** TN_DESC's calls through four commands and their prompts, and through CD alone, on SHELL (a variant's file). */
function describes(shell, opts = {}) {
  const m = machine({ shell, opts });
  const at = m.sym("VSDSC");
  const prompts = hits(m, at, () => ["ECHO a", "", "B:", "DIR"].forEach((l) => run(m, l)));
  const cd = hits(m, at, () => run(m, "CD"));
  return { prompts, cd };
}

test("S2-8 labels not read at each prompt", () => {
  // CD alone is the ROM's, which reads the five and is refused the sixth;
  // it mounts nothing, so the prompt after it keeps the labels it holds.
  assert.deepEqual(describes(), { prompts: 0, cd: 6 }, "none at a prompt, the ROM keeping its labels; CD alone reads the five and is refused the sixth index");
});

// --- S2-9 DIR with sizes ------------------------------------------------------

// SP: makes the FCB's file and writes its record 1000 by BDOS 34, then
// closes it: a sparse file. S35: BDOS 35 on the FCB, its result left at
// 007Dh.
const SP = Uint8Array.from([0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x21, 0xe8, 0x03, 0x22, 0x7d, 0x00, 0xaf, 0x32, 0x7f, 0x00,
  0x11, 0x5c, 0x00, 0x0e, 34, 0xcd, 0x05, 0x00, 0x11, 0x5c, 0x00, 0x0e, 16, 0xcd, 0x05, 0x00, 0xc9]);
const S35 = Uint8Array.from([0x11, 0x5c, 0x00, 0x0e, 35, 0xcd, 0x05, 0x00, 0xc9]);
const bdos35 = (m, name) => (run(m, `S35 ${name}`), m.read(0x7d) | (m.read(0x7e) << 8) | (m.read(0x7f) << 16));
/**
 * DIR's rows as [name.type, size], past the pager's [more] and its erasing.
 * A row is twenty columns: the name in twelve, the size in eight. A line
 * that looks like a row and isn't that wide fails here, so no row is lost.
 */
function rows(t) {
  const found = [];
  for (const l of t.replaceAll("[more]\r      \r", "").split(/\r\n|\r/)) {
    const spaced = /^[^:>\x00-\x1f]*\S[^:>\x00-\x1f]* +\d+$/.test(l);
    const touching = /^[^ .:>\x00-\x1f]{1,8}\.[^ .:>\x00-\x1f]{3}\d+$/.test(l);
    if (!spaced && !touching) continue;
    assert.equal(l.length, 20, `a row's width: ${JSON.stringify(l)}`);
    assert.match(l.slice(12), /^ *\d{1,8}$/, "the size's eight columns");
    found.push([l.slice(0, 12).trimEnd(), +l.slice(12)]);
  }
  return found;
}

/** Type LINE and run to the prompt, answering each [more] with a space. */
function listing(m, line) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  const more = () => /\[more\]$/.test(m.text(m.mark));
  for (;;) {
    m.runUntil(() => (m.waitingForInput() && more()) || (m.ready() && P.test(m.text(m.mark))), 20_000_000_000, line);
    if (!more()) return m.text(m.mark);
    const len = m.output.length;
    m.type(" ");
    m.runUntil(() => m.output.length > len + 12, 400_000_000, "[more]");
  }
}

/** The starter card's A: files under the shell, a sparse file and BIG.DAT of four G8M entries on B:. */
function sized(shell) {
  const image = four();
  const a = volume(image, "A");
  const starter = new Uint8Array(readFileSync(new URL("../dist/starter.img", import.meta.url)));
  const s = volume(starter, "A");
  for (const f of s.list()) a.write(f.name, s.read(f.name));
  volume(image, "B").write("BIG.DAT", new Uint8Array(100 * 1024).fill(2));
  const m = machine({ image, files: { "SP.COM": SP, "S35.COM": S35 }, shell });
  run(m, "SP X.DAT");
  return m;
}

test("S2-9 sizes are bdos 35's", () => {
  const m = sized();
  const t = listing(m, "DIR");
  const list = rows(t);
  assert.ok(list.length > 15, `${list.length} rows`);
  for (const [name, size] of list) assert.equal(size, bdos35(m, name) * 128, name);
  assert.deepEqual(rows(run(m, "DIR X.DAT")), [["X.DAT", 128128]], "the sparse file");
  assert.equal(bdos35(m, "X.DAT") * 128, 128128);
  assert.deepEqual(rows(run(m, "DIR B:BIG.DAT")), [["BIG.DAT", 102400]], "four G8M entries");
});

// BDOS 35 sizes a marked file only in the legacy engine now, so M4 is
// built on a shell held in that engine: one that finds no room for the table.
const LEGACY = ["  ld hl,($0006)\n", "  ld hl,$223F\n"];

test("S2-9 mutant: the marks pass left out sizes the sparse file and BIG.DAT from their first entries", async () => {
  const v = await shellVariant([["  or (hl)        ; marked\n  ld (hl),a      ; set", "  or (hl)        ; marked\n  nop"]]);
  const m = sized(v.file);
  assert.notDeepEqual(rows(run(m, "DIR X.DAT")), [["X.DAT", 128128]]);
  assert.notDeepEqual(rows(run(m, "DIR B:BIG.DAT")), [["BIG.DAT", 102400]]);
});

test("S2-9 summary", () => {
  const m = sized();
  const t = listing(m, "DIR");
  const list = rows(t);
  // After [more] the pager returns to column 0 with a CR alone.
  const sum = /\r\n?(\d+) files, (\d+) bytes\r\n/.exec(t);
  assert.ok(sum, t.slice(-120));
  assert.deepEqual([+sum[1], +sum[2]], [list.length, list.reduce((s, [, n]) => s + n, 0)], "the count and the rows' sum");
  assert.match(run(m, "DIR X.DAT"), /\r\n1 file, 128128 bytes\r\n/, "singular for one");
});

test("S2-9 free", () => {
  const m = sized();
  assert.match(listing(m, "DIR"), /\r\n\d+ free on A:SYSTEM\r\n/);
  // B: as the PC wrote it, untouched since: BDOS 46's records times 128 are the card's free blocks.
  const free = /\r\n(\d+) free on B:WORK\r\n/.exec(run(m, "DIR B:BIG.DAT"));
  assert.ok(free, "the drive's volume");
  assert.equal(+free[1], volume(m.sdImage, "B").freeBytes(), "the card's free bytes");
});

/** WORK on B: with F00.DAT to F29.DAT of 200 bytes, a hidden HID.SYS and BIG.DAT of 100 KiB. */
function onB() {
  const image = four();
  const b = volume(image, "B");
  for (let i = 0; i < 30; i += 1) b.write(`F${String(i).padStart(2, "0")}.DAT`, new Uint8Array(200).fill(1));
  b.write("HID.SYS", new Uint8Array(300), { system: true });
  b.write("BIG.DAT", new Uint8Array(100 * 1024).fill(2));
  return machine({ image });
}

test("S2-9 pattern and drive", () => {
  const m = onB();
  const t = run(m, "DIR b:f1?.dat");
  assert.equal(rows(t).length, 10);
  assert.ok(rows(t).every(([n, s]) => /^F1\d\.DAT$/.test(n) && s === 256), t);
  assert.match(t, /\r\n10 files, 2560 bytes\r\n/);
});

test("S2-9 hidden", () => {
  const m = onB();
  assert.match(run(m, "DIR B:HID.SYS"), /\r\n0 files, 0 bytes\r\n/, "a SYS file is passed over");
  assert.ok(!rows(listing(m, "DIR B:*.*")).some(([n]) => n === "HID.SYS"));
});

test("S2-9 no file", () => {
  const m = machine();
  assert.match(run(m, "DIR *.ZZZ"), /\r\n0 files, 0 bytes\r\n[\d,]+ free on A:/);
  assert.equal(code(m), 0, "an empty listing succeeds");
  assert.match(run(m, "DIR C:"), /\r\n0 files, 0 bytes\r\n[\d,]+ free on C:/, "an empty drive");
});

test("S2-9 dir /w", () => {
  // The wide listing is SHELL.COM's: the resident shell hands DIR /W to a
  // ROM that no longer lists.
  const m = transientMachine();
  const t = run(m, "dir /w");
  assert.match(t, /^dir \/w\r\r\n\S+\.\S+ \S+/, "the wide listing: names packed, a space apart");
  assert.doesNotMatch(t, /free/, "no sizes and no free space");
  assert.equal(rows(t).length, 0);
  assert.match(run(m, "DIR /X"), /\r\nDIR\?\r\n/, "another switch refused");
});

test("S2-9 more", () => {
  const m = onB();
  m.mark = m.output.length;
  m.type("DIR B:\r");
  m.runUntil(() => /\[more\]$/.test(m.text(m.mark)), 400_000_000, "[more]");
  const before = rows(m.text(m.mark)).length;
  m.type(" ");
  m.runUntil(() => m.ready() && P.test(m.text(m.mark)), 400_000_000, "the end");
  assert.ok(before >= 20 && before < 31, `${before} rows before [more]`);
  assert.match(m.text(m.mark), /\r\n31 files, /);
});

test("S2-9 bare dir", () => {
  const image = four();
  shellCard({ "SHELL.COM": SHELL_COM }, { image, startup: [] });
  const m = shellMachine(image);
  assert.match(run(m, "DIR"), /^DIR\r\r\nDIR\?\r\n/, "with no shell the ROM has no DIR of its own");
  const t = run(m, "A:SHELL.COM DIR /W");
  assert.match(t, /^A:SHELL\.COM DIR \/W\r\r\n\r\n\S+\.\S+ \S+/, "with no shell, SHELL.COM's DIR /W run by name: names packed");
  assert.doesNotMatch(t, /free/);
  assert.equal(rows(t).length, 0);
});

// The timed rows, DIR against DIR /W on a G8M, are in dir-cost.test.mjs with
// their two cost controls.

// --- S2-10 CLS, ECHO and PAUSE ------------------------------------------------

test("S2-10 cls", () => {
  // CLS is SHELL.COM's: it clears and calls TN_FRESH, so the ROM prints no
  // line end before the next prompt, which lands on the top row.
  const m = transientMachine({ files: { "VDP.SVC": VDP_SVC }, startup: ["VDP.SVC"], opts: { tms: true, matrix: true, glcd: false } });
  m.runUntil(() => m.ready() && quiet(m) && m.read(m.sym("CONMOD")) === 1, 900_000_000, "the VDP console");
  run(m, "ECHO one");
  run(m, "ECHO two");
  assert.ok(m.screen().filter((l) => l.trim()).length > 3);
  at(m, "CLS", { re: /A:SYSTEM>$/ });
  const after = m.screen().filter((l) => l.trim());
  assert.equal(after.length, 1, JSON.stringify(after));
  assert.match(after[0], /A:SYSTEM>/, "the VDP's screen holds the prompt alone");
  // GLCD.SVC's GLCD and the ROM's LCD.
  for (const [display, startup, screen] of [["glcd", ["GLCD.SVC"], (n) => n.glcdScreen()], ["lcd", [], (n) => n.lcdScreen()]]) {
    const n = transientMachine({ files: { "GLCD.SVC": GLCD_SVC }, startup, opts: { matrix: true, glcd: true, noWait: true } });
    n.runUntil(() => n.ready() && quiet(n) && n.consoleDisplay() === display && owners(n).length === startup.length, 900_000_000, `the ${display} console`);
    n.typeMatrix("ECHO one\r");
    n.runUntil(() => n.ready(), 400_000_000, "ECHO");
    n.typeMatrix("CLS\r");
    n.runUntil(() => n.ready() && quiet(n), 400_000_000, "CLS");
    const scr = screen(n).filter((l) => l.trim());
    assert.equal(scr.length, 1, JSON.stringify(scr));
    assert.match(scr[0], /A:SYSTEM>/, `the ${display}'s screen holds the prompt alone`);
  }
});

/** ECHO's text under SHELL (a variant's file). */
const echo = (shell) => run(machine({ shell }), "ECHO Hello, World");

test("S2-10 echo", () => {
  assert.match(echo(), /\r\nHello, World\r\nA:SYSTEM>$/, "the text as typed");
  assert.equal(code(machine()), 0);
});

test("S2-10 mutant: MF, BUILTIN folding the whole piece, puts ECHO's text in upper case", async () => {
  const v = await shellVariant([["  call FOLDW     ; the word, upper case", "  call FOLD      ; the word, upper case"]]);
  assert.match(echo(v.file), /HELLO, WORLD/);
});

/** P.CMD's PAUSE (TEXT after it if given) then ECHO two, answered with KEY: the text and the code. */
function pause(key, { text = "", shell } = {}) {
  const m = machine({ files: { "P.CMD": script("ECHO one", `PAUSE${text}`, "ECHO two") }, shell });
  m.mark = m.output.length;
  m.type("P.CMD\r");
  const prompt = text ? new RegExp(`${text.trim()}$`) : /\[more\]$/;
  m.runUntil(() => prompt.test(m.text(m.mark)), 400_000_000, "PAUSE");
  m.type(key);
  m.runUntil(() => m.ready() && quiet(m, shell ? undefined : sym) && P.test(m.text(m.mark)), 900_000_000, "after PAUSE");
  return { text: m.text(m.mark), code: code(m) };
}

test("S2-10 pause", () => {
  const r = pause("x");
  assert.match(r.text, /one\r\n[\s\S]*PAUSE[\s\S]*\[more\][\s\S]*two\r\nA:SYSTEM>$/, "[more], then any key goes on");
  assert.equal(r.code, 0);
  assert.match(pause("x", { text: " Change the card" }).text, /\r\nChange the card[\s\S]*two\r\n/, "PAUSE text shows the text");
});

test("S2-10 pause ^C", () => {
  const r = pause("\x03");
  assert.doesNotMatch(r.text, /two/, "the script ends");
  assert.equal(r.code, 0xff00);
});

test("S2-10 mutant: MP, PAUSE ignoring ^C, runs the script's next line", () => {
  // The ROM's PAUSE: CP 3 after its key made CP FFh.
  const rom = romMutant((b, at) => { b[find(b, at("PAU1"), [0xfe, 0x03, 0xc2], 24) + 1] = 0xff; });
  const m = machine({ files: { "P.CMD": script("PAUSE", "ECHO two") }, opts: rom });
  m.mark = m.output.length;
  m.type("P.CMD\r");
  m.runUntil(() => /\[more\]$/.test(m.text(m.mark)), 400_000_000, "PAUSE");
  m.type("\x03");
  m.runUntil(() => m.ready() && quiet(m) && P.test(m.text(m.mark)), 900_000_000, "after ^C");
  assert.match(m.text(m.mark), /two\r\n/);
});

test("S2-10 tail upper case", () => {
  // TL copies its tail at 0080h to 4000h.
  const TL = Uint8Array.from([0x21, 0x80, 0x00, 0x11, 0x00, 0x40, 0x01, 0x80, 0x00, 0xed, 0xb0, 0xc9]);
  const m = machine({ files: { "TL.COM": TL } });
  run(m, "tl hello World");
  const tail = String.fromCharCode(...Array.from({ length: m.read(0x4000) }, (_, i) => m.read(0x4001 + i)));
  assert.equal(tail, " HELLO WORLD", "a program's tail as the ROM folds it");
});

// --- S2-11 SHELL.SVC's size, stacks, the TPA and the console read's cost -------

const extra = (svc) => svc.file[8] | (svc.file[9] << 8);
const pages = (svc) => Math.ceil((svc.image + extra(svc)) / 256);

test("S2-11 size", (t) => {
  // Eight pages after the memory recovery; nine from ABI 5.6, the ROM keeping the pager, the history and the labels.
  assert.ok(pages(SHELL) <= 8, `SHELL.SVC in 8 pages: ${SHELL.image} + ${extra(SHELL)}`);
  assert.ok(SHELL.image + extra(SHELL) <= 2048);
  t.diagnostic(`image ${SHELL.image}, file ${SHELL.file.length}, extra RAM ${extra(SHELL)}, ${pages(SHELL)} pages, ${2048 - SHELL.image - extra(SHELL)} bytes of room; overlay ${SHELL.overlay.bytes} bytes in ${SHELL.overlay.records} records`);
});

test("S2-11 declared stacks", () => {
  assert.deepEqual([...SHELL.file.subarray(12, 15)], [0, 0, 0], "none: the ROM keeps the history on its own");
});

test("S2-11 own stack", () => {
  // From ABI 5.6 the labels are the ROM's, kept at cold boot, mount and
  // unmount, so no prompt walks the volumes on the shell's stack; the
  // shell's own deepest is SH13's census.
  assert.equal(sym.STKTOP - sym.STKBOT, 48, "48 bytes");
  assert.equal(sym.VW1, undefined, "no walk of its own");
});

test("S2-11 tpa figures", { timeout: 600_000 }, async () => {
  const MON3 = await mon3Svc();
  const tpa = (startup, typed = []) => {
    const m = shellMachine(shellCard({ "VDP.SVC": VDP_SVC, "MON3.SVC": MON3.file }, { startup, image: four() }), { matrix: true, tms: true, glcd: false, noWait: true });
    if (startup.includes("MON3.SVC") && startup.indexOf("MON3.SVC") < startup.length - 1) {
      m.runUntil(() => m.waitingForInput() && /MON3>$/.test(m.text(0)), 900_000_000, "MON3>");
      m.type("GO 0\r"); // leaves MON3.SVC installed, where EXIT would remove it
    }
    m.runUntil(() => m.waitingForInput() && owners(m).length >= startup.length && /(>)$/.test(m.text()), 1_500_000_000, "the services");
    for (const l of typed) {
      const n = owners(m).length;
      m.typeMatrix(`${l}\r`);
      m.runUntil(() => m.waitingForInput() && owners(m).length === n + 1, 900_000_000, l);
    }
    return { tpa: word(m, 6) - 0x100, vdp: m.read(m.sym("CONMOD")) === 1, n: owners(m).length };
  };
  // A page higher again from ABI 6.6, the ROM's LCD console's RAM in the
  // BIOS's state in place of the GLCD's; a page lower from ABI 6.5, the ROM's
  // GLCD console's RAM in the BIOS's state.
  assert.equal(tpa(["SHELL.SVC"]).tpa, 45056, "with the shell: five pages (eight, 44,288, before ABI 6.7; 44,032 at ABI 6.5)");
  assert.equal(tpa(["SHELL.SVC", "VDP.SVC"]).tpa, 44288, "and VDP.SVC, in three pages");
  assert.equal(tpa(["SHELL.SVC", "MON3.SVC"]).tpa, 40192, "and MON3.SVC");
  // The three together on a VDP board, in three orders, the VDP the console.
  for (const [startup, typed] of [[["SHELL.SVC", "VDP.SVC", "MON3.SVC"], []], [["SHELL.SVC", "MON3.SVC", "VDP.SVC"], []], [["VDP.SVC"], ["SHELL.SVC", "MON3.SVC"]]]) {
    const r = tpa(startup, typed);
    assert.deepEqual(r, { tpa: 39424, vdp: true, n: 3 }, startup.concat(typed).join(", "));
  }
});

// BDOS 11's cost under the shell, as before write-behind followed the
// logged drive: measured on the four-drive card of A: coalescing's ROM and
// TED's & stop, with the shell of that landing.
const BASE11 = { nothing: 4928, onB: 8_661_934, onA: 8_859_172 };

const QUALIFIED_POLL = (() => {
  const asset = JSON.parse(readFileSync(new URL("./fixtures/rom-qualified-shell2.json", import.meta.url), "utf8"));
  assert.equal(asset.sourceCommit, "be50c71c85af55f2a8f5132824c41a4ef2cf7fda");
  const rom = Buffer.from(asset.rom, "base64"), entries = Object.entries(asset.symbols).sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0);
  assert.equal(createHash("sha256").update(rom).digest("hex"), "a65b6e4523b5f7bab612810370ec13d4c0056deeab574acda80ef9a8e5d358d1");
  assert.equal(createHash("sha256").update(JSON.stringify(entries)).digest("hex"), "9d86c0e1825833902eacfeb749612c3d0ef2c9d73f6cc71545f52924a82210e1");
  assert.ok(!Object.hasOwn(asset.symbols, "HKDEP"));
  return Object.freeze({ rom, symbols: new Map(entries) });
})();

/** Exact shell-command intervals and 200-call subtraction, with known data first. */
function bdos11(logged, rom) {
  const N = 200;
  const st = Uint8Array.from([0x06, N, 0xc5, 0x0e, 11, 0xcd, 5, 0, 0xc1, 0x10, 0xf7, 0xc9]);
  const none = Uint8Array.from([0x06, N, 0xc5, 0, 0, 0, 0, 0, 0xc1, 0x10, 0xf7, 0xc9]);
  const wr = Uint8Array.from([0x11, 0x5c, 0, 0x0e, 22, 0xcd, 5, 0, 0x06, 32,
    0xc5, 0x11, 0x5c, 0, 0x0e, 21, 0xcd, 5, 0, 0x0e, 11, 0xcd, 5, 0, 0xc1, 0x10, 0xef, 0xc9]);
  const selected = rom ?? romFor(), image = four(), m = shellMachine(shellCard({ "ST.COM": st, "NO.COM": none, "WK.COM": wr }, { image }), selected);
  const expectedROM = createHash("sha256").update(selected.rom).digest("hex");
  assert.equal(createHash("sha256").update(Uint8Array.from({ length: 0x4000 }, (_, i) => m.read(0xc000 + i))).digest("hex"), expectedROM);
  assert.equal(m.symbols.has("HKDEP"), rom === QUALIFIED_POLL ? false : true);
  const page = pageOf(m), top = sym.STKTOP + 0x100, buffer = page + sym.LBUF, back = page + sym.TYPED + 16;
  assert.equal(word(m, m.sym("SHOWN")), page + sym.TABLE);
  assert.deepEqual(Array.from({ length: 5 }, (_, i) => m.read(back - 5 + i)), [0x0e, 10, 0xcd, 5, 0]);
  const owner = () => m.classicBankIn && m.ready() && quiet(m) && m.pc >= m.sym("CINLP") && m.pc < m.sym("CINWE") &&
    m.read(m.sym("ERRMODE")) === 0 && word(m, m.sym("OLDSP")) === top - 2 && word(m, top - 2) === back && m.lineBuf === buffer &&
    (!m.symbols.has("HKDEP") || (m.read(m.sym("HKDEP")) === 1 && m.read(m.sym("HKBUSY")) === 0));
  m.runUntil(owner, 900_000_000, "actual shell input before poll profiles");
  const commandReceipts = [], sd = m.sd, commit = sd.commitWrite.bind(sd), baseStep = m.step.bind(m);
  let phase = null, flushes;
  const physical = () => {
    assert.ok(phase?.original); assert.ok(m.classicBankIn);
    const bank = m.expand ? m.expand[1] : m.banks[0], entries = [];
    for (let line = 0; line < m.sym("NLINES"); line++) {
      if (!bank[m.sym("CDIRTY") - 0x8000 + line]) continue;
      const offset = m.sym("CTAB") - 0x8000 + line * 4, tag = bank.slice(offset, offset + 4);
      const block = [...tag].reduce((v, byte, i) => v + byte * 256 ** i, 0), payload = bank.slice(line * 512, (line + 1) * 512);
      assert.ok(phase.expected.has(block)); assert.deepEqual(payload, phase.expected.get(block)); entries.push({ line, block });
    }
    assert.equal(new Set(entries.map(e => e.block)).size, entries.length);
    const missing = [...phase.expected].filter(([block, bytes]) => Buffer.compare(Buffer.from(image.slice(block * 512, (block + 1) * 512)), Buffer.from(bytes))).map(([block]) => block);
    for (const block of missing) assert.ok(entries.some(e => e.block === block), "every off-card ACK has its valid dirty owner");
    if (m.symbols.has("HKDEP")) assert.deepEqual(cacheState(m).entries.map(e => e.block).sort((a, b) => a - b), entries.map(e => e.block).sort((a, b) => a - b));
    assert.deepEqual(image, phase.committed); assert.equal(volume(image, "A").find("A.DAT").records, 0);
    return { entries, missing };
  };
  sd.commitWrite = () => {
    assert.ok(phase && phase.kind === "WK", "read-only timing commands do not write the card");
    if (!phase.original) { commit(); assert.equal(sd.pendingResponse[0], 0x05); phase.makeWrites++; return; }
    const { start, buffer } = sd.writeState, block = start / 512, payload = Uint8Array.from(buffer);
    assert.ok(phase.expected.has(block)); assert.deepEqual(payload, phase.expected.get(block)); commit(); assert.equal(sd.pendingResponse[0], 0x05);
    phase.committed.set(payload, start); assert.deepEqual(image, phase.committed); phase.writes.push({ block, payload });
  };
  m.step = () => {
    if (phase?.code && m.pc === 0x100) {
      publicContext(m); assert.equal(++phase.entered, 1); phase.active = true; phase.sp = m.cpu.cpu.sp;
      assert.equal(phase.sp, m.sym("CSTKTOP") - 2); assert.equal(word(m, phase.sp), 0);
      assert.deepEqual(Uint8Array.from({ length: phase.code.length }, (_, i) => m.read(0x100 + i)), phase.code);
    }
    if (phase?.active && m.pc === m.sym("BENTRY")) {
      publicContext(m);
      if (m.cpu.cpu.c === 21) {
        assert.equal(phase.kind, "WK"); assert.equal(m.cpu.cpu.sp, phase.sp - 4); assert.equal(word(m, m.cpu.cpu.sp), 0x113);
        assert.equal(m.cpu.cpu.d << 8 | m.cpu.cpu.e, 0x5c); assert.equal(word(m, m.sym("CURDMA")), 0x80);
        if (!phase.original) {
          assert.ok(phase.made); phase.original = Uint8Array.from(image); phase.committed = Uint8Array.from(image);
          const fs = volume(phase.original, "A"); phase.used = new Set(fs.usedBlocks()); phase.allocationBytes = fs.blockBytes; assert.equal(fs.wide, true);
          phase.input = Uint8Array.from({ length: 128 }, (_, i) => m.read(0x80 + i)); assert.ok(phase.input.some(Boolean));
        }
        assert.deepEqual(Uint8Array.from({ length: 128 }, (_, i) => m.read(0x80 + i)), phase.input);
      } else if (m.cpu.cpu.c === 11) {
        assert.ok(["ST", "WK"].includes(phase.kind)); assert.equal(m.cpu.cpu.sp, phase.sp - 4);
        assert.equal(word(m, m.cpu.cpu.sp), phase.kind === "ST" ? 0x108 : 0x118);
      } else { assert.equal(phase.kind, "WK"); assert.equal(m.cpu.cpu.c, 22); assert.equal(m.cpu.cpu.sp, phase.sp - 2); assert.equal(word(m, m.cpu.cpu.sp), 0x108); }
    }
    if (phase?.active && phase.kind === "WK" && m.pc === 0x108) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, phase.sp); assert.ok(m.cpu.cpu.a <= 3); assert.equal(phase.made, false); phase.made = true;
      assert.equal(m.read(0x7c), 0); assert.equal(m.read(0x6b), 0); assert.equal(volume(image, "A").find("A.DAT").records, 0);
    }
    if (phase?.active && phase.kind === "WK" && m.pc === 0x113) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, phase.sp - 2); const record = phase.acks.length;
      assert.ok(record < 32); assert.equal(m.cpu.cpu.a, 0); assert.equal(m.read(0x7c), record + 1);
      assert.equal(m.read(m.sym("CURDRV")), 0); assert.equal(m.read(m.sym("DSKCUR")), 0); assert.equal(m.read(0x5c) & 31, 1);
      assert.equal(m.read(m.sym("BOOTDRV")), logged === "A" ? 0 : 1); assert.equal(m.read(m.sym("DEFDRV")), logged === "A" ? 0 : 1);
      assert.equal(word(m, m.sym("DPHPTR")), m.sym("DPHTAB"));
      const slot = Math.floor(record / (phase.allocationBytes / 128)), allocation = word(m, 0x5c + 16 + slot * 2); assert.ok(slot < 8);
      if (!phase.allocations.has(slot)) { assert.ok(!phase.used.has(allocation)); assert.ok(![...phase.allocations.values()].includes(allocation)); phase.allocations.set(slot, allocation); }
      for (const [knownSlot, value] of phase.allocations) assert.equal(word(m, 0x5c + 16 + knownSlot * 2), value);
      const block = fileBlock(m, phase.original, record, 0x5c, "A"); if (!phase.expected.has(block)) phase.expected.set(block, new Uint8Array(512));
      phase.expected.get(block).set(phase.input, (record & 3) * 128); phase.acks.push({ record, a: m.cpu.cpu.a, cr: m.read(0x7c), block }); physical();
    }
    if (phase?.active && phase.kind === "WK" && m.pc === m.sym("CFLUSH")) phase.flushes++;
    const pollReturn = phase?.active && ((phase.kind === "ST" && m.pc === 0x108) || (phase.kind === "WK" && m.pc === 0x118));
    if (pollReturn) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, phase.sp - 2); assert.equal(m.cpu.cpu.a, 0); phase.polls++;
      assert.ok(phase.polls <= (phase.kind === "ST" ? N : 32));
      if (phase.kind === "WK") { const cut = physical(); assert.deepEqual(cut.missing, []); assert.deepEqual(cut.entries, []); }
    }
    const ending = phase?.active && m.pc === 0x100 + phase.code.length - 1;
    if (ending) {
      publicContext(m); assert.equal(m.read(m.pc), 0xc9); assert.equal(m.cpu.cpu.sp, phase.sp); assert.equal(word(m, phase.sp), 0);
      assert.equal(phase.polls, phase.kind === "ST" ? N : phase.kind === "WK" ? 32 : 0);
      if (phase.kind === "WK") { assert.equal(phase.acks.length, 32); assert.equal(phase.expected.size, 8); physical(); }
      phase.active = false; phase.returned++;
    }
    const result = baseStep();
    if (ending) { assert.equal(m.pc, 0); assert.equal(m.cpu.cpu.sp, phase.sp + 2); }
    return result;
  };
  const timed = (line, kind, code) => {
    assert.ok(owner()); assert.equal(m.read(m.sym("PENDING")), 0); assert.equal(m.read(m.sym("RXFULL")), 0); assert.deepEqual(m.pending ?? [], []);
    phase = { kind, code, entered: 0, active: false, made: false, makeWrites: 0, returned: 0, polls: 0, flushes: 0, acks: [], expected: new Map(), allocations: new Map(), writes: [], before: Uint8Array.from(image) };
    if (kind === "WK") assert.equal(volume(image, "A").find("A.DAT"), undefined);
    const start = m.cycles; m.mark = m.output.length; m.type(`${line}\r`);
    m.runUntil(owner, 900_000_000, "actual next shell input for measured command"); const cycles = m.cycles - start;
    assert.equal(phase.entered, code ? 1 : 0); assert.equal(phase.returned, code ? 1 : 0);
    if (kind !== "WK") assert.deepEqual(image, phase.before);
    else {
      const expectedCard = Uint8Array.from(phase.original); for (const [block, bytes] of phase.expected) expectedCard.set(bytes, block * 512);
      assert.deepEqual(image, expectedCard); physical(); assert.equal(phase.makeWrites, 1);
    }
    assert.deepEqual(volume(image, "A").verify(), []); assert.deepEqual(m.violations, []); assert.doesNotMatch(m.text(m.mark), /Bdos Err|Write pending|Write error|Disk reset failed/);
    const receipt = { line, kind, cycles, entered: phase.entered, returned: phase.returned, polls: phase.polls, makeWrites: phase.makeWrites,
      acknowledgements: phase.acks, initialUsedAllocations: phase.used && [...phase.used], newAllocations: [...phase.allocations], input: phase.input && Array.from(phase.input),
      dataWrites: phase.writes.map(w => w.block), cardSHA256: createHash("sha256").update(image).digest("hex"), owner: { pc: m.pc, sp: word(m, m.sym("OLDSP")), back, buffer }, text: m.text(m.mark) };
    commandReceipts.push(receipt); flushes = phase.flushes; phase = null; return cycles;
  };
  try {
    if (logged === "B") { timed("B:", null, null); assert.equal(m.read(m.sym("BOOTDRV")), 1); }
    timed("A:NO", "NO", none); const a = timed("A:ST", "ST", st), b = timed("A:NO", "NO", none);
    const worst = timed("A:WK A:A.DAT", "WK", wr), result = { nothing: Math.round((a - b) / N), worst, flushes };
    console.log(JSON.stringify({ scope: "real shell 200-call and write-poll measurement", qualified: rom === QUALIFIED_POLL, logged, actualROM_SHA256: expectedROM, shellFileSHA256: createHash("sha256").update(SHELL.file).digest("hex"),
      N, commands: commandReceipts, ...result })); return result;
  } finally { m.step = baseStep; sd.commitWrite = commit; }
}

// The qualified ROM's readings are taken with this build's SHELL.SVC on the
// card, so they move with the shell's file: the bounds are over that control.
// The five ROM built-in names in the shell's keyword table add one more walk of
// the table to the command that launches the program, 1,111 T in the worst case.
test("S2-11 the shell refuses a ROM before ABI 5.4, the qualified one", () => {
  const m = shellMachine(shellCard({}), { ...QUALIFIED_POLL, noWait: true });
  m.runUntil(() => m.ready(), 900_000_000, "the prompt");
  assert.equal(m.read(0xc007), 1, "the qualified ROM is ABI 5.1");
  const bare = shellMachine(shellCard({}, { startup: [] }), { ...QUALIFIED_POLL });
  assert.equal(word(m, 6), word(bare, 6), "nothing installed: the shell refused");
});

test("S2-11 bdos 11 cost", { timeout: 600_000 }, (t) => {
  // The qualified ROM is ABI 5.1, which this shell refuses: it parses with
  // TN_PARSE, ABI 5.4's. Its readings are those taken with the last shell
  // without it, Tecos 787068f's, on that ROM, fixed here.
  const qualifiedB = { nothing: 4962, worst: 8_798_992 }, qualifiedA = { nothing: 4953, worst: 9_258_862 };
  const b = bdos11("B"), a = bdos11("A");
  t.diagnostic(JSON.stringify({ qualifiedB, qualifiedA, onB: b, onA: a }));
  for (const [drive, current, qualified] of [["B", b, qualifiedB], ["A", a, qualifiedA]])
    assert.ok(current.nothing - qualified.nothing <= 363, `${drive}: empty poll ${current.nothing} T, ${current.nothing - qualified.nothing} over qualified`); // 363 approved at ABI 6.7; 362 before; 360 before ABI 5.6, whose CCP code moves the poll's by a T-state on A:
  assert.ok(b.worst / qualifiedB.worst - 1 <= 0.01, `logged on B:: ${b.worst} T, ${((b.worst / qualifiedB.worst - 1) * 100).toFixed(2)} % over qualified`);
  assert.ok(a.worst / qualifiedA.worst - 1 <= 0.05, `logged on A:: ${a.worst} T, ${((a.worst / qualifiedA.worst - 1) * 100).toFixed(2)} % over qualified`);
});

/** One real guest status call after thirty-two acknowledged, refused records. */
function refusedShellInputPass(rom) {
  const selected = rom ?? romFor(), image = four();
  const wk = Uint8Array.from([0x1e, 0xff, 0x0e, 45, 0xcd, 5, 0,
    0x11, 0x5c, 0, 0x0e, 22, 0xcd, 5, 0, 0x06, 32,
    0xc5, 0x11, 0x5c, 0, 0x0e, 21, 0xcd, 5, 0, 0xc1, 0x10, 0xf4,
    0x0e, 11, 0xcd, 5, 0, 0x1e, 0, 0x0e, 45, 0xcd, 5, 0, 0xc9]);
  const m = shellMachine(shellCard({ "PASS.COM": wk }, { image }), selected), page = pageOf(m), top = sym.STKTOP + 0x100;
  const owner = () => m.classicBankIn && m.ready() && quiet(m) && m.pc >= m.sym("CINLP") && m.pc < m.sym("CINWE") &&
    m.read(m.sym("ERRMODE")) === 0 && word(m, m.sym("OLDSP")) === top - 2 && word(m, top - 2) === page + sym.TYPED + 16 &&
    m.lineBuf === page + sym.LBUF && m.read(m.sym("HKDEP")) === 1 && m.read(m.sym("HKBUSY")) === 0;
  m.runUntil(owner, 900_000_000, "actual shell input before refused status call");
  assert.equal(createHash("sha256").update(Uint8Array.from({ length: 0x4000 }, (_, i) => m.read(0xc000 + i))).digest("hex"), createHash("sha256").update(selected.rom).digest("hex"));
  assert.equal(volume(image, "A").find("P.DAT"), undefined);
  const expected = new Map(), allocations = new Map(), acknowledgements = [], attempts = [], passes = [], functional = [];
  const sd = m.sd, commit = sd.commitWrite.bind(sd), step = m.step.bind(m);
  let entered = 0, sp, made = false, original, committed, used, input, allocationBytes, before, start, cut, returned = 0, released = false;
  const state = () => {
    const s = cacheState(m); assert.equal(volume(image, "A").find("P.DAT").records, 0);
    if (!released) {
      assert.deepEqual(image, original); assert.deepEqual(s.entries.map(e => e.block), [...expected.keys()]);
      for (const entry of s.entries) { assert.equal(entry.dirty, 1); assert.deepEqual(entry.payload, expected.get(entry.block)); }
      // The last write holds its line unless it filled record 3 of the block.
      const last = acknowledgements.at(-1), held = (last.record & 3) < 3 ? s.entries.find(e => e.block === last.block).line + 2 : 1;
      assert.deepEqual([s.pending, s.any], [0, held]);
    } else assert.deepEqual(image, committed);
    return s;
  };
  sd.commitWrite = () => {
    if (!original) return commit();
    const { start, buffer } = sd.writeState, block = start / 512, payload = Uint8Array.from(buffer);
    assert.ok(expected.has(block)); assert.deepEqual(payload, expected.get(block));
    attempts.push({ block, accepted: released });
    if (!released) { sd.writeState = null; sd.pendingResponse = [0x0d, 0xff]; sd.delayBytes = 1; assert.deepEqual(image, original); }
    else { commit(); assert.equal(sd.pendingResponse[0], 0x05); committed.set(payload, start); assert.deepEqual(image, committed); }
  };
  m.step = () => {
    if (m.pc === 0x100) { publicContext(m); assert.equal(++entered, 1); sp = m.cpu.cpu.sp; assert.equal(sp, m.sym("CSTKTOP") - 2); assert.equal(word(m, sp), 0); assert.deepEqual(Uint8Array.from({ length: wk.length }, (_, i) => m.read(0x100 + i)), wk); }
    if (entered && m.pc === 0x107) { publicContext(m); assert.equal(m.cpu.cpu.sp, sp); assert.equal(m.cpu.cpu.a, 0); assert.equal(m.read(m.sym("ERRMODE")), 0xff); }
    if (entered && m.pc === 0x10f) { publicContext(m); assert.equal(m.cpu.cpu.sp, sp); assert.ok(m.cpu.cpu.a <= 3); assert.equal(made, false); made = true; assert.equal(m.read(0x7c), 0); }
    if (entered && m.pc === m.sym("BENTRY") && m.cpu.cpu.c === 21) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, sp - 4); assert.equal(word(m, sp - 4), 0x11a); assert.equal(word(m, m.sym("CURDMA")), 0x80);
      assert.equal(m.cpu.cpu.d << 8 | m.cpu.cpu.e, 0x5c);
      if (!original) { assert.ok(made); assert.equal(cacheState(m).queue.length, 0); original = Uint8Array.from(image); committed = Uint8Array.from(image); const fs = volume(original, "A"); used = new Set(fs.usedBlocks()); allocationBytes = fs.blockBytes; assert.equal(fs.wide, true); input = Uint8Array.from({ length: 128 }, (_, i) => m.read(0x80 + i)); assert.ok(input.some(Boolean)); }
      assert.deepEqual(Uint8Array.from({ length: 128 }, (_, i) => m.read(0x80 + i)), input);
    }
    if (entered && m.pc === 0x11a) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, sp - 2); const record = acknowledgements.length; assert.ok(record < 32); assert.equal(m.cpu.cpu.a, 0); assert.equal(m.read(0x7c), record + 1);
      for (const name of ["CURDRV", "DSKCUR", "BOOTDRV", "DEFDRV"]) assert.equal(m.read(m.sym(name)), 0);
      assert.equal(m.read(0x5c) & 31, 0); assert.equal(word(m, m.sym("DPHPTR")), m.sym("DPHTAB"));
      const slot = Math.floor(record / (allocationBytes / 128)), allocation = word(m, 0x5c + 16 + slot * 2); assert.ok(slot < 8);
      if (!allocations.has(slot)) { assert.ok(!used.has(allocation)); assert.ok(![...allocations.values()].includes(allocation)); allocations.set(slot, allocation); }
      for (const [knownSlot, value] of allocations) assert.equal(word(m, 0x5c + 16 + knownSlot * 2), value);
      const block = fileBlock(m, original, record, 0x5c, "A"); if (!expected.has(block)) expected.set(block, new Uint8Array(512)); expected.get(block).set(input, (record & 3) * 128);
      acknowledgements.push({ record, a: m.cpu.cpu.a, cr: m.read(0x7c), block }); state();
    }
    if (entered && m.pc === m.sym("BENTRY") && m.cpu.cpu.c === 11) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, sp - 2); assert.equal(word(m, sp - 2), 0x122); assert.equal(acknowledgements.length, 32); assert.equal(expected.size, 8); assert.equal(before, undefined); before = state(); assert.equal(before.queue.length, 8); start = attempts.length;
    }
    if (before && !cut && m.pc === m.sym("FNSTAT")) { assert.deepEqual([m.read(m.sym("HKDEP")), m.read(m.sym("HKBUSY"))], [1, 0]); assert.equal(word(m, m.sym("OLDSP")), sp - 2); functional.push(attempts.length - start); }
    if (before && !cut && m.pc === m.sym("CFLUSH")) { assert.deepEqual([m.read(m.sym("HKDEP")), m.read(m.sym("HKBUSY")), m.cpu.cpu.a], [1, 0, m.sym("NLINES")]); passes.push(attempts.length - start); }
    if (entered && m.pc === 0x122) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, sp); assert.equal(m.cpu.cpu.a, 0); assert.ok(before); assert.equal(cut, undefined);
      const after = state(); for (const key of ["queue", "dirty", "entries"]) assert.deepEqual(after[key], before[key]); assert.deepEqual(functional, [1]);
      const next = before.round.slice(before.position).find(line => line !== 255) ?? before.queue[0], entry = before.entries.find(e => e.line === next); assert.ok(entry);
      const pending = attempts.slice(start); assert.ok(pending.every(a => !a.accepted)); assert.ok(passes.length > 0);
      assert.deepEqual(passes, passes.map((_, i) => 1 + i * 8)); assert.deepEqual(pending.map(a => a.block), [entry.block, ...passes.flatMap(() => before.entries.map(e => e.block))]);
      cut = { passes: [...passes], attempts: pending, queueBlocks: before.entries.map(e => e.block), entryBlock: entry.block, cardSHA256: createHash("sha256").update(image).digest("hex") };
      released = true;
    }
    const ending = entered && m.pc === 0x129;
    if (ending) { publicContext(m); assert.ok(cut); assert.equal(m.read(m.sym("ERRMODE")), 0); assert.equal(m.cpu.cpu.sp, sp); assert.equal(word(m, sp), 0); assert.equal(m.read(m.pc), 0xc9); assert.equal(++returned, 1); }
    const result = step(); if (ending) { assert.equal(m.pc, 0); assert.equal(m.cpu.cpu.sp, sp + 2); } return result;
  };
  try {
    m.mark = m.output.length; m.type("PASS P.DAT\r"); m.runUntil(() => returned && owner(), 900_000_000, "natural programme return and recovered shell input");
    const expectedCard = Uint8Array.from(original); for (const [block, payload] of expected) expectedCard.set(payload, block * 512);
    assert.deepEqual(image, expectedCard); assert.deepEqual(cacheState(m).queue, []); assert.deepEqual(volume(image, "A").verify(), []); assert.deepEqual(m.violations, []);
    assert.equal(volume(image, "A").find("P.DAT").records, 0); assert.doesNotMatch(m.text(m.mark), /Bdos Err|Disk reset failed/);
    const result = { scope: "real shell refused status pass", romSHA256: createHash("sha256").update(selected.rom).digest("hex"), acknowledgements, input: [...input], initialUsedAllocations: [...used], newAllocations: [...allocations], cut, returned, finalCardSHA256: createHash("sha256").update(image).digest("hex"), text: m.text(m.mark) };
    console.log(JSON.stringify(result)); return result;
  } finally { m.step = step; sd.commitWrite = commit; }
}

function oneShellInputPass(result) {
  assert.equal(result.cut.passes.length, 1, "one guest status call makes one frozen required input pass");
  assert.deepEqual(result.cut.passes, [1]);
  assert.deepEqual(result.cut.attempts.map(a => a.block), [result.cut.entryBlock, ...result.cut.queueBlocks]);
}

test("S2-11 mutant: MNC and MTW, as the bdos 11 cost sees them", { timeout: 600_000 }, (t) => {
  const nativeB = bdos11("B"), mnc = bdos11("B", MUTANTS.mnc());
  const nativeA = bdos11("A"), mtw = bdos11("A", MUTANTS.mtw());
  const nativePass = refusedShellInputPass(), doubled = refusedShellInputPass(MUTANTS.mtw());
  t.diagnostic(JSON.stringify({ nativeB, mnc, nativeA, mtw, nativePasses: nativePass.cut.passes, mutantPasses: doubled.cut.passes }));
  // The ABI 6.2 ROM with 2 MiB volumes (4,962 and 8,797,881 before). Exact
  // cycle counts: B's worst is held to 0.1 %, and MNC adds 0.27 % there.
  assert.ok(nativeB.nothing - 5313 <= 360); assert.ok(nativeB.worst / 8_861_930 - 1 <= 0.001);
  assert.ok(mnc.nothing - 5313 > 360, `MNC: ${mnc.nothing} T with nothing changed`);
  assert.ok(mnc.worst / nativeB.worst - 1 > 0.001, `MNC logged on B:: ${mnc.worst} against ${nativeB.worst}`); // against this ROM's own, now under that figure
  // A line held behind sends a status call through CKEY's CFLUSH: the healthy
  // write phase on A: makes 25 CFLUSH calls, 24 of them from CKEY. MTW
  // doubles those 24, which is the 5,784 T it adds there.
  assert.ok(nativeA.worst / 9_257_751 - 1 <= 0.05); assert.equal(mtw.nothing, nativeA.nothing);
  assert.equal(nativeA.flushes, 25); assert.equal(mtw.flushes, nativeA.flushes + 24, "MTW flushes twice for each held line");
  assert.ok(mtw.worst > nativeA.worst, `MTW logged on A:: ${mtw.worst} against ${nativeA.worst}`);
  oneShellInputPass(nativePass); assert.equal(doubled.cut.passes.length, 2);
  assert.equal(doubled.finalCardSHA256, nativePass.finalCardSHA256);
  assert.throws(() => oneShellInputPass(doubled), error => {
    assert.equal(error.code, "ERR_ASSERTION"); assert.equal(error.message.split("\n")[0], "one guest status call makes one frozen required input pass");
    assert.equal(error.actual, 2); assert.equal(error.expected, 1); return true;
  });
});

// TED's typing, moving and saving before write-behind followed the logged
// drive, in milliseconds at 4 MHz: TED on a 60-line file on A: on the
// VDP at 80 columns, as measured on A: coalescing's ROM. The qualified ROM's
// VDP console is its own, CON PICO 80; this build's is VDP.SVC, CON VDP 80.
const TED_BASE = { type100: 14243.6, down40: 3740.2, save: 855.8 };
const TED = pinned("TED.COM");

/** Same editor, card and keys on each ROM; measure only at the editor's read loop. */
function tedCost(selected) {
  check(TED);
  const image = standardCard(), lines = Array.from({ length: 60 }, (_, i) => `line ${i} of the file, some text to show`);
  const initialText = lines.join("\n") + "\n", editedText = "x".repeat(100) + initialText;
  const initialBytes = Buffer.from(initialText.replace(/\n/g, "\r\n")), editedBytes = Buffer.from(editedText.replace(/\n/g, "\r\n"));
  const editor = new Uint8Array(readFileSync(TED.path)), a = volume(image, "A");
  a.write("TED.COM", editor); a.write("NOTES.TXT", Buffer.from(initialText), { text: true });
  if (selected === QUALIFIED_POLL) a.write("STARTUP.CMD", startupFile("CON PICO 80"));
  else withDisplay(image, { tms: true, width: 80, matrix: true });
  const originalFiles = new Map(volume(image, "A").list().filter(f => f.name !== "NOTES.TXT").map(f => [f.name, volume(image, "A").read(f.name)]));
  const m = new Machine({ ...selected, sdImage: image, tms: true, matrix: true, clock: TEST_CLOCK });
  m.bootText = m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  assert.equal(createHash("sha256").update(Uint8Array.from({ length: 0x4000 }, (_, i) => m.read(0xc000 + i))).digest("hex"), createHash("sha256").update(selected.rom).digest("hex"));
  const readLoop = 0x2176, inputReturn = 0x217e, wrapperReturn = 0x112, cursor = 0x24ca, length = cursor - 2; // TED 6d316cb (716ce03: 20DCh): the read loop, REABYTLO, at 2176h, the cursor at 24CAh (build/ted/ted.sym)
  assert.deepEqual(editor.slice(0xb, 0x17), Uint8Array.from([0xdd, 0xe5, 0xfd, 0xe5, 0xcd, 5, 0, 0xfd, 0xe1, 0xdd, 0xe1, 0xc9]));
  assert.deepEqual(editor.slice(readLoop - 0x100, readLoop - 0x100 + 12), Uint8Array.from([0x11, 0xff, 0, 0x0e, 6, 0xcd, 0x0b, 1, 0xb7, 0x28, 0xf5, 0xc9]));
  const owner = () => {
    if (!m.classicBankIn || !m.waitingForInput() || m.read(m.sym("ERRMODE")) !== 0) return false;
    if (m.symbols.has("HKDEP") && (m.read(m.sym("HKDEP")) !== 1 || m.read(m.sym("HKBUSY")) !== 0)) return false;
    const saved = word(m, m.sym("OLDSP")); return word(m, saved) === wrapperReturn && word(m, saved + 6) === inputReturn;
  };
  const sd = m.sd, commit = sd.commitWrite.bind(sd), step = m.step.bind(m), committed = Uint8Array.from(image), writes = [], keysSeen = [];
  const descriptor = parseContainer(image).volumes.find(v => v.drive === "A"); assert.ok(descriptor);
  let phase = "load", entered = 0;
  sd.commitWrite = () => {
    assert.ok(phase === "load" || phase === "save", "typing and navigation do not write the card");
    const { start, buffer } = sd.writeState, block = start / 512, payload = Uint8Array.from(buffer);
    assert.ok(block >= descriptor.start && block < descriptor.start + descriptor.length);
    commit(); assert.equal(sd.pendingResponse[0], 0x05); committed.set(payload, start); assert.deepEqual(image, committed);
    writes.push({ phase, block, payloadBase64: Buffer.from(payload).toString("base64") });
  };
  m.step = () => {
    if (m.pc === 0x100) { publicContext(m); assert.equal(++entered, 1); assert.deepEqual(Uint8Array.from({ length: editor.length }, (_, i) => m.read(0x100 + i)), editor); }
    return step();
  };
  const key = (s, what) => {
    assert.ok(owner()); assert.deepEqual(m.pending ?? [], []); const start = m.cycles;
    m.enqueueInput(s, "matrix"); m.runUntil(() => (m.pumpInput(), !m.pending?.length && owner()), 2_000_000_000, what);
    const cycles = m.cycles - start;
    keysSeen.push({ key: s.charCodeAt(0), cycles, pc: m.pc, savedSP: word(m, m.sym("OLDSP")), callerReturn: word(m, word(m, m.sym("OLDSP")) + 6), cursor: word(m, cursor), length: word(m, length), status: m.screen()[23] });
    assert.deepEqual(image, committed); assert.deepEqual(m.violations, []); return cycles;
  };
  try {
    m.typeMatrix("ted notes.txt\r");
    m.runUntilChecked(() => owner() && m.screen()[0].startsWith("line 0"), 800_000_000, "the actual editor read-loop input");
    assert.equal(entered, 1); assert.deepEqual([m.read(m.sym("VWID")), m.read(m.sym("VHGT"))], [80, 24]);
    assert.equal(word(m, cursor), 0); assert.equal(word(m, length), initialBytes.length);
    assert.equal(Buffer.from(volume(image, "A").read("NOTES.TXT", { text: true })).toString(), initialText);
    const loadedCard = Uint8Array.from(image); let type100 = 0, down40 = 0; phase = "type";
    for (let i = 0; i < 100; i++) { type100 += key("x", "an inserted character at the editor read loop"); assert.equal(word(m, cursor), i + 1); assert.equal(word(m, length), initialBytes.length + i + 1); }
    assert.deepEqual(image, loadedCard); phase = "down";
    for (let i = 0; i < 40; i++) down40 += key("\x04", "down at the editor read loop");
    const lineStart = 100 + lines.slice(0, 40).reduce((sum, line) => sum + line.length + 2, 0);
    assert.ok(word(m, cursor) >= lineStart && word(m, cursor) <= lineStart + lines[40].length); assert.equal(word(m, length), editedBytes.length);
    assert.match(m.screen()[23], /L41 C/); assert.deepEqual(image, loadedCard);
    phase = "save"; const save = key("\x13", "save completed at the editor read loop");
    const fs = volume(image, "A"), saved = fs.read("NOTES.TXT");
    assert.equal(Buffer.from(fs.read("NOTES.TXT", { text: true })).toString(), editedText);
    assert.deepEqual(saved.slice(0, editedBytes.length), new Uint8Array(editedBytes)); assert.ok(saved.slice(editedBytes.length).length > 0); assert.ok(saved.slice(editedBytes.length).every(byte => byte === 0x1a));
    for (const [name, bytes] of originalFiles) assert.deepEqual(fs.read(name), bytes);
    assert.ok(!fs.list().some(file => /\.(\$\$\$|BAK)$/.test(file.name))); assert.deepEqual(fs.verify(), []);
    assert.equal(word(m, length), editedBytes.length); assert.ok(owner()); assert.deepEqual(image, committed);
    const bank = m.expand ? m.expand[1] : m.banks[0]; assert.ok(Array.from(bank.slice(m.sym("CDIRTY") - 0x8000, m.sym("CDIRTY") - 0x8000 + m.sym("NLINES"))).every(byte => byte === 0));
    if (m.symbols.has("HKDEP")) assert.deepEqual(cacheState(m).queue, []);
    assert.deepEqual(m.violations, []); const ms = { type100: type100 / 4000, down40: down40 / 4000, save: save / 4000 };
    console.log(JSON.stringify({ scope: "paired known-content TED editor cost", qualified: selected === QUALIFIED_POLL, actualROM_SHA256: createHash("sha256").update(selected.rom).digest("hex"), editorSHA256: createHash("sha256").update(editor).digest("hex"), inputText: initialText, expectedText: editedText, keys: keysSeen, writes, finalFiles: fs.list().map(file => ({ name: file.name, records: file.records, sha256: createHash("sha256").update(fs.read(file.name)).digest("hex") })), finalCardSHA256: createHash("sha256").update(image).digest("hex"), ms }));
    return ms;
  } finally { sd.commitWrite = commit; m.step = step; }
}

test("S2-11 ted cost", { skip: TED.skip, timeout: 900_000 }, (t) => {
  const qualified = tedCost(QUALIFIED_POLL), current = tedCost(romFor());
  t.diagnostic(JSON.stringify({ qualified, current }));
  // TED 6d316cb (ABI 6, 64 KB documents) on the qualified ABI 5 ROM, which has
  // no RAM service entry: 19,889.88325, 4813.0355 and 848.71575. The typing
  // check stays against TED dbcffc1's 15,062.795 there, so the slower old-ROM
  // figure loosens nothing.
  assert.deepEqual(qualified, { type100: 19_889.88325, down40: 4813.0355, save: 848.71575 }); // TED 716ce03: 19,889.103, 4880.988 and 848.708; before TED 716ce03: 15,062.795, 3874.30625 and 849.0035; TED dbcffc1 on the qualified ROM (9cbb955: 14,740.1025, 3844.23675 and 850.48475); TED 9cbb955 on the qualified ROM, its document on the card and its rows moved by ESC [ L and M (444cf3e: 14,672.73225, 3820.24775 and 849.96825; 28d9cc7: 14,308.53575, 3777.948 and 858.9065); its routine heads in RST 1 to RST 5 (70ff3df: 14,246.481, 3742.94325 and 858.75025; dc0cd0f: 14,245.581, 3742.44325 and 858.707; d97a5b2: save 858.5635; e5b72f4 and cf5460c: down40 3742.13325)
  assert.ok(current.type100 / 15_062.795 - 1 <= 0.05, `typing: ${current.type100} ms against TED dbcffc1 on the qualified ROM, 15,062.795`);
  assert.ok(current.down40 <= 4148.962, `movement: ${current.down40} ms`); // VDP.SVC drawing the VDP console in place of the ROM (KD-485): 1.03 ms more over 40 downs, the qualified ROM's figure the same; 4147.932 before; TED dbcffc1, 30 ms more over 40 downs (0.7%) on both ROMs; 4117.9025 before; the keys' tails in one scanned table, 0.47 ms more over 40 keys (47 T-states a key) as the ROM's later code moves; 4117.4325 before; TED 9cbb955, 69 ms slower over 40 arrows (1.7%) than 28d9cc7, as on the qualified ROM (444cf3e: 4093.4435); the ROM's Fn and Shift arrow tests add about 0.4 ms; 4048.42225 before; 4013.4175 before TED 28d9cc7, 35 ms slower over 40 arrows (0.9%), its RST calls; 4012.9175 before TED 70ff3df, 0.5 ms slower on both ROMs; 4012.4675 before TED d97a5b2 (0.31 ms on the qualified ROM) and the Fn tail pointer (0.14 ms over 40 arrows)
  assert.ok(current.save <= 1686.94425, `save: ${current.save} ms`); // VDP.SVC on A: (KD-485), which moves NOTES.TXT and adds a directory entry: 3.65 ms more; the qualified ROM's save, with VDP.SVC put on its card too, rose 12.7 ms; 1683.291 before; 1683.13475 before TED 28d9cc7, 0.16 ms slower; 1683.0915 before TED 70ff3df, 0.043 ms slower on both ROMs; 1682.95425 before TED dc0cd0f, 0.14 ms slower on both ROMs
});

// --- S2-12 The starter card ------------------------------------------------------

const starterImage = () => new Uint8Array(readFileSync(new URL("../dist/starter.img", import.meta.url)));
const starterRecipe = () => JSON.parse(readFileSync(new URL("../dist/starter.recipe.json", import.meta.url), "utf8"));

test("S2-12 four drives", () => {
  const card = starterImage();
  const info = parseContainer(card);
  assert.deepEqual([info.minor, info.drives], [1, 4], "container 1.1, the drives field 4");
  assert.equal(card.length, 13_631_488);
  assert.equal(starterRecipe().drives, 4, "the recipe asks for them");
});

test("S2-12 volumes", () => {
  const card = starterImage();
  const info = parseContainer(card);
  assert.deepEqual(info.volumes.map((v) => [v.label, v.g.name, v.drive]), [
    ["SYSTEM", "G2M", "A"],
    ["WORK", "G2M", "B"],
    ["ASM", "G2M", null],
    ["BASIC", "G2M", null],
    ["MON3", "G2M", null],
    ["GAMES", "G2M", null],
  ]);
  assert.equal(info.drives, 4, "four drives: A:, B: and the spares C: and D:");
  for (let i = 0; i < 6; i += 1) assert.equal(card[descriptorAt(i) + 15], 0, `volume ${i}'s byte 15`);
  assert.deepEqual(volume(card, "B").list(), [], "B: empty");
  // Every A: volume holds the core set, and each its theme.
  const core = ["STARTUP.CMD", "SHELL.COM", "VDP.SVC", "GLCD.SVC", "TED.COM", "TC.COM", "TAS.COM", "LIVE.SVC", "LIVEDBG.SVC", "LIVEED.SVC", "LIVEOV1.SVC", "LIVEOV2.SVC", "LIVEOV3.SVC", "LIVEOV4.SVC", "LIVEDSK.SVC", "LIVESAV.SVC", "LIVE.HLP"];
  const theme = {
    SYSTEM: ["BAZC.COM", "BAZC.RTL", "BAZ.COM", "MON3.SVC", "MRUN.COM", "SAMPLE.ASM", "DIGTONE.INC", "TIMES.BAS", "HELLO.COM", "HELLO.TBG", "LIVE.TXT"],
    ASM: ["SAMPLE.ASM", "DEMO.ASM", "DIGTONE.INC", "RTC.INC", "FILEREC.INC", "HELLO3.ASM", "LIVEX.COM"],
    BASIC: ["BAZC.COM", "BAZC.RTL", "BAZ.COM", "TIMES.BAS", "BOUNCE.BAS", "LIFE.BAS", "LIFE.ASM", "CAVERNS.BAS", "CAVERNS.TXT"],
    MON3: ["MON3.SVC", "MRUN.COM", "SNAKE9.ASM", "SNAKE9.BIN", "HELLO3.ASM", "M3DEMO.ASM"],
    GAMES: ["CAVERNS.COM", "CAVERNS.TXT", "BOUNCE.COM", "LIFE.COM", "MON3.SVC", "MRUN.COM", "SNAKE9.BIN"],
  };
  for (const [label, files] of Object.entries(theme))
    assert.deepEqual(volume(card, label).list().map((f) => f.name).sort(), [...core, ...files].sort(), `${label}'s files`);
});

test("S2-12 no mount.com", () => {
  const names = volume(starterImage(), "A").list().map((f) => f.name);
  assert.ok(!names.includes("MOUNT.COM"));
  assert.ok(!starterRecipe().components.some((c) => c.name === "MOUNT.COM"));
  for (const n of ["SHELL.COM", "STARTUP.CMD", "VDP.SVC", "GLCD.SVC", "TED.COM", "TAS.COM", "BAZC.COM", "MON3.SVC"]) assert.ok(names.includes(n), `A: still holds ${n}`);
  assert.ok(!names.includes("SHELL.SVC"), "SHELL.COM the one shell, since card 43");
  for (const label of ["ASM", "MON3"]) {
    const on = volume(starterImage(), label).list().map((f) => f.name);
    assert.ok(on.includes("HELLO3.ASM") && !on.includes("HELLO3.BIN"), `${label}: HELLO3 as source only`);
  }
  const basic = volume(starterImage(), "BASIC").list().map((f) => f.name);
  assert.ok(basic.includes("CAVERNS.BAS") && !basic.includes("CAVERNS.COM"), "BASIC: readers compile the supplied source");
  // With MRUN.COM and DIGTONE.INC, GLCD.SVC from card 40, SHELL.COM from card
  // 42, no SHELL.SVC from card 43, LIVE.TXT from card 45 and the split
  // LIVE's services and LIVE.HLP on the Preview card.
  assert.deepEqual(names.toSorted(), ["BAZ.COM", "BAZC.COM", "BAZC.RTL", "DIGTONE.INC", "GLCD.SVC", "HELLO.COM", "HELLO.TBG", "LIVE.HLP", "LIVE.SVC", "LIVE.TXT", "LIVEDBG.SVC", "LIVEDSK.SVC", "LIVEED.SVC",
    "LIVEOV1.SVC", "LIVEOV2.SVC", "LIVEOV3.SVC", "LIVEOV4.SVC", "LIVESAV.SVC",
    "MON3.SVC", "MRUN.COM", "SAMPLE.ASM", "SHELL.COM", "STARTUP.CMD", "TAS.COM", "TC.COM", "TED.COM", "TIMES.BAS", "VDP.SVC"]);
});

test("S2-12 instruction", () => {
  const t = starterRecipe().instruction;
  for (const s of ["A:SYSTEM>", "CD ?", "CD NAME", "CD A:NAME", "CD A:SYSTEM", "B: (WORK) is your work disk", "C: and D: are spare drives", "Pending block writes get priority at OS calls and key waits.", "Acknowledged data stays in RAM for retry if its card write fails.", "Follow the program’s normal Save workflow and resolve write errors; browser saving is separate.", "Power cycle"]) assert.ok(t.includes(s), `the instruction says ${s}`);
  assert.doesNotMatch(t, /whenever Tecos waits for a key everything is on the card/, "a key wait must not promise persistence after a refused write");
  assert.doesNotMatch(t, /MOUNT/, "and teaches no MOUNT");
  assert.doesNotMatch(t, /(B:|WORK)[^.]*written behind/, "nor that B: or WORK is written behind");
  assert.doesNotMatch(t, /At A>/);
});

test("S2-12 tpa", () => {
  const card = starterImage();
  volume(card, "A").write("STARTUP.CMD", Buffer.from("\x1a", "latin1"));
  const bare = shellMachine(card);
  // 119 bytes more from ABI 6.6: the ROM's LCD console's RAM in the BIOS's
  // state, and 8 more of CCP stack, where the GLCD's was (47,038 and 44,800
  // before); 114 bytes less from ABI 6.5: the ROM's GLCD console's RAM in the
  // BIOS's state, where the VDP's was (47,152 and 45,056 before). The shell
  // five pages from ABI 6.7 (eight, 45,056, before).
  assert.equal(word(bare, 6) - 0x100, 47_157, "bare: four 64-byte allocation vectors");
  const m = shellMachine(starterImage());
  assert.equal(word(m, 6) - 0x100, 47_157, "with the transient startup shell, SHELL.COM, in no resident page");
  const resident = starterImage();
  volume(resident, "A").write("SHELL.SVC", SHELL.file); // the test's: no new starter card holds it
  const r = shellMachine(resident);
  assert.equal(word(r, 6) - 0x100, 47_157, "the same with SHELL.SVC on the card");
  run(r, "SHELL.SVC");
  assert.equal(word(r, 6) - 0x100, 45_824, "with the five-page resident shell, by name");
});

/** A card of the drives field's absence, built from the starter recipe without it: its machine under the shell. */
async function recipeCard(recipe) {
  const { buildRecipe } = await import("../tools/lib/recipe.mjs");
  const dir = new URL("../dist/", import.meta.url);
  return buildRecipe(recipe, (url) => new Uint8Array(readFileSync(new URL(url, dir))));
}

test("S2-12 mutant: the recipe without drives leaves C: without a slot, and CD of WORK onto it is refused", async () => {
  const run2 = async (recipe) => {
    const m = shellMachine(await recipeCard(recipe));
    run(m, "CD B:GAMES");
    return run(m, "CD C:WORK");
  };
  assert.match(await run2(starterRecipe()), /\r\nC:WORK\r\n/, "the card's recipe: WORK goes on C:");
  const { drives, ...without } = starterRecipe();
  assert.match(await run2(without), /\r\nCD FAILED\r\n/);
});

test("S2-12 old card upgraded", async () => {
  const { prepareCard } = await import("../host/card.mjs");
  const starter = starterImage();
  // A card of before the shell: SYSTEM and WORK, WORK's byte 15 set as the old
  // recipe set it, the starter's files but the shell, that time's MON3.SVC.
  const old = createContainer([{ geometry: "G1M", label: "SYSTEM", mount: "A" }, { geometry: "G8M", label: "WORK", mount: "B" }]);
  old[descriptorAt(1) + 15] = 1;
  const sum = headerChecksum(old.subarray(0, 512));
  [old[20], old[21]] = [sum & 0xff, sum >> 8];
  const a = volume(old, "A");
  const s = volume(starter, "A");
  for (const f of s.list()) if (!["SHELL.SVC", "SHELL.COM", "STARTUP.CMD"].includes(f.name)) a.write(f.name, s.read(f.name));
  const OLD_MON3 = JSON.parse(readFileSync(new URL("./fixtures/mon3-55f0171.json", import.meta.url), "utf8"));
  a.write("MON3.SVC", Buffer.from(OLD_MON3.file, "base64"));
  a.write("STARTUP.CMD", Buffer.from("CON PICO 40\r\n\x1a", "latin1"));
  a.write("NOTES.TXT", Buffer.from("my own notes\r\n\x1a", "latin1"));
  const got = prepareCard(old, "tms", "40", starter);
  assert.equal(got.problem, null);
  assert.equal(got.changed, true);
  const upgraded = volume(old, "A");
  const files = upgraded.list().map((f) => f.name);
  assert.ok(files.includes("SHELL.COM") && !files.includes("SHELL.SVC"), "the starter card's one shell, SHELL.COM");
  assert.match(Buffer.from(upgraded.read("STARTUP.CMD")).toString("latin1"), /^SHELL\.COM\r\n/, "first in STARTUP.CMD");
  const m = boot(old, { tms: true, matrix: true, width: 40 });
  const t = m.command("CD ?", { prompt: P });
  assert.match(t, /\r\nSYSTEM +A:\r\nWORK +B:\r\nA:SYSTEM>$/, "this stage's shell, the old card's two volumes");
  assert.equal(pageOf(m), 0, "the transient shell: no resident page");
  assert.equal(m.read(m.sym("DRVTAB") + 8 + 7), 0, "B:'s flags 0");
  assert.ok(Buffer.from(volume(old, "A").read("NOTES.TXT")).toString("latin1").startsWith("my own notes"), "its files kept");
});

// --- S2-13 The docs ----------------------------------------------------------------

test("S2-13 docs", () => {
  const read = (n) => readFileSync(new URL(`../${n}`, import.meta.url), "utf8");
  const flat = (n) => read(n).replace(/\s+/g, " ");
  const recovery = flat("docs/recovery.md");
  for (const s of [
    "Each admitted outer BDOS, hardware service or returning BIOS call attempts one eligible dirty block before its normal work",
    "Updates already received merge into that block without duplicating its entry or moving its first-dirty position",
    "A frozen round records the eligible first-dirty order",
    "New arrivals join the next round; continuously arriving writes cannot indefinitely postpone a failed line's next retry",
    "Nested calls inherit that operation instead of starting another maintenance pass",
    "The worker owns a private stack and excludes unsafe bank/SD spans",
    "This is cooperative service, with no timer or wall-clock deadline",
    "The logged drive can keep multiple changed blocks",
    "Other drives retain their existing single pending-block boundary",
    "a file written one record at a time reaches the card once for each block when no failure episode is already open",
    "A read-only volume continues to refuse writes",
    "A directory write first tries all other dirty data in a bounded pass, then writes the directory block only if those prerequisites succeeded",
    "Either prerequisite or metadata failure rejects and drops that unpublished directory image",
    "Later retries must not publish rejected metadata",
    "Console input through BDOS1,6 input,10 or11 and BIOS CONIN drains pending data before waiting",
    "A complete pass attempts each eligible line once and continues after failure",
    "Failed acknowledged data remains dirty and queued, including across warm boot",
    "A maintenance failure during an unrelated call does not replace that call's functional result",
    "Function45's silent FFh mode defers notices without losing the event",
    "A block that a sequential write is still filling is held until writing moves on",
    "A private worker stack does not make BDOS generally reentrant",
    "Warm-boot flush failure also drops the remaining chained command text while retaining the failed data",
    "A program that hangs without calling the OS can hold data indefinitely",
    "committing record data alone does not finish an unclosed new file's metadata",
    "completed browser persistence are separate stages",
  ]) assert.ok(recovery.includes(s), `recovery.md: ${s}`);
  assert.doesNotMatch(recovery, /cross-call write coalescing is no longer promised/, "sequential writes coalesce across calls");
  assert.doesNotMatch(recovery, /Only warm boot drops a flushed line that still fails/, "warm boot retains failed acknowledged data");
  const shell = flat("docs/shell.md");
  for (const s of ["`CD NAME`", "`CD D:NAME`", "`CD ?`", "`B:GAMES>`", "`C:>`", "`CLS`", "`ECHO text`", "`PAUSE`", "`DIR /W` is the fast listing", "a file over 32 KiB on a G2M or G8M volume", "is shown at the next prompt", "BDOS 14 and comes back with no warm boot", "Power off and on gives the card's own drives",
    "a TPA of 45,824 bytes"])
    assert.ok(shell.includes(s), `shell.md: ${s}`);
  const container = flat("docs/container-format.md");
  assert.match(container, /\| 15 \| 1 \| Reserved: written zero, never read/);
  assert.doesNotMatch(container, /--volume [^ ]*:wb/, "no :wb taught");
  const compat = flat("docs/compatibility.md");
  for (const s of ["47,157 bytes", "45,824", "45,056", "44,800"]) assert.ok(compat.includes(s), `compatibility.md: ${s}`);
  assert.doesNotMatch(compat, /46,564|45,568 is the least|47,152|47,038|44,288|44,032/, "the old ceiling's figures gone");
  // The card's standalone MON3.SVC, twelve pages, under the transient
  // shell's startup, and with VDP.SVC's three pages or GLCD.SVC's four too;
  // then under the five-page resident shell.
  assert.match(flat("docs/mon3.md"), /takes it to `AD00h` and the TPA from 47,157 bytes to \*\*44,032\*\*/);
  assert.match(flat("docs/mon3.md"), /it is `AA00h`, a TPA of \*\*43,264\*\*/);
  assert.match(flat("docs/mon3.md"), /`A900h`, \*\*43,008\*\*/);
  assert.match(flat("docs/mon3.md"), /from `B400h` to `A800h` and the TPA from 45,824 bytes to 42,752/);
  assert.match(flat("docs/mon3.md"), /`A500h`, 41,984, or `A400h`, 41,728/);
  // The figures are measured ones: no doc speaks of a projection or of a qualification still to come.
  for (const n of ["README.md", "docs/shell.md", "docs/compatibility.md", "docs/memory-map.md", "docs/mon3.md"])
    assert.doesNotMatch(flat(n), /\bprojects? (word|A400h|text|41,|these)|projected|projections?\b|pending (current )?runtime|qualification must confirm|to be confirmed/i, `${n}: measured figures, stated plainly`);
  // No doc teaches MOUNT.COM or a volume marked written behind.
  for (const n of ["README.md", "docs/shell.md", "docs/recovery.md", "docs/compatibility.md", "docs/container-format.md", "docs/rom-services.md", "docs/wip.md", "docs/mon3.md"]) {
    const t = flat(n);
    assert.doesNotMatch(t, /MOUNT\.COM (is|on) |type MOUNT|`MOUNT B:/, `${n}: no MOUNT.COM taught`);
    assert.doesNotMatch(t, /B: is an empty work disk, written behind|B: written behind|WORK[^.]{0,20}written behind/, `${n}: no B: or WORK written behind`);
    assert.doesNotMatch(t, /`:wb`[^.]*writes|takes `:wb`/, `${n}: no :wb`);
  }
  // The brief's comments: bios.asm's above BWRITE, abi.inc's opening.
  const bios = read("src/bios.asm");
  const at = bios.indexOf("\n\nHKBI14:\n  call HKBENTER\n\nBWRITE:"); // BWRITE's hooked entry, which falls into it
  assert.ok(at > 0, "BWRITE under its hooked entry");
  const bw = bios.slice(bios.lastIndexOf("\n\n", at - 1), at);
  assert.match(bw.replace(/\n; /g, " "), /A directory write's success includes card output/);
  assert.doesNotMatch(bw, /Write-through success/);
  assert.match(read("src/abi.inc").replace(/\n; /g, " "), /An interface may also change in place with the version fields unchanged/);
});
