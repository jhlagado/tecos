// TED's build keys and remembered root on Tecos, in emulation.
// Usage: node test/langos.mjs TED.COM...
// Build Tecos first, for build/tecos/tecos.rom. Each
// TED.COM given runs every case on a fresh card; one JSON line per case
// reports what the card and screen show. Exit 1 if a case fails. Where
// Tecos has SHELL.SVC, the card boots with it, since TED's chained lines
// come back to TED only under the shell.
//
// F9 and F5 build the root TED.SES remembers. Each key asks for it with
// Build: or Run: unless the buffer is the root and its file opens. The
// real TAS builds; for diagnostic-controls a stand-in TAS.COM, assembled
// by dist/TAS.COM from the source below, writes a TED.ERR whose text
// holds control bytes.
//
// The match keys and the arrows are pressed on the TEC-1G's matrix, as
// the Fn keys are: Ctrl+Down and Ctrl+Up go to the next and previous
// match, and ^N, ^P and ^G ring.

import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { RAMFILL, tedAddrs } from "./tedsym.mjs";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));
const { assemble } = await import(pathToFileURL(resolve(ROOT, "tools/tas.mjs")));

const LIMIT = 100_000_000; // each step's cycles
const TAS = new Uint8Array(readFileSync(resolve(ROOT, "dist/TAS.COM")));
let CURSOR, LENGTH; // the cursor's offset and the text's length, from the image's ted.sym

// The assembler round of Tecos's test/ted.test.mjs: line 2 fails.
const BAD = " ORG 100H\n LD A,256\n LD DE,MSG\n LD C,9\n CALL 5\n RET\nMSG: DB \"HI\",13,10,\"$\"\n";
const GOODASM = BAD.replace("LD A,256", "LD A,25");
const LINE3 = " ORG 100H\r\n LD A,25\r\n".length; // TED keeps the card's CR LF
const NOTES = "hello\nsecond line\n";
// A root that includes another file, whose line 2 fails.
const GAME = " ORG 100H\n LD DE,MSG\n LD C,9\n CALL 5\n RET\n%INCLUDE \"SPRITES.ASM\"\n";
const SPRITES = "MSG: DB \"HI\",13,10,\"$\"\n LD A,256\n";
const SPRITES2 = 'MSG: DB "HI",13,10,"$"\r\n'.length; // line 2 of SPRITES.ASM, as TED holds it
// A program that prints its tail between brackets, so that the tail's
// blanks show.
const ECHO = ` ORG 100H
 LD HL,80H
 LD B,(HL)
 LD E,'['
 CALL PUT
 INC B
 JR NEXT
LOOP: INC HL
 LD E,(HL)
 CALL PUT
NEXT: DJNZ LOOP
 LD E,']'
PUT: PUSH HL
 PUSH BC
 LD C,2
 CALL 5
 POP BC
 POP HL
 RET
`;

// The stand-in TAS: it deletes TED.ERR, as a build does, then writes
// its own record, BYTES and CR LF.
const FAILBYTES = (bytes) => ` ORG 100H
 LD DE,ERRFCB
 LD C,19
 CALL 5
 LD DE,ERRFCB
 LD C,22
 CALL 5
 LD DE,ERRREC
 LD C,26
 CALL 5
 LD DE,ERRFCB
 LD C,21
 CALL 5
 LD DE,ERRFCB
 LD C,16
 CALL 5
 LD DE,80H
 LD C,26
 CALL 5
 LD DE,DONE
 LD C,9
 CALL 5
 RET
ERRFCB: DB 0,"TED     ERR"
 DS 24
DONE: DB "1 error",13,10,"$"
ERRREC: DB ${[...bytes, 13, 10].join(",")}
 DS ${126 - bytes.length}
`;
async function stand(src) {
  const dir = mkdtempSync(join(tmpdir(), "tasstub-"));
  writeFileSync(join(dir, "TAS.ASM"), src.replace(/\n/g, "\r\n") + "\x1a", "latin1");
  const r = await assemble({ dir, root: "TAS.ASM", out: "TAS.COM" });
  if (r.code) throw new Error(`the stand-in did not assemble: ${r.console}`);
  return r.bytes;
}
const STAND = {
  // LF, BEL, ESC and a byte with bit 7 set inside the text, and the
  // same text without them.
  noisy: await stand(FAILBYTES([...Buffer.from("HELLO.ASM:3:1: BAD"), 10, 88, 7, 89, 27, 90, 0xc1, ...Buffer.from("END")])),
  quiet: await stand(FAILBYTES([...Buffer.from("HELLO.ASM:3:1: BADXYZEND")])),
};

/**
 * A TED.SES record of VERSION naming ROOT, as Fcb bytes, with nothing
 * else held: no work file, no error, no previous file, no drive.
 */
function session(root, version = 4) {
  const b = Buffer.alloc(128, 0x20);
  b[0] = version;
  b.writeUInt16LE(0, 12); b.writeUInt16LE(0, 14); b.writeUInt16LE(0, 27); b[29] = 0; b[30] = 0;
  b.write(fcbName(root), 42, "latin1");
  b.writeUInt16LE(0, 75); b.writeUInt16LE(0, 77);
  b[79] = 0; b[80] = 0; b[81] = 0;
  b.fill(0x1a, 82);
  return b;
}
const fcbName = (n) => { const [a, t = ""] = n.split("."); return a.padEnd(8) + t.padEnd(3); };

let current = null;
const lastScreen = () => current?.screen().filter((l) => l.trim()) ?? [];
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const text = (image, name) => {
  const v = volume(image, "A");
  return v.find(name) ? Buffer.from(v.read(name, { text: true })).toString("latin1") : null;
};
const bytes = (image, name) => {
  const v = volume(image, "A");
  return v.find(name) ? Buffer.from(v.read(name)) : null;
};
const names = (image) => volume(image, "A").list().map((f) => f.name ?? f).sort();
// The root TED.SES holds, as NAME.EXT, or "" for none.
const root = (image) => {
  const b = bytes(image, "TED.SES");
  if (!b) return null;
  const n = b.subarray(42, 53).toString("latin1");
  return n.trim() ? `${n.slice(0, 8).trim()}.${n.slice(8).trim()}` : "";
};

/** Keys for M, each when it waits for one, then until it waits with nothing queued and DONE holds. */
function keys(m, s, what, done = () => true) {
  m.enqueueInput(s, "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, what);
}

/**
 * S as a terminal sends a function key: every byte at once. Each of TED's
 * BDOS 6 reads takes the next byte at once, as a serial terminal or Tecos's
 * queued key tail delivers it. Then run as keys() does.
 */
const F5 = "\x1b[15~", F9 = "\x1b[20~", F7 = "\x1b[18~", F3 = "\x1bOR", F1 = "\x1bOP";
function burst(m, s, what, done = () => true) {
  const q = [...s].map((c) => c.charCodeAt(0)), cpu = m.cpu.cpu, step = m.step.bind(m);
  m.step = () => {
    if (q.length && m.pc === 5 && cpu.c === 6 && cpu.e === 0xff) {
      cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
      cpu.sp += 2;
      cpu.a = cpu.l = q.shift();
    }
    return step();
  };
  try { m.runUntil(() => !q.length && m.waitingForInput() && done(), LIMIT, what); } finally { m.step = step; }
}

/**
 * A card with TED, TAS and EXTRA on A: and FILES on DRIVE, booted, with
 * TED started on NAME, with DRIVE's letter unless it is A:, or bare with
 * none.
 */
function start(ted, name, files, extra = {}, prep = () => {}, width = 80, drive = "A") {
  const image = standardCard();
  const a = volume(image, "A"), d = volume(image, drive);
  a.write("TED.COM", ted);
  a.write("TAS.COM", TAS);
  for (const [n, b] of Object.entries(extra)) a.write(n, b);
  for (const [n, body] of Object.entries(files)) d.write(n, Buffer.from(body, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width, matrix: true, ramFill: RAMFILL });
  current = m;
  const r = { m, image, mark: 0 };
  r.since = () => m.text(r.mark);
  r.status = () => m.screen()[23];
  r.at = () => { r.mark = m.output.length; };
  prep(m);
  if (name) keys(m, `ted ${drive === "A" ? "" : `${drive.toLowerCase()}:`}${name.toLowerCase()}\r`, "TED", () => new RegExp(`TED +${name.replace(".", "\\.")}`).test(r.status()));
  else keys(m, "ted\r", "TED", () => /^TED .*L1 C1/.test(r.status()));
  return r;
}
const back = (r) => /TED\r\n/.test(r.since()); // the chained !TED has run
const prompt = (r) => r.m.screen().some((l) => /^A(?::[^>\r\n]*)?>/.test(l));

const cases = [];
const CCP = "A(?::[^>\\r\\n]*)?>";
const chainedTo = (r, line) => new RegExp(`${CCP}${line}\\r\\n`).test(r.since());
const chained = (r) => new RegExp(CCP).test(r.since());
const asks = (r) => /^(Build|Run):/.test(r.status());

/** KEY, F9 or F5, then at its prompt Enter, or ANSWER typed and Enter; then until DONE. */
function build(r, key, what, done, answer = "") {
  burst(r.m, key, "the prompt", () => asks(r));
  burst(r.m, `${answer}\r`, what, done);
}

/** F3, then the answer: the prefilled name cleared, NAME typed, or Enter alone with NAME empty. */
function open(r, name, done) {
  burst(r.m, F3, "the prompt", () => /Open:/.test(r.status()));
  burst(r.m, name ? "\b".repeat(16) + name + "\r" : "\r", "the open", done);
}

// 1. F9 builds, F5 builds an .ASM and runs it: the terminal sequences
// ESC [ 20 ~ and ESC [ 15 ~, which Tecos also sends for Fn 9 and Fn 5.
// With no root, Enter at Build: takes the buffer's name.
cases.push({
  id: "f9-build",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    r.at();
    build(r, F9, "the build's return", () => back(r) && /TED +HELLO\.ASM/.test(r.status()));
    return { line: chainedTo(r, "A:TAS HELLO\\.ASM"), names: names(r.image), root: root(r.image), status: r.status().trim() };
  },
  expect: (x) => x.line && x.names.includes("HELLO.COM") && !x.names.includes("TED.ERR") && x.root === "HELLO.ASM",
});
cases.push({
  id: "f9-build-error",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    r.at();
    build(r, F9, "the failed build's return", () => back(r) && /operands are not valid/.test(r.status()));
    return { tas: chainedTo(r, "A:TAS HELLO\\.ASM"), cursor: word(r.m, CURSOR) };
  },
  expect: (x) => x.tas && x.cursor === 12,
});

// 2. The status row shows a diagnostic's printable bytes only: its
// LF, BEL, ESC and a byte with bit 7 set are left out. At 80 and 32
// columns, after the failed build and again after a key, the screen is
// the one the same text without them gives.
cases.push({
  id: "diagnostic-controls",
  run(ted) {
    const x = {};
    for (const width of [80, 32]) {
      const seen = {};
      for (const kind of ["noisy", "quiet"]) {
        const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM }, { "TAS.COM": STAND[kind] }, () => {}, width);
        r.at();
        build(r, F9, "the failed build's return", () => back(r) && /BAD/.test(r.m.screen().join("\n")));
        const after = r.m.screen().join("\n"), status = r.status().trim();
        burst(r.m, "\x1b[B", "a key");
        seen[kind] = { after, status, key: r.m.screen().join("\n") };
      }
      x[`same${width}`] = seen.noisy.after === seen.quiet.after && seen.noisy.key === seen.quiet.key;
      x[`status${width}`] = seen.noisy.status;
      x[`quiet${width}`] = seen.quiet.status;
    }
    return x;
  },
  expect: (x) => x.same80 && x.same32 && /BADXYZEND/.test(x.quiet80),
});

// 3. F3 opens another file; F3 again offers the previous file's name,
// and Enter flips back to HELLO.ASM at its place, line 3. A third F3
// offers NOTES.TXT.
cases.push({
  id: "f3-open-flip",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM, "NOTES.TXT": NOTES });
    keys(r.m, "\x04\x04", "line 3", () => /L3 C1/.test(r.status()));
    burst(r.m, F3, "the first prompt", () => /Open:/.test(r.status()));
    const first = r.status().trim();
    keys(r.m, "notes.txt\r", "NOTES.TXT", () => /TED +NOTES\.TXT/.test(r.status()));
    burst(r.m, F3, "the second prompt", () => /Open:/.test(r.status()));
    const offered = r.status().trim();
    keys(r.m, "\r", "the flip", () => /TED +HELLO\.ASM/.test(r.status()));
    const x = { first, offered, status: r.status().trim(), cursor: word(r.m, CURSOR) };
    burst(r.m, F3, "the third prompt", () => /Open:/.test(r.status()));
    x.third = r.status().trim();
    keys(r.m, "\x1b", "Esc", () => !/Open:/.test(r.status()));
    x.after = r.status().trim();
    return x;
  },
  expect: (x) => /^Open: *$/.test(x.first) && /^Open: HELLO\.ASM *$/.test(x.offered) && /L3 C1/.test(x.status) && x.cursor === LINE3
    && /^Open: NOTES\.TXT *$/.test(x.third) && /TED +HELLO\.ASM/.test(x.after),
});

// 3a. A name other than the one offered opens that file instead.
cases.push({
  id: "f3-open-other",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": NOTES, "NOTES.TXT": NOTES, "OTHER.TXT": NOTES });
    open(r, "notes.txt", () => /TED +NOTES\.TXT/.test(r.status()));
    open(r, "other.txt", () => /TED +OTHER\.TXT/.test(r.status()));
    burst(r.m, F3, "the prompt", () => /Open:/.test(r.status()));
    return { status: r.status().trim() };
  },
  expect: (x) => /^Open: NOTES\.TXT *$/.test(x.status),
});

// 3b. On another drive, F3 offers the previous file's name with no
// drive, and Enter flips back to it at its place.
cases.push({
  id: "f3-open-drive",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM, "NOTES.TXT": NOTES }, {}, () => {}, 80, "B");
    keys(r.m, "\x04\x04", "line 3", () => /L3 C1/.test(r.status()));
    open(r, "notes.txt", () => /TED +NOTES\.TXT/.test(r.status()));
    burst(r.m, F3, "the prompt", () => /Open:/.test(r.status()));
    const offered = r.status().trim();
    burst(r.m, "\r", "the flip", () => /TED +HELLO\.ASM/.test(r.status()));
    return { offered, status: r.status().trim(), cursor: word(r.m, CURSOR) };
  },
  expect: (x) => /^Open: HELLO\.ASM *$/.test(x.offered) && /L3 C1/.test(x.status) && x.cursor === LINE3,
});

// 4. F7, ESC [ 18 ~, no longer builds; it rings. So does a retired ^T,
// and a function key TED doesn't use, here Delete's ESC [ 3 ~, is read
// to its end and rings, changing nothing.
for (const [id, k] of [["f7-not-build", F7], ["ctrl-t-retired", "\x14"], ["other-fkey", "\x1b[3~"]]) cases.push({
  id,
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    const before = r.status().trim(), namesBefore = names(r.image), cursor = word(r.m, CURSOR);
    r.at();
    burst(r.m, k, "the ring");
    const status = r.status().trim();
    keys(r.m, "x", "a typed x", () => /L1 C2/.test(r.status()));
    return { before, status, bell: r.since().includes("\x07"), chained: chained(r), namesBefore, names: names(r.image), cursor, after: word(r.m, CURSOR) };
  },
  expect: (x) => x.bell && !x.chained && x.status === x.before && JSON.stringify(x.names) === JSON.stringify(x.namesBefore) && x.after === x.cursor + 1,
});

// 5. F1 shows ten help pages in turn on the status row, then none;
// any other key takes the page away.
cases.push({
  id: "f1-help",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    const x = { pages: [] };
    r.at();
    for (let i = 0; i < 11; i++) {
      burst(r.m, F1, `F1 ${i + 1}`);
      x.pages.push(r.status().trim());
    }
    burst(r.m, F1, "F1 again");
    x.again = r.status().trim();
    keys(r.m, "\x06", "a cursor move");
    x.moved = r.status().trim();
    x.chained = chained(r);
    return x;
  },
  expect: (x) => /F5 Run  F9 Build/.test(x.pages[0]) && /F3 Open  \^S Save/.test(x.pages[1])
    && /\^F Find  \^L Line/.test(x.pages[2]) && /\^Up\/Dn Prev Next/.test(x.pages[3])
    && /\^R Repl  \^Q Quit/.test(x.pages[4]) && /Fn\+Up\/Dn  Pages/.test(x.pages[5])
    && /Fn\+< >  Home End/.test(x.pages[6]) && /\^C Copy  \^X Cut/.test(x.pages[7])
    && /\^V Paste  Sh Sel/.test(x.pages[8]) && /\^Y Del  Tab Ind/.test(x.pages[9])
    && /L1 C1/.test(x.pages[10]) && /F5 Run/.test(x.again) && !/F5 Run/.test(x.moved) && /L1 C2/.test(x.moved)
    && !x.chained,
});

// 6. A source named TED keeps its SAVE files: TED.BAK and TED.$$$ are
// SAVE's, and TED's own files, TED.SES and TED.ERR, leave them alone.
cases.push({
  id: "ted-named-source",
  run(ted) {
    const r = start(ted, "TED.ASM", { "TED.ASM": BAD, "TED.BAK": "old", "TED.$$$": "temp" });
    return { names: names(r.image), status: r.status().trim() };
  },
  expect: (x) => x.names.includes("TED.BAK") && x.names.includes("TED.$$$") && /TED +TED\.ASM/.test(x.status),
});

// 7. F5: Run: and Enter build HELLO.ASM, then run it, and a key after the
// program brings TED back.
function f5run(r, what, answer) {
  r.at();
  if (answer === undefined) burst(r.m, F5, what, () => /Press a key/.test(r.since()));
  else build(r, F5, what, () => /Press a key/.test(r.since()), answer);
  const out = r.since();
  const screen = r.m.screen();
  const output = screen.findIndex(line => line.startsWith("HI"));
  const wait = screen.findIndex(line => line.startsWith("Press a key"));
  keys(r.m, " ", "TED again", () => /TED +HELLO\.ASM/.test(r.status()));
  return { output, wait, built: new RegExp(`${CCP}A:TAS HELLO\\.ASM\\r\\n`).test(out), ran: new RegExp(`${CCP}HELLO\\r\\nHI\\r\\n`).test(out), asked: /Run: /.test(out) };
}
cases.push({
  id: "f5-run",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    return f5run(r, "the program and the wait", "");
  },
  expect: (x) => x.built && x.ran && x.output >= 0 && x.wait > x.output,
});

// 8. The same keys pressed as Fn+9, Fn+5, Fn+1 and Fn+3 on the TEC-1G's
// matrix keyboard, which Tecos sends as F9, F5, F1 and F3.
// The matrix's keys by number, row times eight plus bit: the modifiers
// and arrows on row 0, a letter at its code less 3Dh.
const SHIFT = 0, CTRL = 1, FN = 2, UP = 3, DOWN = 4, LEFT = 5, RIGHT = 6;
const letter = (c) => c.charCodeAt(0) - 0x3d;

/**
 * KEY pressed on the matrix with MOD held, or alone for none, until Tecos
 * reads it; both let go, then until DONE. Each wait has PRESS cycles, so
 * a key that does nothing fails soon.
 */
const PRESS = 50_000_000;
function press(r, mod, key, what, done = () => true) {
  const m = r.m, kblast = m.sym("KBLAST");
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, PRESS, what);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, false);
  m.runUntil(() => m.read(kblast) === 0xff && m.waitingForInput() && done(), PRESS, what);
}
const fnDigit = (r, d, what, done) => press(r, FN, 0x13 + d, what, done);
cases.push({
  id: "matrix-fn9-build",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    r.at();
    fnDigit(r, 9, "the prompt", () => asks(r));
    const ask = r.status().trim();
    burst(r.m, "\r", "the build's return", () => back(r) && /TED +HELLO\.ASM/.test(r.status()));
    return { ask, line: chainedTo(r, "A:TAS HELLO\\.ASM"), names: names(r.image) };
  },
  expect: (x) => /^Build: HELLO\.ASM/.test(x.ask) && x.line && x.names.includes("HELLO.COM"),
});
cases.push({
  id: "matrix-fn5-run",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    r.at();
    fnDigit(r, 5, "the prompt", () => asks(r));
    const ask = r.status().trim();
    burst(r.m, "\r", "the program and the wait", () => /Press a key/.test(r.since()));
    return { ask, ran: new RegExp(`${CCP}HELLO\\r\\nHI\\r\\n`).test(r.since()) };
  },
  expect: (x) => /^Run: HELLO\.ASM/.test(x.ask) && x.ran,
});
cases.push({
  id: "matrix-fn1-fn3",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    fnDigit(r, 1, "the help page", () => /F5 Run/.test(r.status()));
    const help = r.status().trim();
    fnDigit(r, 3, "the prompt", () => /Open:/.test(r.status()));
    return { help, open: r.status().trim() };
  },
  expect: (x) => /F5 Run  F9 Build/.test(x.help) && /^Open:/.test(x.open),
});

// 8a. The match keys on the matrix, with a query set: Ctrl+Down and
// Ctrl+Up go to the next and previous match and say Wrapped past the
// end and start. Up and Down move a line and search for nothing, Shift
// with them selects, and Ctrl with Left and Right moves as they do.
// ^N, ^P and ^G ring and change nothing.
const MATCH = "match one\nplain\nmatch two\nplain\nmatch three\n";
// The line and column, from 1, of offset AT in MATCH as TED holds it.
const place = (at) => { const l = MATCH.replace(/\n/g, "\r\n").slice(0, at).split("\r\n"); return `${l.length}:${l.at(-1).length + 1}`; };
const msg = (r) => (r.status().match(/Found|Wrapped|Not found|No search/) ?? [""])[0];
// The reversed cells: a selection's.
const reversed = (r) => {
  let n = 0;
  const { cols } = r.m.tmsLayout();
  for (let y = 0; y < 23; y++) for (let x = 0; x < cols; x++) if (r.m.cell(y, x) & 0x80) n++;
  return n;
};
/** TED on MATCH.TXT with the query "match" found once from the top. */
function matched(ted) {
  const r = start(ted, "MATCH.TXT", { "MATCH.TXT": MATCH });
  burst(r.m, "\x06match\r", "the find", () => msg(r) !== "");
  return r;
}
/**
 * KEY with MOD on the matrix, until the cursor or the status row changes
 * or the bell rings; then the cursor, the message and the reversed cells.
 */
function step(r, mod, key, what) {
  const was = r.status(), cursor = word(r.m, CURSOR);
  r.at();
  press(r, mod, key, what, () => word(r.m, CURSOR) !== cursor || r.status() !== was || r.since().includes("\x07"));
  return { at: place(word(r.m, CURSOR)), msg: msg(r), rev: reversed(r), bell: r.since().includes("\x07") };
}
const places = (s) => s.map((x) => `${x.at} ${x.msg}`.trim()).join(", ");
cases.push({
  id: "matrix-ctrl-match",
  run(ted) {
    const r = matched(ted), first = { at: place(word(r.m, CURSOR)), msg: msg(r) };
    const down = [1, 2, 3].map((i) => step(r, CTRL, DOWN, `Ctrl+Down ${i}`));
    const up = [1, 2, 3].map((i) => step(r, CTRL, UP, `Ctrl+Up ${i}`));
    const all = [...down, ...up];
    return { first: places([first]), down: places(down), up: places(up), rev: all.map((x) => x.rev).join(), bell: all.some((x) => x.bell) };
  },
  expect: (x) => x.first === "1:1 Found" && x.down === "3:1 Found, 5:1 Found, 1:1 Wrapped"
    && x.up === "5:1 Wrapped, 3:1 Found, 1:1 Found" && x.rev === "0,0,0,0,0,0" && !x.bell,
});
cases.push({
  id: "matrix-up-down",
  run(ted) {
    const r = matched(ted);
    const moves = [step(r, undefined, DOWN, "Down"), step(r, undefined, DOWN, "Down again"), step(r, undefined, UP, "Up")];
    return { moves: places(moves), rev: moves.map((x) => x.rev).join(), status: r.status().trim(), bell: moves.some((x) => x.bell), length: word(r.m, LENGTH) };
  },
  expect: (x) => x.moves === "2:1, 3:1, 2:1" && x.rev === "0,0,0" && /L2 C1/.test(x.status) && !x.bell && x.length === MATCH.length + 5,
});
cases.push({
  id: "matrix-shift-select",
  run(ted) {
    const r = matched(ted);
    const moves = [step(r, SHIFT, DOWN, "Shift+Down"), step(r, SHIFT, DOWN, "Shift+Down again"), step(r, SHIFT, UP, "Shift+Up")];
    return { rev: moves.map((x) => x.rev), status: r.status().trim(), msgs: moves.map((x) => x.msg).join(), bell: moves.some((x) => x.bell) };
  },
  expect: (x) => x.rev[0] > 0 && x.rev[1] > x.rev[0] && x.rev[2] === x.rev[0] && /L2 C1/.test(x.status) && x.msgs === ",," && !x.bell,
});
cases.push({
  id: "matrix-ctrl-left-right",
  run(ted) {
    const r = matched(ted);
    const moves = [step(r, CTRL, RIGHT, "Ctrl+Right"), step(r, CTRL, RIGHT, "Ctrl+Right again"), step(r, CTRL, LEFT, "Ctrl+Left")];
    return { moves: places(moves), rev: moves.map((x) => x.rev).join(), status: r.status().trim(), bell: moves.some((x) => x.bell) };
  },
  expect: (x) => x.moves === "1:2, 1:3, 1:2" && x.rev === "0,0,0" && /L1 C2/.test(x.status) && !x.bell,
});
cases.push({
  id: "matrix-ctrl-n-p-g-retired",
  run(ted) {
    const r = matched(ted), m = r.m;
    const look = () => JSON.stringify({ screen: m.screen().slice(0, 23), cursor: word(m, CURSOR), length: word(m, LENGTH) });
    const before = look();
    const keys = ["n", "p", "g"].map((c) => {
      const s = step(r, CTRL, letter(c), `Ctrl+${c.toUpperCase()}`);
      return { key: `^${c.toUpperCase()}`, bell: s.bell, same: look() === before, status: r.status().trim() };
    });
    const typed = step(r, undefined, letter("x"), "a typed x");
    return { keys, typed: word(m, LENGTH) - JSON.parse(before).length, bell: typed.bell, top: m.screen()[0].trimEnd(), status: r.status().trim() };
  },
  expect: (x) => x.keys.every((k) => k.bell && k.same && /L1 C1/.test(k.status)) && x.typed === 1 && !x.bell
    && x.top === "xmatch one" && /L1 C2/.test(x.status),
});

// 9. RST 1 to RST 5 (0008h to 002Fh) are the running program's: TED writes
// its five jumps at its start and saves nothing, and the warm boot it ends
// with sweeps them (Origo KD-434). Each slot holds its routine's first
// instructions and a jump on. RST 6, the debugger's, stays as it was: a
// marker put there at the prompt is still there while TED edits, and after
// a chain the TED that comes back has written its slots again.
const slots = (m) => Array.from({ length: 40 }, (_, i) => m.read(8 + i));
// TED's five slots are copied whole from its own image, so the 40 bytes
// appear there as one run, and they are not the swept defaults.
const SWEPT = Array.from({ length: 40 }, (_, i) => (i % 8 === 7 ? 0xc9 : 0));
const jumps = (m, ted) => { const b = slots(m); return JSON.stringify(b) !== JSON.stringify(SWEPT) && Buffer.from(ted).includes(Buffer.from(b)); };
const RST6 = [0xc3, 0x34, 0x12, 0, 0, 0, 0, 0xc9];
const rst6 = (m) => Array.from({ length: 8 }, (_, i) => m.read(0x30 + i));
cases.push({
  id: "rst-vectors",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM }, {}, (m) => RST6.forEach((b, i) => m.write(0x30 + i, b)));
    const x = { during: jumps(r.m, ted), rst6: JSON.stringify(rst6(r.m)) === JSON.stringify(RST6) };
    r.at();
    build(r, F9, "the build's return", () => back(r));
    x.again = jumps(r.m, ted);
    return x;
  },
  expect: (x) => x.during && x.rst6 && x.again,
});

// 10. The .ASM round of Tecos's test/ted.test.mjs, less its retired
// debug step: F9 at the error, the fix, F9, F5. The first F9 asks and
// makes HELLO.ASM the root, so the second and F5 build at once, and F5
// builds again before it runs.
cases.push({
  id: "asm-round",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    const x = {};
    r.at();
    build(r, F9, "the failed build's return", () => back(r) && /operands are not valid/.test(r.status()));
    x.tasLine = chainedTo(r, "A:TAS HELLO\\.ASM");
    x.errCursor = word(r.m, CURSOR);
    keys(r.m, ";", "the fix", () => /L2 C3/.test(r.status()));
    r.at();
    burst(r.m, F9, "the good build's return", () => back(r) && /TED +HELLO\.ASM/.test(r.status()));
    x.written = /HELLO\.COM written/.test(r.since());
    x.asked = asks(r) || /Build: /.test(r.since());
    x.goodCursor = word(r.m, CURSOR);
    r.at();
    burst(r.m, F5, "the program and the wait", () => /Press a key/.test(r.since()));
    x.ran = chainedTo(r, "HELLO\\r\\nHI");
    x.rebuilt = chainedTo(r, "A:TAS HELLO\\.ASM");
    x.runAsked = /Run: /.test(r.since());
    keys(r.m, " ", "TED again", () => /L2 C3/.test(r.status()));
    x.backCursor = word(r.m, CURSOR);
    x.root = root(r.image);
    x.violations = r.m.violations;
    return x;
  },
  expect: (x) => x.tasLine && x.errCursor === 12 && x.written && !x.asked && x.goodCursor === 13 && x.ran && x.rebuilt && !x.runAsked
    && x.backCursor === 13 && x.root === "HELLO.ASM" && !x.violations.length,
});

// 11. A plain .TXT with no root: F9 and F5 each ask with nothing filled
// in. Enter alone stays on No name, and NOTES.TXT, not a source, on No
// source; neither chains or writes a file.
cases.push({
  id: "txt-none",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES });
    const x = { asks: [], statuses: [] };
    r.at();
    for (const [k, answer] of [[F9, ""], [F5, "notes.txt"]]) {
      burst(r.m, k, "the prompt", () => asks(r));
      x.asks.push(r.status().trim());
      burst(r.m, `${answer}\r`, "the answer", () => !asks(r));
      x.statuses.push(r.status().trim());
    }
    x.chained = chained(r);
    x.names = names(r.image);
    x.root = root(r.image);
    return x;
  },
  expect: (x) => /^Build: *$/.test(x.asks[0]) && /^Run: *$/.test(x.asks[1]) && /No name/.test(x.statuses[0]) && /No source/.test(x.statuses[1])
    && !x.chained && !x.names.includes("TED.ERR") && !x.names.includes("TED.PRJ") && x.root === "",
});

// The root's cases. Each reads the chained line, TED.SES's root and the
// screen.
const ses = (r) => ({ "TED.SES": session(r) });

// R1. No root, F9 in SPRITES.ASM: Build: SPRITES.ASM. Typing GAME
// replaces it whole, and Enter chains TAS GAME.ASM and records the root.
cases.push({
  id: "root-first-key",
  run(ted) {
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": GOODASM, "GAME.ASM": GOODASM });
    r.at();
    burst(r.m, F9, "the prompt", () => asks(r));
    const ask = r.status().trim();
    burst(r.m, "game", "the name", () => /game/.test(r.status()));
    const typed = r.status().trim();
    burst(r.m, "\r", "the build's return", () => back(r));
    return { ask, typed, line: chainedTo(r, "A:TAS GAME\\.ASM"), root: root(r.image), names: names(r.image), status: r.status().trim() };
  },
  expect: (x) => /^Build: SPRITES\.ASM *$/.test(x.ask) && /^Build: game *$/.test(x.typed) && x.line && x.root === "GAME.ASM" && x.names.includes("GAME.COM"),
});

// R2. F9 and F5 in the root: no prompt. F9 chains TAS at once, and F5
// builds and runs.
cases.push({
  id: "root-no-prompt",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM }, ses("HELLO.ASM"));
    r.at();
    burst(r.m, F9, "the build's return", () => back(r) && /TED +HELLO\.ASM/.test(r.status()));
    const x = { asked: /Build: /.test(r.since()), line: chainedTo(r, "A:TAS HELLO\\.ASM") };
    x.run = f5run(r, "the program and the wait");
    x.root = root(r.image);
    return x;
  },
  expect: (x) => !x.asked && x.line && x.run.built && x.run.ran && !x.run.asked && x.root === "HELLO.ASM",
});

// R3. F9 outside the root: Build: GAME.ASM, and Enter keeps it. The
// buffer is saved first, under its own name.
cases.push({
  id: "root-outside",
  run(ted) {
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": NOTES, "GAME.ASM": GOODASM }, ses("GAME.ASM"));
    keys(r.m, "x", "an edit", () => /L1 C2/.test(r.status()));
    r.at();
    burst(r.m, F9, "the prompt", () => asks(r));
    const ask = r.status().trim();
    burst(r.m, "\r", "the build's return", () => back(r));
    return { ask, line: chainedTo(r, "A:TAS GAME\\.ASM"), root: root(r.image), sprites: text(r.image, "SPRITES.ASM"), game: text(r.image, "GAME.ASM") };
  },
  expect: (x) => /^Build: GAME\.ASM *$/.test(x.ask) && x.line && x.root === "GAME.ASM" && /^xhello/.test(x.sprites) && /LD A,25/.test(x.game),
});

// R4. Backspace first edits the filled-in name, and a new name changes
// the root.
cases.push({
  id: "root-backspace",
  run(ted) {
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": GOODASM, "GAME.ASM": GOODASM }, ses("GAME.ASM"));
    r.at();
    burst(r.m, F9, "the prompt", () => asks(r));
    burst(r.m, "\b", "a Backspace", () => /GAME\.AS\b/.test(r.status()));
    const edited = r.status().trim();
    burst(r.m, "X", "a key", () => /GAME\.ASX/.test(r.status()));
    const appended = r.status().trim();
    burst(r.m, "\x7f".repeat(8) + "sprites", "the new name", () => /sprites/.test(r.status()));
    const typed = r.status().trim();
    burst(r.m, "\r", "the build's return", () => back(r));
    return { edited, appended, typed, line: chainedTo(r, "A:TAS SPRITES\\.ASM"), root: root(r.image) };
  },
  expect: (x) => /^Build: GAME\.AS *$/.test(x.edited) && /^Build: GAME\.ASX *$/.test(x.appended) && /^Build: sprites *$/.test(x.typed) && x.line && x.root === "SPRITES.ASM",
});

// R5. Esc at Build: saves nothing, chains nothing and changes nothing:
// the edit stays unsaved and TED.SES is as it was.
cases.push({
  id: "root-esc",
  run(ted) {
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": NOTES, "GAME.ASM": GOODASM }, ses("GAME.ASM"));
    keys(r.m, "x", "an edit", () => /L1 C2/.test(r.status()));
    const before = { ses: bytes(r.image, "TED.SES").toString("hex"), names: names(r.image) };
    r.at();
    burst(r.m, F9, "the prompt", () => asks(r));
    burst(r.m, "zzz\x1b", "Esc", () => !asks(r));
    return {
      status: r.status().trim(), chained: chained(r), same: bytes(r.image, "TED.SES").toString("hex") === before.ses,
      names: names(r.image), before: before.names, sprites: text(r.image, "SPRITES.ASM"), root: root(r.image),
    };
  },
  expect: (x) => !x.chained && x.same && JSON.stringify(x.names) === JSON.stringify(x.before) && x.sprites === NOTES
    && /\*/.test(x.status.slice(0, 20)) && x.root === "GAME.ASM",
});

// R6. A name that is not .ASM: No source, the root unchanged and
// nothing saved or chained.
cases.push({
  id: "root-not-source",
  run(ted) {
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": NOTES, "GAME.ASM": GOODASM, "NOTES.TXT": NOTES }, ses("GAME.ASM"));
    keys(r.m, "x", "an edit", () => /L1 C2/.test(r.status()));
    const before = bytes(r.image, "TED.SES").toString("hex");
    r.at();
    build(r, F9, "No source", () => /No source/.test(r.status()), "notes.txt");
    return { status: r.status().trim(), chained: chained(r), same: bytes(r.image, "TED.SES").toString("hex") === before, sprites: text(r.image, "SPRITES.ASM"), root: root(r.image) };
  },
  expect: (x) => /No source/.test(x.status) && !x.chained && x.same && x.sprites === NOTES && x.root === "GAME.ASM",
});

// R6b. A name with a ! would split the chained line: No source, before
// anything is saved, and nothing chained or changed.
cases.push({
  id: "root-split-name",
  run(ted) {
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": NOTES, "GAME.ASM": GOODASM }, ses("GAME.ASM"));
    keys(r.m, "x", "an edit", () => /L1 C2/.test(r.status()));
    const before = bytes(r.image, "TED.SES").toString("hex"), namesBefore = names(r.image);
    r.at();
    build(r, F9, "No source", () => /No source/.test(r.status()), "a!b");
    return {
      status: r.status().trim(), chained: chained(r), same: bytes(r.image, "TED.SES").toString("hex") === before,
      sprites: text(r.image, "SPRITES.ASM"), names: names(r.image), namesBefore, root: root(r.image),
    };
  },
  expect: (x) => /No source/.test(x.status) && /\*/.test(x.status.slice(0, 20)) && !x.chained && x.same && x.sprites === NOTES
    && JSON.stringify(x.names) === JSON.stringify(x.namesBefore) && x.root === "GAME.ASM",
});

// R7. The root's file gone: the prompt offers the buffer's name. In a
// .TXT with no root it is empty.
cases.push({
  id: "root-gone",
  run(ted) {
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": GOODASM }, ses("GAME.ASM"));
    burst(r.m, F9, "the prompt", () => asks(r));
    const x = { asm: r.status().trim() };
    burst(r.m, "\x1b", "Esc", () => !asks(r));
    const t = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES });
    burst(t.m, F9, "the prompt", () => asks(t));
    x.txt = t.status().trim();
    return x;
  },
  expect: (x) => /^Build: SPRITES\.ASM *$/.test(x.asm) && /^Build: *$/.test(x.txt),
});

// R7b. A bare start with no work file and the root's file gone opens
// the area's only .ASM, not an empty buffer named for the root.
cases.push({
  id: "root-gone-bare",
  run(ted) {
    const r = start(ted, null, { "SPRITES.ASM": GOODASM }, ses("GAME.ASM"));
    return { status: r.status().trim(), length: word(r.m, LENGTH) };
  },
  expect: (x) => /TED +SPRITES\.ASM/.test(x.status) && !/\*/.test(x.status.slice(0, 20)) && x.length > 0,
});

// R8. An error in SPRITES.ASM, included by the root GAME.ASM, opens
// SPRITES.ASM at its line and column, line 2 column 2, from GAME.ASM,
// with the error on the status row.
cases.push({
  id: "root-error-include",
  run(ted) {
    const r = start(ted, "GAME.ASM", { "GAME.ASM": GAME, "SPRITES.ASM": SPRITES }, ses("GAME.ASM"));
    r.at();
    burst(r.m, F9, "the failed build's return", () => back(r) && /TED +SPRITES\.ASM/.test(r.status()));
    return { line: chainedTo(r, "A:TAS GAME\\.ASM"), status: r.status().trim(), cursor: word(r.m, CURSOR), root: root(r.image) };
  },
  expect: (x) => x.line && /TED +SPRITES\.ASM +operands are not valid/.test(x.status) && x.cursor === SPRITES2 + 1 && x.root === "GAME.ASM",
});

// R9. F5 with a current build builds again, then runs the program with
// no tail and Press a key, and leaves no TED.ERR. F5 after a failed
// build runs nothing.
cases.push({
  id: "root-f5-builds",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": ECHO }, ses("HELLO.ASM"));
    const runs = [];
    for (const i of [1, 2]) {
      r.at();
      burst(r.m, F5, `run ${i}`, () => /Press a key/.test(r.since()));
      const out = r.since();
      runs.push({ built: chainedTo(r, "A:TAS HELLO\\.ASM"), tail: new RegExp(`${CCP}HELLO\\r\\n\\[\\]`).test(out), names: names(r.image) });
      keys(r.m, " ", "TED again", () => /TED +HELLO\.ASM/.test(r.status()));
    }
    keys(r.m, " LD A,256\r", "an error", () => /L2 C/.test(r.status()));
    r.at();
    burst(r.m, F5, "the failed build's return", () => back(r) && /operands are not valid/.test(r.status()));
    const failed = { built: chainedTo(r, "A:TAS HELLO\\.ASM"), ran: new RegExp(`${CCP}HELLO\\r\\n`).test(r.since()), wait: /Press a key/.test(r.since()) };
    return { runs, failed };
  },
  expect: (x) => x.runs.every((y) => y.built && y.tail && !y.names.includes("TED.ERR")) && x.failed.built && !x.failed.ran && !x.failed.wait,
});

// R10. A version 3 TED.SES reads as fresh, so its root is asked for again,
// and a TED.PRJ on the card is ignored and left alone.
cases.push({
  id: "root-old-session",
  run(ted) {
    const prj = "MAIN   GAME.ASM\r\n";
    const r = start(ted, "SPRITES.ASM", { "SPRITES.ASM": GOODASM, "GAME.ASM": GOODASM, "TED.PRJ": prj }, { "TED.SES": session("GAME.ASM", 3) });
    const x = { start: r.status().trim(), version: bytes(r.image, "TED.SES")[0], root: root(r.image) };
    burst(r.m, F9, "the prompt", () => asks(r));
    x.ask = r.status().trim();
    burst(r.m, "\x1b", "Esc", () => !asks(r));
    x.prj = text(r.image, "TED.PRJ");
    return x;
  },
  expect: (x) => /TED +SPRITES\.ASM/.test(x.start) && !/PRJ/.test(x.start) && x.version === 4 && x.root === "" && /^Build: SPRITES\.ASM *$/.test(x.ask)
    && x.prj === "MAIN   GAME.ASM\n",
});

// R11. Find: and Open: still append to their filled-in text, after a
// Build: prompt has been seen and left.
cases.push({
  id: "root-prompts-append",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM, "NOTES.TXT": NOTES });
    open(r, "notes.txt", () => /TED +NOTES\.TXT/.test(r.status()));
    burst(r.m, F9, "the prompt", () => asks(r));
    burst(r.m, "\x1b", "Esc", () => !asks(r));
    burst(r.m, "\x06", "Find:", () => /Find:/.test(r.status()));
    burst(r.m, "hel\r", "a search", () => !/Find:/.test(r.status()));
    burst(r.m, "\x06", "Find: again", () => /Find:/.test(r.status()));
    burst(r.m, "l", "a key", () => /Find: hell/.test(r.status()));
    const find = r.status().trim();
    burst(r.m, "\x1b", "Esc", () => !/Find:/.test(r.status()));
    burst(r.m, F3, "Open:", () => /Open:/.test(r.status()));
    burst(r.m, "X", "a key", () => /Open: HELLO\.ASMX/.test(r.status()));
    const opn = r.status().trim();
    burst(r.m, "\x1b", "Esc", () => !/Open:/.test(r.status()));
    return { find, open: opn };
  },
  expect: (x) => /^Find: hell *$/.test(x.find) && /^Open: HELLO\.ASMX *$/.test(x.open),
});

// R12. An unnamed buffer: Build: is empty, then Save as: asks. Esc at
// Save as: records no root and chains nothing. Named, the build goes on.
cases.push({
  id: "root-unnamed",
  run(ted) {
    const r = start(ted, null, { "NOTES.TXT": NOTES });
    keys(r.m, " LD A,1\rRET\r", "a program", () => /L3 C/.test(r.status()));
    r.at();
    burst(r.m, F9, "the prompt", () => asks(r));
    const x = { ask: r.status().trim() };
    burst(r.m, "game\r", "Save as:", () => /Save as:/.test(r.status()));
    x.save = r.status().trim();
    burst(r.m, "\x1b", "Esc", () => !/Save as:/.test(r.status()));
    x.escRoot = root(r.image);
    x.escChained = chained(r);
    x.escNames = names(r.image);
    build(r, F9, "Save as:", () => /Save as:/.test(r.status()), "game");
    burst(r.m, "game.asm\r", "the build's return", () => back(r) && /TED +GAME\.ASM/.test(r.status()));
    x.line = chainedTo(r, "A:TAS GAME\\.ASM");
    x.root = root(r.image);
    x.names = names(r.image);
    return x;
  },
  expect: (x) => /^Build: *$/.test(x.ask) && /^Save as:/.test(x.save) && x.escRoot === "" && !x.escChained && !x.escNames.includes("GAME.ASM")
    && x.line && x.root === "GAME.ASM" && x.names.includes("GAME.COM"),
});

// R13. A start with a name on the tail keeps the root.
cases.push({
  id: "root-tail-keeps",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES, "GAME.ASM": GOODASM }, ses("GAME.ASM"));
    const x = { root: root(r.image) };
    burst(r.m, F9, "the prompt", () => asks(r));
    x.ask = r.status().trim();
    burst(r.m, "\x1b", "Esc", () => !asks(r));
    return x;
  },
  expect: (x) => x.root === "GAME.ASM" && /^Build: GAME\.ASM *$/.test(x.ask),
});

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  ({ CURSOR, LENGTH } = tedAddrs(path));
  for (const c of cases) {
    let result;
    try {
      result = c.run(ted);
    } catch (error) {
      result = { error: String(error.message).split("\n")[0], screen: lastScreen() };
    }
    const ok = c.recordOnly ? !result.error : !result.error && c.expect(result);
    if (!ok) failed++;
    console.log(JSON.stringify({ image: basename(path), case: c.id, ok, ...result }));
  }
}
process.exit(failed ? 1 : 0);
