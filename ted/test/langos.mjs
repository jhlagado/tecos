// TED's language table on TEC-OS, in emulation.
// Usage: TECOS=/path/to/tec-os [BAZA=/path/to/baza/dist] node ted/test/langos.mjs TED.COM...
// TECOS is a TEC-OS checkout with build/tecos/tecos.rom built. Each
// TED.COM given runs every case on a fresh card; one JSON line per case
// reports what the card and screen show. Exit 1 if a case fails. Where
// TEC-OS has SHELL.SVC, the card boots with it, since TED's chained lines
// come back to TED only under the shell.
//
// BAZA.COM here is a stand-in, assembled by dist/TAS.COM from the source
// below: it writes TED.ERR, or deletes it and writes NAME.COM, as the
// real BAZA does for TED.
// With BAZA set to a folder holding the real BAZA.COM and BAZA.RTL, one
// more case compiles a good program with them and, when the build reads
// as good, runs it with ^T R. It is recorded, not judged: BAZA 1.0.0
// does not delete TED.ERR, and a later BAZA does.

import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const TECOS = process.env.TECOS;
if (!TECOS) throw new Error("set TECOS to a built TEC-OS checkout");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));
const { assemble } = await import(pathToFileURL(resolve(ROOT, "tools/tas.mjs")));

const LIMIT = 100_000_000; // each step's cycles
const TAS = new Uint8Array(readFileSync(resolve(ROOT, "dist/TAS.COM")));
const CURSOR = 0x24ca; // the cursor's offset in the text: TED's workspace is fixed at 2400h

// A BASIC program; line 3 is the one the failing stand-in names.
// BASIC samples are lowercase and spaced out; quoted strings stay as written.
const GOOD = '10 print "HI"\n20 a = 1\n30 print a\n40 end\n';
const LINE3 = '10 print "HI"\r\n20 a = 1\r\n'.length; // TED keeps the card's CR LF
// The assembler round of TEC-OS's test/ted.test.mjs: line 2 fails.
const BAD = ' ORG 100H\n LD A,256\n LD DE,MSG\n LD C,9\n CALL 5\n RET\nMSG: DB "HI",13,10,"$"\n';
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
const head = `; Stand-in BAZA for TED's tests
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
async function stand(src) {
  const dir = mkdtempSync(join(tmpdir(), "bazastub-"));
  writeFileSync(join(dir, "BAZA.ASM"), src.replace(/\n/g, "\r\n") + "\x1a", "latin1");
  const r = await assemble({ dir, root: "BAZA.ASM", out: "BAZA.COM" });
  if (r.code) throw new Error(`the stand-in did not assemble: ${r.console}`);
  return r.bytes;
}
const STAND = {
  good: await stand(GOODSRC),
  fail: await stand(FAILSRC("HELLO.BAS:3:1: SYNTAX ERROR")),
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
 * BDOS 6 reads takes the next byte at once, as a serial terminal or TEC-OS's
 * queued key tail delivers it. Then run as keys() does.
 */
const F5 = "\x1b[15~";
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

/** A card with TED, TAS, BAZA and FILES on A:, booted, with TED started on NAME. */
function start(ted, name, files, baza = STAND.good, extra = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("TAS.COM", TAS);
  if (baza) a.write("BAZA.COM", baza);
  for (const [n, b] of Object.entries(extra)) a.write(n, b);
  for (const [n, body] of Object.entries(files)) a.write(n, Buffer.from(body, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  current = m;
  const r = { m, image, mark: 0 };
  r.since = () => m.text(r.mark);
  r.status = () => m.screen()[23];
  r.at = () => { r.mark = m.output.length; };
  keys(m, `ted ${name.toLowerCase()}\r`, "TED", () => new RegExp(`TED +${name.replace(".", "\\.")}`).test(r.status()));
  return r;
}
const back = (r) => /TED\r\n/.test(r.since()); // the chained !TED has run
const prompt = (r) => r.m.screen().some((l) => /^A(?::[^>\r\n]*)?>/.test(l));

const cases = [];

// 1. ^T B on a .BAS chains BAZA with the name and its type, as for TAS,
// and the good build teaches TED.PRJ its MAIN, learned from BAZA.
cases.push({
  id: "bas-build",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    keys(r.m, "\x14b", "the build's return", () => back(r) && /TED\.PRJ: HELLO\.BAS/.test(r.status()));
    return {
      line: /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()),
      written: /COM written/.test(r.since()),
      status: r.status().trim(),
      prj: text(r.image, "TED.PRJ"),
      names: names(r.image),
    };
  },
  expect: (x) => x.line && x.written && /MAIN +HELLO\.BAS ; learned from BAZA\r?\n/.test(x.prj) && x.names.includes("HELLO.COM") && !x.names.includes("TED.ERR"),
});

// 2. A failed compile's TED.ERR names HELLO.BAS:3:1. TED comes back on
// line 3 of the .BAS, column 1, with the message in place of the place.
cases.push({
  id: "bas-error",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD }, STAND.fail);
    r.at();
    keys(r.m, "\x14b", "the failed build's return", () => back(r) && /SYNTAX ERROR/.test(r.status()));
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
    keys(r.m, "\x14b", "the failed build's return", () => back(r) && /SYNTAX ERROR/.test(r.status()));
    keys(r.m, "\x11", "the prompt", () => prompt(r));
    r.at();
    keys(r.m, "ted\r", "a bare TED", () => /TED +HELLO\.BAS/.test(r.status()));
    return { status: r.status().trim(), cursor: word(r.m, CURSOR) };
  },
  expect: (x) => /L3 C1/.test(x.status) && x.cursor === LINE3,
});

// 2c. A .BAS is a work file: ^T O to a text file, then ^T F, brings
// HELLO.BAS back at its place, line 3.
cases.push({
  id: "bas-flip",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD, "NOTES.TXT": NOTES });
    keys(r.m, "\x04\x04", "line 3", () => /L3 C1/.test(r.status()));
    keys(r.m, "\x14o", "the prompt", () => /Open:/.test(r.status()));
    keys(r.m, "notes.txt\r", "NOTES.TXT", () => /TED +NOTES\.TXT/.test(r.status()));
    keys(r.m, "\x14f", "the flip", () => /TED +HELLO\.BAS/.test(r.status()));
    return { status: r.status().trim(), cursor: word(r.m, CURSOR) };
  },
  expect: (x) => /L3 C1/.test(x.status) && x.cursor === LINE3,
});

// 3. With no TED.ERR after the compile, ^T R runs NAME.COM, then a key
// brings TED back.
cases.push({
  id: "bas-run",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    keys(r.m, "\x14r", "the program and the wait", () => /Press a key/.test(r.since()));
    const ran = /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()) && /A(?::[^>\r\n]*)?>HELLO\r\nHI FROM BAS\r\n/.test(r.since());
    keys(r.m, " ", "TED again", () => /TED +HELLO\.BAS/.test(r.status()));
    return { ran, status: r.status().trim(), names: names(r.image) };
  },
  expect: (x) => x.ran && !x.names.includes("TED.ERR"),
});

// 3b. F7 builds as ^T B does, F5 builds and runs as ^T R does: the
// terminal sequences ESC [ 18 ~ and ESC [ 15 ~, which TEC-OS also sends
// for Fn 7 and Fn 5. F9, ESC [ 20 ~, is not a TED key. Another function key, here Delete's ESC [ 3 ~, is
// read to its end and rings, changing nothing.
cases.push({
  id: "f7-build",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    burst(r.m, "\x1b[18~", "the build's return", () => back(r) && /TED\.PRJ: HELLO\.BAS/.test(r.status()));
    return { line: /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()), status: r.status().trim(), names: names(r.image) };
  },
  expect: (x) => x.line && x.names.includes("HELLO.COM") && !x.names.includes("TED.ERR"),
});
cases.push({
  id: "f7-build-error",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    r.at();
    burst(r.m, "\x1b[18~", "the failed build's return", () => back(r) && /operands are not valid/.test(r.status()));
    return { tas: /A(?::[^>\r\n]*)?>A:TAS HELLO\.ASM\r\n/.test(r.since()), cursor: word(r.m, CURSOR) };
  },
  expect: (x) => x.tas && x.cursor === 12,
});
cases.push({
  id: "f5-run",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    burst(r.m, "\x1b[15~", "the program and the wait", () => /Press a key/.test(r.since()));
    const ran = /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()) && /A(?::[^>\r\n]*)?>HELLO\r\nHI FROM BAS\r\n/.test(r.since());
    keys(r.m, " ", "TED again", () => /TED +HELLO\.BAS/.test(r.status()));
    return { ran, status: r.status().trim() };
  },
  expect: (x) => x.ran,
});
// 3c. A source named TED keeps its SAVE files: TED.BAK and TED.$$$ are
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
// 3d. F5 skips the build when the last build of this source was good,
// nothing has been saved since and NAME.COM is there: a bare TED runs it.
// An edit, a saved other source, or a missing NAME.COM brings the build
// back. F7 always builds.
function f5run(r, what) {
  r.at();
  burst(r.m, F5, what, () => /Press a key/.test(r.since()));
  const out = r.since();
  keys(r.m, " ", "TED again", () => /TED +HELLO\.BAS/.test(r.status()));
  return { built: /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(out), ran: /A(?::[^>\r\n]*)?>HELLO\r\nHI FROM BAS\r\n/.test(out) };
}
cases.push({
  id: "f5-skips-current-build",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    return { first: f5run(r, "the first run"), second: f5run(r, "the second run") };
  },
  expect: (x) => x.first.built && x.first.ran && !x.second.built && x.second.ran,
});
cases.push({
  id: "f5-builds-after-edit",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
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
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD, "OTHER.BAS": GOOD });
    const first = f5run(r, "the first run");
    keys(r.m, "\x14o", "the prompt", () => /Open:/.test(r.status()));
    keys(r.m, "other.bas\r", "OTHER.BAS", () => /TED +OTHER\.BAS/.test(r.status()));
    keys(r.m, " ", "an edit");
    keys(r.m, "\x13", "the save", () => !/\*/.test(r.status().slice(0, 20)));
    keys(r.m, "\x14f", "the flip", () => /TED +HELLO\.BAS/.test(r.status()));
    return { first, second: f5run(r, "the run after the save"), names: names(r.image) };
  },
  expect: (x) => x.first.built && x.second.built && x.second.ran,
});
cases.push({
  id: "f5-builds-without-com",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    const first = f5run(r, "the first run");
    keys(r.m, "\x11", "the prompt", () => prompt(r));
    keys(r.m, "era hello.com\r", "the erase", () => /A(?::[^>\r\n]*)?>$/.test(r.m.screen().filter((l) => l.trim()).at(-1) ?? ""));
    r.at();
    keys(r.m, "ted\r", "a bare TED", () => /TED +HELLO\.BAS/.test(r.status()));
    return { first, second: f5run(r, "the run without HELLO.COM") };
  },
  expect: (x) => x.first.built && x.second.built && x.second.ran,
});
cases.push({
  id: "f7-builds-when-current",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    const first = f5run(r, "the first run");
    r.at();
    burst(r.m, "\x1b[18~", "the build's return", () => back(r));
    return { first, built: /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()) };
  },
  expect: (x) => x.first.built && x.built,
});
// 3e. The same keys pressed as Fn+7 and Fn+5 on the TEC-1G's matrix
// keyboard, which TEC-OS sends as ESC [ 18 ~ and ESC [ 15 ~.
function fnDigit(r, d, what, done) {
  const m = r.m, key = 0x13 + d, kblast = m.sym("KBLAST");
  m.tec1g.applyMatrixKey(0, 2, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, LIMIT, `Fn+${d}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  m.tec1g.applyMatrixKey(0, 2, false);
  m.runUntil(() => m.waitingForInput() && done(), LIMIT, what);
}
cases.push({
  id: "matrix-fn7-build",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    fnDigit(r, 7, "the build's return", () => back(r) && /TED\.PRJ: HELLO\.BAS/.test(r.status()));
    return { line: /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()), names: names(r.image) };
  },
  expect: (x) => x.line && x.names.includes("HELLO.COM"),
});
cases.push({
  id: "matrix-fn5-run",
  run(ted) {
    const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD });
    r.at();
    fnDigit(r, 5, "the program and the wait", () => /Press a key/.test(r.since()));
    return { ran: /A(?::[^>\r\n]*)?>HELLO\r\nHI FROM BAS\r\n/.test(r.since()) };
  },
  expect: (x) => x.ran,
});
cases.push({
  id: "f9-not-build",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    const namesBefore = names(r.image);
    r.at();
    burst(r.m, "\x1b[20~", "the ring");
    return { bell: r.since().includes("\x07"), chained: /A(?::[^>\r\n]*)?>/.test(r.since()), namesBefore, names: names(r.image) };
  },
  expect: (x) => x.bell && !x.chained && JSON.stringify(x.names) === JSON.stringify(x.namesBefore),
});
cases.push({
  id: "other-fkey",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    const before = r.status().trim(), namesBefore = names(r.image), cursor = word(r.m, CURSOR);
    r.at();
    burst(r.m, "\x1b[3~", "the ring");
    keys(r.m, "x", "a typed x", () => /L1 C2/.test(r.status()));
    return { before, bell: r.since().includes("\x07"), chained: /A(?::[^>\r\n]*)?>/.test(r.since()), namesBefore, names: names(r.image), cursor, after: word(r.m, CURSOR) };
  },
  expect: (x) => x.bell && !x.chained && JSON.stringify(x.names) === JSON.stringify(x.namesBefore) && x.after === x.cursor + 1,
});

// 4. ^T D is gone: on an .ASM or a .BAS it rings as any unsupported
// ^T key does, chains nothing and writes no file.
for (const [name, body] of [["HELLO.ASM", BAD], ["HELLO.BAS", GOOD]]) cases.push({
  id: `no-debug-key-${name.slice(-3).toLowerCase()}`,
  run(ted) {
    const r = start(ted, name, { [name]: body });
    const before = r.status().trim(), namesBefore = names(r.image);
    r.at();
    keys(r.m, "\x14d", "the ring");
    return { before, status: r.status().trim(), bell: r.since().includes("\x07"), chained: /A(?::[^>\r\n]*)?>/.test(r.since()) || /TDB|TBG/.test(r.since()), prompt: prompt(r), namesBefore, names: names(r.image) };
  },
  expect: (x) => x.bell && x.status === x.before && !x.chained && !x.prompt && JSON.stringify(x.names) === JSON.stringify(x.namesBefore),
});

// 5. A TED.PRJ whose MAIN is a .BAS: ^T B from a text file builds it
// with BAZA. The bare TED after the build opens MAIN, as for an .ASM
// MAIN.
cases.push({
  id: "bas-main",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES, "HELLO.BAS": GOOD, "TED.PRJ": "MAIN   HELLO.BAS\n" });
    r.at();
    keys(r.m, "\x14b", "the build's return", () => back(r));
    return { line: /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()), status: r.status().trim(), names: names(r.image) };
  },
  expect: (x) => x.line && / HELLO\.BAS /.test(x.status) && x.names.includes("HELLO.COM"),
});

// 6. The .ASM round of TEC-OS's test/ted.test.mjs, less its retired
// ^T D step: ^T B at the error, the fix, ^T B, ^T R.
cases.push({
  id: "asm-round",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": BAD });
    const x = {};
    r.at();
    keys(r.m, "\x14b", "the failed build's return", () => back(r) && /operands are not valid/.test(r.status()));
    x.tasLine = /A(?::[^>\r\n]*)?>A:TAS HELLO\.ASM\r\n/.test(r.since());
    x.errCursor = word(r.m, CURSOR);
    keys(r.m, ";", "the fix", () => /L2 C3/.test(r.status()));
    r.at();
    keys(r.m, "\x14b", "the good build's return", () => back(r) && /TED\.PRJ: HELLO\.ASM/.test(r.status()));
    x.written = /HELLO\.COM written/.test(r.since());
    x.goodCursor = word(r.m, CURSOR);
    r.at();
    keys(r.m, "\x14r", "the program and the wait", () => /Press a key/.test(r.since()));
    x.ran = /A(?::[^>\r\n]*)?>HELLO\r\nHI\r\n/.test(r.since());
    keys(r.m, " ", "TED again", () => /L2 C3/.test(r.status()));
    x.backCursor = word(r.m, CURSOR);
    x.prj = text(r.image, "TED.PRJ");
    x.violations = r.m.violations;
    return x;
  },
  expect: (x) => x.tasLine && x.errCursor === 12 && x.written && x.goodCursor === 13 && x.ran && x.backCursor === 13
    && /MAIN +HELLO\.ASM ; learned from TAS\r?\n/.test(x.prj) && !x.violations.length,
});

// 7. A plain .TXT has nothing to build or run: each key stays on
// No source and chains nothing.
cases.push({
  id: "txt-none",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES });
    const x = { statuses: [] };
    r.at();
    for (const k of "br") {
      keys(r.m, `\x14${k}`, `^T ${k}`, () => /No source/.test(r.status()));
      x.statuses.push(r.status().trim());
    }
    x.chained = /A(?::[^>\r\n]*)?>/.test(r.since());
    x.names = names(r.image);
    return x;
  },
  expect: (x) => x.statuses.length === 2 && !x.chained && !x.names.includes("TED.ERR") && !x.names.includes("TED.PRJ"),
});

// 7b. A MAIN of a type outside the table, GAME.Z80, is no source: each
// key stays on No source and chains nothing, where TED 75fd6c64 chained
// TAS for any MAIN.
cases.push({
  id: "main-other",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES, "GAME.Z80": BAD, "TED.PRJ": "MAIN   GAME.Z80\n" });
    const x = { statuses: [] };
    r.at();
    for (const k of "br") {
      keys(r.m, `\x14${k}`, `^T ${k}`, () => /No source/.test(r.status()));
      x.statuses.push(r.status().trim());
    }
    x.chained = /A(?::[^>\r\n]*)?>/.test(r.since());
    x.names = names(r.image);
    return x;
  },
  expect: (x) => x.statuses.length === 2 && !x.chained && !x.names.includes("TED.ERR") && !x.names.includes("GAME.COM"),
});

// 7c. A text buffer whose MAIN is an .ASM: ^T D no longer chains a
// debugger for MAIN; it rings and stays.
cases.push({
  id: "asm-main-no-debug",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES, "HELLO.ASM": BAD, "TED.PRJ": "MAIN   HELLO.ASM\n" });
    const before = r.status().trim();
    r.at();
    keys(r.m, "\x14d", "the ring");
    return { before, status: r.status().trim(), bell: r.since().includes("\x07"), chained: /A(?::[^>\r\n]*)?>/.test(r.since()) };
  },
  expect: (x) => x.bell && x.status === x.before && !x.chained,
});

// 7d. ^T R with an ARGS holding a blank and an &: TED cuts ARGS there, as
// TEC-OS's shell would split the line, so the program gets the tail
// before it, with no blank at its end, and runs once. Uncut, the shell
// would run the rest, here the program again with Z.
cases.push({
  id: "args-amp",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": ECHO, "TED.PRJ": "MAIN   HELLO.ASM\nARGS   X &HELLO Z\n" });
    r.at();
    keys(r.m, "\x14r", "the program and the wait", () => /Press a key/.test(r.since()));
    const out = r.since();
    keys(r.m, " ", "TED again", () => /TED +HELLO\.ASM/.test(r.status()));
    return { ran: /A(?::[^>\r\n]*)?>HELLO X\r\n\[ X\]\r\n/.test(out), runs: out.match(/A(?::[^>\r\n]*)?>HELLO/g)?.length ?? 0, z: /Z/.test(out) };
  },
  expect: (x) => x.ran && x.runs === 1 && !x.z,
});

// 7e. An & inside a word is text, after a letter or a colon: ARGS goes on
// the line whole.
cases.push({
  id: "args-amp-word",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": ECHO, "TED.PRJ": "MAIN   HELLO.ASM\nARGS   /M:&HE000 Q&R\n" });
    r.at();
    keys(r.m, "\x14r", "the program and the wait", () => /Press a key/.test(r.since()));
    const out = r.since();
    keys(r.m, " ", "TED again", () => /TED +HELLO\.ASM/.test(r.status()));
    return { ran: /A(?::[^>\r\n]*)?>HELLO \/M:&HE000 Q&R\r\n\[ \/M:&HE000 Q&R\]\r\n/.test(out) };
  },
  expect: (x) => x.ran,
});

// 7e2. An & straight after the blank TED puts before ARGS: the program
// gets an empty tail, and nothing of ARGS runs.
cases.push({
  id: "args-amp-lead",
  run(ted) {
    const r = start(ted, "HELLO.ASM", { "HELLO.ASM": ECHO, "TED.PRJ": "MAIN   HELLO.ASM\nARGS   &X Y\n" });
    r.at();
    keys(r.m, "\x14r", "the program and the wait", () => /Press a key/.test(r.since()));
    const out = r.since();
    keys(r.m, " ", "TED again", () => /TED +HELLO\.ASM/.test(r.status()));
    return { ran: /A(?::[^>\r\n]*)?>HELLO\r\n\[\]\r\n/.test(out), refused: /X\?/.test(out) };
  },
  expect: (x) => x.ran && !x.refused,
});

// 7f. A MAIN whose name starts with an & would follow TAS's blank on the
// build line and split it: ^T B stays on No source and chains nothing.
cases.push({
  id: "main-amp",
  run(ted) {
    const r = start(ted, "NOTES.TXT", { "NOTES.TXT": NOTES, "&X.ASM": BAD, "TED.PRJ": "MAIN   &X.ASM\n" });
    r.at();
    keys(r.m, "\x14b", "^T B", () => /No source/.test(r.status()) || back(r));
    return { status: r.status().trim(), chained: /A(?::[^>\r\n]*)?>/.test(r.since()) };
  },
  expect: (x) => /No source/.test(x.status) && !x.chained,
});

// 8. The real BAZA's dist/ files, if BAZA names their folder: a good
// program compiles under TED's chain with no NAME.COM there. A BAZA that
// deletes TED.ERR gives a good build, and ^T R then compiles again over
// NAME.COM and runs it. BAZA 1.0.0 leaves TED's own TED.ERR, so TED
// reads the build as unfinished; the program then runs from the CCP.
if (process.env.BAZA) {
  const dist = process.env.BAZA;
  cases.push({
    id: "baza-real",
    recordOnly: true,
    run(ted) {
      const real = new Uint8Array(readFileSync(join(dist, "BAZA.COM")));
      const rtl = new Uint8Array(readFileSync(join(dist, "BAZA.RTL")));
      const r = start(ted, "HELLO.BAS", { "HELLO.BAS": GOOD }, real, { "BAZA.RTL": rtl });
      r.at();
      keys(r.m, "\x14b", "the compile's return", () => back(r));
      const x = { line: /A(?::[^>\r\n]*)?>A:BAZA HELLO\.BAS\r\n/.test(r.since()), compiled: /COM written/.test(r.since()), status: r.status().trim(), names: names(r.image) };
      x.good = /TED\.PRJ: HELLO\.BAS/.test(x.status);
      if (x.good) {
        r.at();
        keys(r.m, "\x14r", "the program and the wait", () => /Press a key/.test(r.since()));
        x.run = r.since().replace(/\x1b\[[0-9;]*[A-Za-z]/g, "").split("\r\n").filter((l) => !/^A(?::[^>\r\n]*)?>|Press a key|COM written/.test(l) && l.trim());
        keys(r.m, " ", "TED again", () => /TED +HELLO\.BAS/.test(r.status()));
        return x;
      }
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
