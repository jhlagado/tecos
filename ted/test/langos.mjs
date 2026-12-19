// TED's language table on Tecos, in emulation.
// Usage: TECOS=/path/to/tecos [BAZC=/path/to/baza/dist] node ted/test/langos.mjs TED.COM...
// TECOS is a Tecos checkout with build/tecos/tecos.rom built. Each
// TED.COM given runs every case on a fresh card; one JSON line per case
// reports what the card and screen show. Exit 1 if a case fails. Where
// Tecos has SHELL.SVC, the card boots with it, since TED's chained lines
// come back to TED only under the shell.
//
// BAZC.COM here is a stand-in, assembled by dist/TAS.COM from the source
// below: it writes TED.ERR, or deletes it and writes NAME.COM, as the
// real BAZC does for TED. BAZ.COM, the interpreter F5 runs a .BAS with,
// is a stand-in too: it prints a line, or writes TED.ERR.
// With BAZC set to a folder holding the real BAZC.COM and BAZC.RTL, one
// more case compiles a good program with them with F9 and runs it from
// the CCP. It is recorded, not judged: BAZA 1.0.0, as the compiler was
// named then, does not delete TED.ERR, and a later one does.

import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { RAMFILL, tedAddrs } from "./tedsym.mjs";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const TECOS = process.env.TECOS;
if (!TECOS) throw new Error("set TECOS to a built Tecos checkout");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));
const { assemble } = await import(pathToFileURL(resolve(ROOT, "tools/tas.mjs")));

const LIMIT = 100_000_000; // each step's cycles
const TAS = new Uint8Array(readFileSync(resolve(ROOT, "dist/TAS.COM")));
let CURSOR; // the cursor's offset in the text, from the image's ted.sym

// A BASIC program; line 3 is the one the failing stand-in names.
// BASIC samples are lowercase and spaced out; quoted strings stay as written.
const GOOD = '10 print "HI"\n20 a = 1\n30 print a\n40 end\n';
const LINE3 = '10 print "HI"\r\n20 a = 1\r\n'.length; // TED keeps the card's CR LF
// The assembler round of Tecos's test/ted.test.mjs: line 2 fails.
const BAD = ' ORG 100H\n LD A,256\n LD DE,MSG\n LD C,9\n CALL 5\n RET\nMSG: DB "HI",13,10,"$"\n';
const GOODASM = BAD.replace("LD A,256", "LD A,25");
const NOTES = "hello\nsecond line\n";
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

// The stand-in's two ways out. Each deletes TED.ERR first, as a
// compile does; a failure then writes its own record, and a success
// writes NAME.COM, a program that prints HI FROM BAS.
const head = `; Stand-in BAZC for TED's tests
 ORG 100H
 LD DE,ERRFCB
 LD C,19
 CALL 5
`;
const tail = `
 LD DE,DONE
 LD C,9
 CALL 5
 RET
ERRFCB: DB 0,"TED     ERR"
 DS 24
OUTFCB: DS 36
`;
const write = (fcb, rec) => `
 LD DE,${fcb}
 LD C,19
 CALL 5
 LD DE,${fcb}
 LD C,22
 CALL 5
 LD DE,${rec}
 LD C,26
 CALL 5
 LD DE,${fcb}
 LD C,21
 CALL 5
 LD DE,${fcb}
 LD C,16
 CALL 5
 LD DE,80H
 LD C,26
 CALL 5
`;
const FAILSRC = (text) => `${head}${write("ERRFCB", "ERRREC")}${tail}DONE: DB "1 error",13,10,"$"
ERRREC: DB "${text}",13,10
 DS 128-${text.length + 2}
`;
// A failure whose record holds BYTES, then CR LF.
const FAILBYTES = (bytes) => `${head}${write("ERRFCB", "ERRREC")}${tail}DONE: DB "1 error",13,10,"$"
ERRREC: DB ${[...bytes, 13, 10].join(",")}
 DS ${126 - bytes.length}
`;
const GOODSRC = `${head}
 LD HL,5CH
 LD DE,OUTFCB
 LD BC,9
 LDIR
 LD HL,COMTYP
 LD BC,3
 LDIR
${write("OUTFCB", "PROG")}${tail}DONE: DB "COM written",13,10,"$"
COMTYP: DB "COM"
PROG: DB 11H,09H,01H,0EH,09H,0CDH,05H,00H,0C9H
 DB "HI FROM BAS",13,10,"$"
 DS 128-23
`;
async function stand(src, tool = "BAZC") {
  const dir = mkdtempSync(join(tmpdir(), "bazastub-"));
  writeFileSync(join(dir, `${tool}.ASM`), src.replace(/\n/g, "\r\n") + "\x1a", "latin1");
  const r = await assemble({ dir, root: `${tool}.ASM`, out: `${tool}.COM` });
  if (r.code) throw new Error(`the stand-in did not assemble: ${r.console}`);
  return r.bytes;
}
const STAND = {
  good: await stand(GOODSRC),
  fail: await stand(FAILSRC("HELLO.BAS:3:1: SYNTAX ERROR")),
  baz: await stand(`${head}${tail}DONE: DB "HI FROM BAZ",13,10,"$"\n`, "BAZ"),
  bazFail: await stand(FAILSRC("HELLO.BAS:3:1: SYNTAX ERROR"), "BAZ"),
  // LF, BEL, ESC and a byte with bit 7 set inside the text, and the
  // same text without them.
  noisy: await stand(FAILBYTES([...Buffer.from("HELLO.BAS:3:1: BAD"), 10, 88, 7, 89, 27, 90, 0xc1, ...Buffer.from("END")])),
  quiet: await stand(FAILBYTES([...Buffer.from("HELLO.BAS:3:1: BADXYZEND")])),
};

let current = null;
const lastScreen = () => current?.screen().filter((l) => l.trim()) ?? [];
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const text = (image, name) => {
  const v = volume(image, "A");
  return v.find(name) ? Buffer.from(v.read(name, { text: true })).toString("latin1") : null;
};
const names = (image) => volume(image, "A").list().map((f) => f.name ?? f).sort();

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

/** A card with TED, TAS, BAZC and FILES on A:, booted, with TED started on NAME. */
function start(ted, name, files, baza = STAND.good, extra = {}, prep = () => {}, width = 80) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("TAS.COM", TAS);
  if (baza) a.write("BAZC.COM", baza);
  a.write("BAZ.COM", STAND.baz);
  for (const [n, b] of Object.entries(extra)) a.write(n, b);
  for (const [n, body] of Object.entries(files)) a.write(n, Buffer.from(body, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width, matrix: true, ramFill: RAMFILL });
  current = m;
  const r = { m, image, mark: 0 };
  r.since = () => m.text(r.mark);
  r.status = () => m.screen()[23];
  r.at = () => { r.mark = m.output.length; };
  prep(m);
  keys(m, `ted ${name.toLowerCase()}\r`, "TED", () => new RegExp(`TED +${name.replace(".", "\\.")}`).test(r.status()));
  return r;
}
const back = (r) => /TED\r\n/.test(r.since()); // the chained !TED has run
const prompt = (r) => r.m.screen().some((l) => /^A(?::[^>\r\n]*)?>/.test(l));

const cases = [];
const CCP = "A(?::[^>\\r\\n]*)?>";
const chainedTo = (r, line) => new RegExp(`${CCP}${line}\\r\\n`).test(r.since());
const chained = (r) => new RegExp(CCP).test(r.since());

/** F3, then the answer: the prefilled name cleared, NAME typed, or Enter alone with NAME empty. */
function open(r, name, done) {
  burst(r.m, F3, "the prompt", () => /Open:/.test(r.status()));
  burst(r.m, name ? "\b".repeat(16) + name + "\r" : "\r", "the open", done);
}

// 1. F9 on a .BAS chains BAZC with the name and its type, as for TAS,
// and the good build teaches TED.PRJ its MAIN, learned from BAZC.
cases.push({
  id: "bas-build",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    burst(r.m, F9, "the build's return", () => back(r) && /TED\.PRJ: HELLO\.BAS/.test(r.status()));
    return {
      line: chainedTo(r, "A:BAZC HELLO\\.BAS"),
      written: /COM written/.test(r.since()),
      status: r.status().trim(),
      prj: text(r.image, "TED.PRJ"),
      names: names(r.image),
    };
  },
  expect: (x) => x.line && x.written && /MAIN +HELLO\.BAS ; learned from BAZC\r?\n/.test(x.prj) && x.names.includes("HELLO.COM") && !x.names.includes("TED.ERR"),
});

// 2. A failed compile's TED.ERR names HELLO.BAS:3:1. TED comes back on
// line 3 of the .BAS, column 1, with the message in place of the place.
cases.push({
  id: "bas-error",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD }, STAND.fail);
    r.at();
    burst(r.m, F9, "the failed build's return", () => back(r) && /SYNTAX ERROR/.test(r.status()));
    return { status: r.status().trim(), cursor: word(r.m, CURSOR), names: names(r.image) };
  },
  expect: (x) => / HELLO\.BAS +SYNTAX ERROR/.test(x.status) && x.cursor === LINE3 && !x.names.includes("HELLO.COM"),
});

// 2b. The same error after ^Q: a bare TED opens the .BAS at the place
// TED.ERR named.
cases.push({
  id: "bas-error-opens",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD }, STAND.fail);
    r.at();
    burst(r.m, F9, "the failed build's return", () => back(r) && /SYNTAX ERROR/.test(r.status()));
    keys(r.m, "\x11", "the prompt", () => prompt(r));
    r.at();
    keys(r.m, "ted\r", "a bare TED", () => /TED +HELLO\.BAS/.test(r.status()));
    return { status: r.status().trim(), cursor: word(r.m, CURSOR) };
  },
  expect: (x) => /L3 C1/.test(x.status) && x.cursor === LINE3,
});

// 2d. The status row shows a diagnostic's printable bytes only: its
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
        const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD }, STAND[kind], {}, () => {}, width);
        r.at();
        burst(r.m, F9, "the failed build's return", () => back(r) && /BAD/.test(r.m.screen().join("\n")));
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

// 2c. F3 opens another file; F3 again offers the previous file's name,
// and Enter flips back to HELLO.BAS at its place, line 3. A third F3
// offers NOTES.TXT.
cases.push({
  id: "f3-open-flip",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD, "NOTES.TXT": NOTES });
    keys(r.m, "\x04\x04", "line 3", () => /L3 C1/.test(r.status()));
    burst(r.m, F3, "the first prompt", () => /Open:/.test(r.status()));
    const first = r.status().trim();
    keys(r.m, "notes.txt\r", "NOTES.TXT", () => /TED +NOTES\.TXT/.test(r.status()));
    burst(r.m, F3, "the second prompt", () => /Open:/.test(r.status()));
    const offered = r.status().trim();
    keys(r.m, "\r", "the flip", () => /TED +HELLO\.BAS/.test(r.status()));
    const x = { first, offered, status: r.status().trim(), cursor: word(r.m, CURSOR) };
    burst(r.m, F3, "the third prompt", () => /Open:/.test(r.status()));
    x.third = r.status().trim();
    keys(r.m, "\x1b", "Esc", () => !/Open:/.test(r.status()));
    x.after = r.status().trim();
    return x;
  },
  expect: (x) => /^Open: *$/.test(x.first) && /^Open: HELLO\.BAS *$/.test(x.offered) && /L3 C1/.test(x.status) && x.cursor === LINE3
    && /^Open: NOTES\.TXT *$/.test(x.third) && /TED +HELLO\.BAS/.test(x.after),
});

// 2d. A name other than the one offered opens that file instead.
cases.push({
  id: "f3-open-other",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD, "NOTES.TXT": NOTES, "OTHER.TXT": NOTES });
    open(r, "notes.txt", () => /TED +NOTES\.TXT/.test(r.status()));
    open(r, "other.txt", () => /TED +OTHER\.TXT/.test(r.status()));
    burst(r.m, F3, "the prompt", () => /Open:/.test(r.status()));
    return { status: r.status().trim() };
  },
  expect: (x) => /^Open: NOTES\.TXT *$/.test(x.status),
});

// 3. F5 on a .BAS runs it with BAZ, the interpreter: nothing is built,
// and a key after the program brings TED back.
cases.push({
  id: "bas-run-baz",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    burst(r.m, F5, "the program and the wait", () => /Press a key/.test(r.since()));
    const out = r.since();
    keys(r.m, " ", "TED again", () => /TED +HELLO\.BAS/.test(r.status()));
    return { baz: new RegExp(`${CCP}A:BAZ HELLO\\.BAS\\r\\n`).test(out), ran: /HI FROM BAZ\r\n/.test(out), baza: /BAZC/.test(out), names: names(r.image) };
  },
  expect: (x) => x.baz && x.ran && !x.baza && !x.names.includes("HELLO.COM") && !x.names.includes("TED.ERR"),
});

// 3a. F5 saves an edited .BAS before BAZ runs it.
cases.push({
  id: "bas-run-saves",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    keys(r.m, "5 rem\r", "an edit", () => /\*/.test(r.status().slice(0, 20)));
    r.at();
    burst(r.m, F5, "the program and the wait", () => /Press a key/.test(r.since()));
    keys(r.m, " ", "TED again", () => /TED +HELLO\.BAS/.test(r.status()));
    const body = text(r.image, "HELLO.BAS");
    return { saved: /^5 rem\r?\n10 print/.test(body ?? ""), body, status: r.status().trim() };
  },
  expect: (x) => x.saved && !/\*/.test(x.status.slice(0, 20)),
});

// 3b. BAZ's error comes back as a build's does: TED.ERR's place opens.
cases.push({
  id: "bas-run-error",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD }, STAND.good, { "BAZ.COM": STAND.bazFail });
    r.at();
    burst(r.m, F5, "the error's return", () => back(r) && /SYNTAX ERROR/.test(r.status()));
    return { status: r.status().trim(), cursor: word(r.m, CURSOR), wait: /Press a key/.test(r.since()) };
  },
  expect: (x) => / HELLO\.BAS +SYNTAX ERROR/.test(x.status) && x.cursor === LINE3 && !x.wait,
});

// 3c. F9 builds, F5 builds an .ASM and runs it: the terminal sequences
// ESC [ 20 ~ and ESC [ 15 ~, which Tecos also sends for Fn 9 and Fn 5.
cases.push({
  id: "f9-build",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    burst(r.m, F9, "the build's return", () => back(r) && /TED\.PRJ: HELLO\.BAS/.test(r.status()));
    return { line: chainedTo(r, "A:BAZC HELLO\\.BAS"), names: names(r.image) };
  },
  expect: (x) => x.line && x.names.includes("HELLO.COM") && !x.names.includes("TED.ERR"),
});
cases.push({
  id: "f9-build-error",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    r.at();
    burst(r.m, F9, "the failed build's return", () => back(r) && /operands are not valid/.test(r.status()));
    return { tas: chainedTo(r, "A:TAS HELLO\\.ASM"), cursor: word(r.m, CURSOR) };
  },
  expect: (x) => x.tas && x.cursor === 12,
});

// 3d. F7, ESC [ 18 ~, no longer builds; it rings. So does a retired ^T,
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

// 3e. F1 shows ten help pages in turn on the status row, then none;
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
    && /\^F Find  \^N Next/.test(x.pages[2]) && /\^R Repl  \^Q Quit/.test(x.pages[3])
    && /Fn\+Up\/Dn  Pages/.test(x.pages[4]) && /Fn\+< >  Home End/.test(x.pages[5])
    && /\^C Copy  \^X Cut/.test(x.pages[6]) && /\^V Paste  Sh Sel/.test(x.pages[7])
    && /\^P Prev  \^L Line/.test(x.pages[8]) && /\^Y Del  Tab Ind/.test(x.pages[9])
    && /L1 C1/.test(x.pages[10]) && /F5 Run/.test(x.again) && !/F5 Run/.test(x.moved) && /L1 C2/.test(x.moved)
    && !x.chained,
});

// 3f. A source named TED keeps its SAVE files: TED.BAK and TED.$$$ are
// SAVE's, not the project file's, whose own rewrite files are TED.PR$ and
// TED.PRB. A TED.PR$ beside a whole TED.PRJ is an unfinished rewrite and
// goes.
cases.push({
  id: "ted-named-source",
  run(ted) {
    const r = start(ted, "TED.ASM", { "TED.ASM": BAD, "TED.BAK": "old", "TED.$$$": "temp", "TED.PRJ": "MAIN   TED.ASM\n" });
    return { names: names(r.image), prj: text(r.image, "TED.PRJ"), status: r.status().trim() };
  },
  expect: (x) => x.names.includes("TED.BAK") && x.names.includes("TED.$$$") && /MAIN +TED\.ASM/.test(x.prj) && /TED +TED\.ASM/.test(x.status),
});
cases.push({
  id: "project-rewrite-recovery",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD, "TED.PRJ": "MAIN   HELLO.ASM\n", "TED.PR$": "MAIN   HALF\n" });
    return { names: names(r.image), prj: text(r.image, "TED.PRJ") };
  },
  expect: (x) => !x.names.includes("TED.PR$") && /MAIN +HELLO\.ASM/.test(x.prj),
});

// 3g. F5 skips the build when the last build of this source was good,
// nothing has been saved since and NAME.COM is there: a bare TED runs it.
// An edit, a saved other source, or a missing NAME.COM brings the build
// back. F9 always builds.
function f5run(r, what) {
  r.at();
  burst(r.m, F5, what, () => /Press a key/.test(r.since()));
  const out = r.since();
  keys(r.m, " ", "TED again", () => /TED +HELLO\.ASM/.test(r.status()));
  return { built: new RegExp(`${CCP}A:TAS HELLO\\.ASM\\r\\n`).test(out), ran: new RegExp(`${CCP}HELLO\\r\\nHI\\r\\n`).test(out) };
}
cases.push({
  id: "f5-run",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    return f5run(r, "the program and the wait");
  },
  expect: (x) => x.built && x.ran,
});
cases.push({
  id: "f5-skips-current-build",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    return { first: f5run(r, "the first run"), second: f5run(r, "the second run") };
  },
  expect: (x) => x.first.built && x.first.ran && !x.second.built && x.second.ran,
});
cases.push({
  id: "f5-builds-after-edit",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    const first = f5run(r, "the first run");
    keys(r.m, "\x05", "the line end", () => /C\d+/.test(r.status()));
    keys(r.m, " ", "an edit");
    return { first, second: f5run(r, "the run after the edit") };
  },
  expect: (x) => x.first.built && x.second.built && x.second.ran,
});
cases.push({
  id: "f5-builds-after-other-source-saved",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM, "OTHER.ASM": GOODASM });
    const first = f5run(r, "the first run");
    open(r, "other.asm", () => /TED +OTHER\.ASM/.test(r.status()));
    keys(r.m, " ", "an edit");
    keys(r.m, "\x13", "the save", () => !/\*/.test(r.status().slice(0, 20)));
    open(r, "", () => /TED +HELLO\.ASM/.test(r.status()));
    return { first, second: f5run(r, "the run after the save"), names: names(r.image) };
  },
  expect: (x) => x.first.built && x.second.built && x.second.ran,
});
cases.push({
  id: "f5-builds-without-com",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    const first = f5run(r, "the first run");
    keys(r.m, "\x11", "the prompt", () => prompt(r));
    keys(r.m, "era hello.com\r", "the erase", () => /A(?::[^>\r\n]*)?>$/.test(r.m.screen().filter((l) => l.trim()).at(-1) ?? ""));
    r.at();
    keys(r.m, "ted\r", "a bare TED", () => /TED +HELLO\.ASM/.test(r.status()));
    return { first, second: f5run(r, "the run without HELLO.COM") };
  },
  expect: (x) => x.first.built && x.second.built && x.second.ran,
});
cases.push({
  id: "f9-builds-when-current",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM });
    const first = f5run(r, "the first run");
    r.at();
    burst(r.m, F9, "the build's return", () => back(r));
    return { first, built: chainedTo(r, "A:TAS HELLO\\.ASM") };
  },
  expect: (x) => x.first.built && x.built,
});

// 3h. The same keys pressed as Fn+9, Fn+5, Fn+1 and Fn+3 on the TEC-1G's
// matrix keyboard, which Tecos sends as F9, F5, F1 and F3.
function fnDigit(r, d, what, done = () => true) {
  const m = r.m, key = 0x13 + d, kblast = m.sym("KBLAST");
  m.tec1g.applyMatrixKey(0, 2, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, LIMIT, `Fn+${d}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  m.tec1g.applyMatrixKey(0, 2, false);
  m.runUntil(() => m.waitingForInput() && done(), LIMIT, what);
}
cases.push({
  id: "matrix-fn9-build",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    fnDigit(r, 9, "the build's return", () => back(r) && /TED\.PRJ: HELLO\.BAS/.test(r.status()));
    return { line: chainedTo(r, "A:BAZC HELLO\\.BAS"), names: names(r.image) };
  },
  expect: (x) => x.line && x.names.includes("HELLO.COM"),
});
cases.push({
  id: "matrix-fn5-run",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    fnDigit(r, 5, "the program and the wait", () => /Press a key/.test(r.since()));
    return { ran: /HI FROM BAZ\r\n/.test(r.since()) };
  },
  expect: (x) => x.ran,
});
cases.push({
  id: "matrix-fn1-fn3",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    fnDigit(r, 1, "the help page", () => /F5 Run/.test(r.status()));
    const help = r.status().trim();
    fnDigit(r, 3, "the prompt", () => /Open:/.test(r.status()));
    return { help, open: r.status().trim() };
  },
  expect: (x) => /F5 Run  F9 Build/.test(x.help) && /^Open:/.test(x.open),
});

// 3i. RST 1 to RST 5 (0008h to 002Fh) are the running program's: TED writes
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
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": GOODASM }, STAND.good, {}, (m) => RST6.forEach((b, i) => m.write(0x30 + i, b)));
    const x = { during: jumps(r.m, ted), rst6: JSON.stringify(rst6(r.m)) === JSON.stringify(RST6) };
    r.at();
    burst(r.m, F9, "the build's return", () => back(r));
    x.again = jumps(r.m, ted);
    return x;
  },
  expect: (x) => x.during && x.rst6 && x.again,
});

// 4. ^T D is gone with the rest of ^T: on a .BAS ^T rings, chains
// nothing and writes no file.
cases.push({
  id: "no-debug-key-bas",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    const namesBefore = names(r.image);
    r.at();
    keys(r.m, "\x14", "the ring");
    return { bell: r.since().includes("\x07"), chained: chained(r) || /TDB|TBG|TBUG/.test(r.since()), prompt: prompt(r), namesBefore, names: names(r.image) };
  },
  expect: (x) => x.bell && !x.chained && !x.prompt && JSON.stringify(x.names) === JSON.stringify(x.namesBefore),
});

// 5. A TED.PRJ whose MAIN is a .BAS: F9 from a text file builds it
// with BAZC. The bare TED after the build opens MAIN, as for an .ASM
// MAIN.
cases.push({
  id: "bas-main",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES, "HELLO.BAS": GOOD, "TED.PRJ": "MAIN   HELLO.BAS\n" });
    r.at();
    burst(r.m, F9, "the build's return", () => back(r));
    return { line: chainedTo(r, "A:BAZC HELLO\\.BAS"), status: r.status().trim(), names: names(r.image) };
  },
  expect: (x) => x.line && / HELLO\.BAS /.test(x.status) && x.names.includes("HELLO.COM"),
});

// 6. The .ASM round of Tecos's test/ted.test.mjs, less its retired
// debug step: F9 at the error, the fix, F9, F5.
cases.push({
  id: "asm-round",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    const x = {};
    r.at();
    burst(r.m, F9, "the failed build's return", () => back(r) && /operands are not valid/.test(r.status()));
    x.tasLine = chainedTo(r, "A:TAS HELLO\\.ASM");
    x.errCursor = word(r.m, CURSOR);
    keys(r.m, ";", "the fix", () => /L2 C3/.test(r.status()));
    r.at();
    burst(r.m, F9, "the good build's return", () => back(r) && /TED\.PRJ: HELLO\.ASM/.test(r.status()));
    x.written = /HELLO\.COM written/.test(r.since());
    x.goodCursor = word(r.m, CURSOR);
    r.at();
    burst(r.m, F5, "the program and the wait", () => /Press a key/.test(r.since()));
    x.ran = chainedTo(r, "HELLO\\r\\nHI");
    x.rebuilt = chainedTo(r, "A:TAS HELLO\\.ASM");
    keys(r.m, " ", "TED again", () => /L2 C3/.test(r.status()));
    x.backCursor = word(r.m, CURSOR);
    x.prj = text(r.image, "TED.PRJ");
    x.violations = r.m.violations;
    return x;
  },
  expect: (x) => x.tasLine && x.errCursor === 12 && x.written && x.goodCursor === 13 && x.ran && !x.rebuilt && x.backCursor === 13
    && /MAIN +HELLO\.ASM ; learned from TAS\r?\n/.test(x.prj) && !x.violations.length,
});

// 7. A plain .TXT has nothing to build or run: F9 and F5 each stay on
// No source and chain nothing.
const noSource = (files) => (ted) => {
  const r = start(ted, "NOTES.TXT", files);
  const x = { statuses: [] };
  r.at();
  for (const [k, what] of [[F9, "F9"], [F5, "F5"]]) {
    burst(r.m, k, what, () => /No source/.test(r.status()));
    x.statuses.push(r.status().trim());
  }
  x.chained = chained(r);
  x.names = names(r.image);
  return x;
};
cases.push({
  id: "txt-none",
  run: noSource({ "NOTES.TXT": NOTES }),
  expect: (x) => x.statuses.length === 2 && !x.chained && !x.names.includes("TED.ERR") && !x.names.includes("TED.PRJ"),
});

// 7b. A MAIN of a type outside the table, GAME.Z80, is no source: each
// key stays on No source and chains nothing, where TED 75fd6c64 chained
// TAS for any MAIN.
cases.push({
  id: "main-other",
  run: noSource({ "NOTES.TXT": NOTES, "GAME.Z80": BAD, "TED.PRJ": "MAIN   GAME.Z80\n" }),
  expect: (x) => x.statuses.length === 2 && !x.chained && !x.names.includes("TED.ERR") && !x.names.includes("GAME.COM"),
});

// 7c. F5 with an ARGS holding a blank and an &: TED cuts ARGS there, as
// Tecos's shell would split the line, so the program gets the tail
// before it, with no blank at its end, and runs once. Uncut, the shell
// would run the rest, here the program again with Z.
function argsRun(ted, args) {
  const r = start(ted, "HELLO.ASM", { "HELLO.ASM": ECHO, "TED.PRJ": `MAIN   HELLO.ASM\nARGS   ${args}\n` });
  r.at();
  burst(r.m, F5, "the program and the wait", () => /Press a key/.test(r.since()));
  const out = r.since();
  keys(r.m, " ", "TED again", () => /TED +HELLO\.ASM/.test(r.status()));
  return out;
}
cases.push({
  id: "args-amp",
  run(ted) {
    const out = argsRun(ted, "X &HELLO Z");
    return { ran: new RegExp(`${CCP}HELLO X\\r\\n\\[ X\\]\\r\\n`).test(out), runs: out.match(new RegExp(`${CCP}HELLO`, "g"))?.length ?? 0, z: /Z/.test(out) };
  },
  expect: (x) => x.ran && x.runs === 1 && !x.z,
});

// 7d. An & inside a word is text, after a letter or a colon: ARGS goes on
// the line whole.
cases.push({
  id: "args-amp-word",
  run(ted) {
    const out = argsRun(ted, "/M:&HE000 Q&R");
    return { ran: new RegExp(`${CCP}HELLO /M:&HE000 Q&R\\r\\n\\[ /M:&HE000 Q&R\\]\\r\\n`).test(out) };
  },
  expect: (x) => x.ran,
});

// 7e. An & straight after the blank TED puts before ARGS: the program
// gets an empty tail, and nothing of ARGS runs.
cases.push({
  id: "args-amp-lead",
  run(ted) {
    const out = argsRun(ted, "&X Y");
    return { ran: new RegExp(`${CCP}HELLO\\r\\n\\[\\]\\r\\n`).test(out), refused: /X\?/.test(out) };
  },
  expect: (x) => x.ran && !x.refused,
});

// 7f. A MAIN whose name starts with an & would follow TAS's blank on the
// build line and split it: F9 stays on No source and chains nothing.
cases.push({
  id: "main-amp",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES, "&X.ASM": BAD, "TED.PRJ": "MAIN   &X.ASM\n" });
    r.at();
    burst(r.m, F9, "F9", () => /No source/.test(r.status()) || back(r));
    return { status: r.status().trim(), chained: chained(r) };
  },
  expect: (x) => /No source/.test(x.status) && !x.chained,
});

// 8. The real BAZC's dist/ files, if BAZC names their folder: a good
// program compiles with F9 under TED's chain, then runs from the CCP.
if (process.env.BAZC) {
  const dist = process.env.BAZC;
  cases.push({
    id: "baza-real",
    recordOnly: true,
    run(ted) {
      const real = new Uint8Array(readFileSync(join(dist, "BAZC.COM")));
      const rtl = new Uint8Array(readFileSync(join(dist, "BAZC.RTL")));
      const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD }, real, { "BAZC.RTL": rtl });
      r.at();
      burst(r.m, F9, "the compile's return", () => back(r));
      const x = { line: chainedTo(r, "A:BAZC HELLO\\.BAS"), compiled: /COM written/.test(r.since()), status: r.status().trim(), names: names(r.image) };
      x.good = /TED\.PRJ: HELLO\.BAS/.test(x.status);
      keys(r.m, "\x11", "the prompt", () => prompt(r));
      r.at();
      keys(r.m, "hello\r", "the program", () => /A(?::[^>\r\n]*)?>$/.test(r.since()));
      x.output = r.since().split("\r\n").slice(1, -1);
      return x;
    },
  });
}

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  ({ CURSOR } = tedAddrs(path));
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
