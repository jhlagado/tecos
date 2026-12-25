// The shell: the retired shell services, enter-on-install and MON3.SVC,
// SHELL.COM's pieces, scripts and startup, the docs and the version fields.
// The minimal ROM CCP's own tests are in commands.test.mjs and
// startup.test.mjs; the tests moved with COPY, the history and chained lines
// are in copy.test.mjs, history.test.mjs and chain.test.mjs. Emulator
// evidence; each mutant is built and run here, one at a time.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { makeSvc } from "../tools/lib/svc.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";
import { ABI, GLCD_SVC, MARKS, PUT_COM, ROOT, VDP_SVC, marked, romFor, service, volume } from "./lib/fixtures.mjs";
import { execFile } from "./lib/mon3.mjs";
import { LINEP, at, cardVariant, chain, code, count, execSvc, find, hellos, owners, romMutant, shellCard, shellMachine, word } from "./lib/shell.mjs";
import { setDisplayLine } from "../host/card.mjs";
import { toLatin1 } from "../tools/lib/bytes.mjs";

import { lineMax } from "./lib/line.mjs";
import { SHELL_COM, transient } from "./lib/transient.mjs";

const EXEC = await execSvc();
const MON3 = await mon3Service(ROOT);
const P = /\r\n\d*[A-P](:\S*)?>$/; // the CCP's or SHELL.COM's
const lowest = (m) => m.read(m.sym("SVCHEAD")) << 8;

/** A bare card: no STARTUP.CMD, FILES on A:. */
const bare = (files = {}, opts = {}) => shellMachine(shellCard(files, { startup: [] }), opts);
/** A machine whose STARTUP.CMD is SHELL.COM, then LINES. */
const shelled = (files = {}, lines = [], opts = {}) => shellMachine(shellCard(files, { startup: ["SHELL.COM", ...lines] }), opts);

// --- Every landing keeps the version fields --------------------------------

test("SH16 version fields", () => {
  const inc = readFileSync(resolve(ROOT, "src/abi.inc"), "utf8");
  assert.match(inc, /^SVCFMT EQU 4$/m);
  for (const n of ["TN_UNMNT", "TN_LIST", "TN_SHELL", "TN_SCRPT"]) assert.equal(ABI[n], undefined, `${n} retired`);
  assert.equal(ABI.TN_GLYPH, 17);
  assert.equal(ABI.TN_COUNT, 32);
  const { rom } = romFor();
  assert.deepEqual([...rom.subarray(3, 8)], [0x54, 0x4e, 0x41, 6, 12], "TNA 6.12 has a RAM entry");
  for (const f of [EXEC.file]) assert.deepEqual([...f.subarray(25, 28)], [0x45, 0x58, 1], "the record's version byte stays 1");
  assert.match(readFileSync(resolve(ROOT, "tools/build.mjs"), "utf8"), /^const VERSION = \{ major: 0, minor: 1 \};$/m);
});

// --- The retired shell services -------------------------------------------

// LD HL,5678h; LD DE,9ABCh; LD B,12h; LD C,N; CALL TEC_SVC; PUSH AF; LD
// (00F2h),HL; LD (00F4h),DE; LD A,B; LD (00F6h),A; POP HL; LD (00F0h),HL;
// RET. 00F0h holds F, then A.
const svcCall = (n) => Uint8Array.from([0x21, 0x78, 0x56, 0x11, 0xbc, 0x9a, 0x06, 0x12, 0x0e, n, 0xcd, ABI.TEC_SVC & 0xff, ABI.TEC_SVC >> 8, 0xf5,
  0x22, 0xf2, 0x00, 0xed, 0x53, 0xf4, 0x00, 0x78, 0x32, 0xf6, 0x00, 0xe1, 0x22, 0xf0, 0x00, 0xc9]);

test("SH5 services 10, 14, 16 and 28 refused", () => {
  const nums = [10, 14, 16, 28];
  const m = bare(Object.fromEntries(nums.map((n) => [`T${n}.COM`, svcCall(n)])));
  for (const n of nums) {
    for (let a = 0xf0; a < 0xf8; a += 1) m.write(a, 0);
    at(m, `T${n}`);
    assert.equal(m.read(0xf1), ABI.TN_EBAD, `service ${n}: A = TN_EBAD`);
    assert.equal(m.read(0xf0) & 1, 1, `service ${n}: carry set`);
    assert.deepEqual([word(m, 0xf2), word(m, 0xf4), m.read(0xf6)], [0x5678, 0x9abc, 0x12], `service ${n}: HL, DE and B kept`);
  }
});

test("SH5 the ROM pages SHELL.COM's DIR /W", () => {
  // The ROM pages: A:SHELL.COM DIR /W of 200 names on
  // serial's 24 rows waits at [more] after 23 rows of names, the command's
  // own row and the blank row before a program scrolled away, then lists
  // the rest.
  const files = Object.fromEntries(Array.from({ length: 200 }, (_, i) => [`F${String(i).padStart(3, "0")}.DAT`, new Uint8Array(0)]));
  const m = bare({ ...files, "SHELL.COM": SHELL_COM });
  m.mark = m.output.length;
  m.type("A:SHELL.COM DIR /W\r");
  const first = m.expect(/\[more\]$/, { maxCycles: 900_000_000 });
  assert.equal(count(first, /\r\n/g), 25, "the command's line end, the blank row before a program and 23 rows, then [more]");
  assert.equal(count(first, /\.[A-Z]{3}\r\n/g), 23, "23 rows of names");
  m.type(" ");
  const rest = m.expect(/\r\n[A-P](:\S*)?>$/, { maxCycles: 900_000_000 });
  assert.equal(count(first, /F\d{3}\.DAT/g) + count(rest, /F\d{3}\.DAT/g), 200, "and the rest");
});

// --- The record's bit 1 and the name typed ---------------------------------

/** Count BDOS 15 calls on M from now. */
function opens(m) {
  let n = 0;
  const bdos = m.sym("BDOS") ?? 5;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === 5 && m.cpu.cpu.c === 15) n += 1;
    return step();
  };
  return () => n;
}

test("SH6 install and enter", async () => {
  const x = await execSvc();
  const m = shellMachine(shellCard({ "X.SVC": x.file }, { startup: ["X.SVC FROMSTART"] }));
  assert.match(m.text(0), /EXEC X/, "entered from the startup line");
  assert.equal(m.read(lowest(m) + x.symbols.ENTA), 0xff, "A = FFh at entry from the startup line");
  const m2 = shellMachine(shellCard({ "X.SVC": x.file }, { startup: [] }));
  const out = at(m2, "X.SVC TYPED");
  assert.match(out, /EXEC X/, "typed: entered");
  assert.equal(m2.read(lowest(m2) + x.symbols.ENTA), 0, "A = 0 typed");
  assert.equal(toLatin1(Uint8Array.from(Array.from({ length: m2.read(0x80) }, (_, i) => m2.read(0x81 + i)))), " TYPED", "the tail as a .COM's");
});

test("SH6 enter again, no file", async () => {
  const x = await execFile();
  const m = shellMachine(shellCard({ "X.SVC": x }, { startup: [] }));
  at(m, "X.SVC");
  const head = m.read(m.sym("SVCHEAD"));
  const n = opens(m);
  assert.match(at(m, "X.SVC"), /EXEC X/);
  assert.equal(n(), 0, "no file opened");
  assert.equal(m.read(m.sym("SVCHEAD")), head, "one copy");
});

test("SH6 bit 1 clear installs only", async () => {
  const lib = await execFile({ ENTER: 0 });
  const m = shellMachine(shellCard({ "X.SVC": lib }, { startup: [] }));
  assert.doesNotMatch(at(m, "X.SVC"), /EXEC/);
  assert.doesNotMatch(at(m, "X.SVC"), /EXEC/);
  assert.equal(owners(m).length, 2, "each typing installs another copy");
  const res = shellMachine(shellCard({ "RES.SVC": await service("res") }, { startup: [] }));
  at(res, "RES.SVC");
  at(res, "RES.SVC");
  assert.equal(owners(res).length, 2, "a service with no record installs only, each time");
});

test("SH6 never ready removed", async () => {
  const x = await execFile({ V_NRDY: 1 });
  const m = shellMachine(shellCard({ "X.SVC": x }, { startup: [] }));
  const top = word(m, 6);
  assert.match(at(m, "X.SVC"), /X\.SVC\?/);
  assert.equal(code(m), 0xff00);
  assert.deepEqual(owners(m), []);
  assert.equal(word(m, 6), top);
});

test("SH6 never ready removed, from the startup line", async () => {
  const x = await execFile({ V_NRDY: 1 });
  const top = word(shellMachine(shellCard({ "X.SVC": x }, { startup: [] })), 6);
  const m = shellMachine(shellCard({ "X.SVC": x }, { startup: ["X.SVC"] }));
  assert.match(m.text(0), /A(:\S*)?>X\.SVC\r[\s\S]*X\.SVC\?/, "the ROM's one line refused");
  assert.equal(code(m), 0xff00);
  assert.deepEqual(owners(m), []);
  assert.equal(word(m, 6), top, "(0006h) as before");
  // A later line of the file, run by the shell.
  const shelledTop = word(shellMachine(shellCard({ "X.SVC": x })), 6);
  const s = shellMachine(shellCard({ "X.SVC": x }, { startup: ["SHELL.COM", "X.SVC"] }));
  assert.match(s.text(0), /A(:\S*)?>X\.SVC\r[\s\S]*X\.SVC\?/, "the shell's later line refused");
  assert.equal(code(s), 0xff00);
  assert.deepEqual(owners(s), []);
  assert.equal(word(s, 6), shelledTop, "(0006h) as with the shell alone");
});

test("SH6 two refused", async () => {
  const x = await execFile();
  const m = shellMachine(shellCard({ "X.SVC": x }, { startup: [] }));
  at(m, "X.SVC");
  // A second ready copy, made by hand: the first's pages copied below it.
  const lib = await execFile({ ENTER: 0 });
  const m2 = shellMachine(shellCard({ "X.SVC": x, "Y.SVC": lib }, { startup: [] }));
  at(m2, "X.SVC");
  at(m2, "Y.SVC");
  const y = lowest(m2);
  // Make Y's record X's: name and state.
  const xp = owners(m2)[1].page << 8;
  for (let i = 0; i < 16; i += 1) m2.write(y + 25 + i, m2.read(xp + 25 + i));
  const out = at(m2, "X.SVC");
  assert.match(out, /X\.SVC\?/);
  assert.doesNotMatch(out, /EXEC/);
  assert.equal(code(m2), 0xff00);
});

test("SH6 old /E line", async () => {
  const x = await execFile();
  const m = shellMachine(shellCard({ "X.SVC": x }, { startup: [] }));
  assert.match(at(m, "X.SVC /E"), /EXEC X/);
  assert.equal(String.fromCharCode(m.read(0x82), m.read(0x83)), "/E", "the /E reaches the entry as its tail");
});

test("SH6 entry bound", async () => {
  const x = await execFile();
  const bad = Uint8Array.from(x);
  bad[25 + 4] = 0xff; // the entry far past the image
  bad[25 + 5] = 0x0f;
  const m = shellMachine(shellCard({ "X.SVC": bad }, { startup: [] }));
  assert.match(at(m, "X.SVC"), /X\.SVC\?/);
  assert.equal(m.read(m.sym("SVCRC")), 0, "refused by the loader");
  assert.deepEqual(owners(m), []);
});

test("SH6 mutant: EXREC testing bit 0 only enters a library with a record", async () => {
  const mut = romMutant((b, s) => {
    const i = find(b, s("EXREC"), [0x2f, 0xe6, 0x03], 12); // CPL; AND 3
    b[i + 2] = 1;
  });
  const lib = await execFile({ ENTER: 0 });
  const m = shellMachine(shellCard({ "X.SVC": lib }, { startup: [] }), mut);
  at(m, "X.SVC");
  assert.match(at(m, "X.SVC"), /EXEC X/, "the mutant enters the installed library");
});

test("SH6 mutant: without SVCRUN's first EXFIND the file is read again", async () => {
  const mut = romMutant((b, s) => {
    const i = s("SVCRUN"); // CALL EXFIND; DEC A; JR Z,SVCENT; INC A; JR NZ,SVBAD
    for (let k = 0; k < 9; k += 1) b[i + k] = 0;
  });
  const x = await execFile();
  const m = shellMachine(shellCard({ "X.SVC": x }, { startup: [] }), mut);
  at(m, "X.SVC");
  const n = opens(m);
  at(m, "X.SVC");
  assert.ok(n() > 0, "the mutant opens the file again, where one copy is in");
});

// --- Execution record, MON3.SVC and the card -------------------------------

test("SH14 exec record and MON3.SVC size", () => {
  const f = EXEC.file;
  assert.deepEqual([...f.subarray(25, 29)], [0x45, 0x58, 1, 2], "version 1, bit 1 set in the file");
  const size = (MON3[6] | (MON3[7] << 8)) + (MON3[8] | (MON3[9] << 8));
  assert.ok(Math.ceil(size / 256) <= 12, "MON3.SVC within 12 pages");
});

test("SH14 exec enter and again", () => {
  const m = shellMachine(shellCard({ "X.SVC": EXEC.file }, { startup: [] }));
  const page = () => lowest(m);
  assert.match(at(m, "X.SVC"), /EXEC X/);
  const p = page();
  assert.equal(m.read(p + 25 + 3), 3, "INIT set bit 0 alone: ready and bit 1");
  const n = opens(m);
  assert.match(at(m, "X.SVC"), /EXEC X/, "typed again: entered");
  assert.equal(n(), 0, "without a file read");
  assert.equal(owners(m).length, 1);
  at(m, "UNLOAD");
  assert.deepEqual(owners(m), []);
});

test("SH14 card startup", async () => {
  const { displayFiles, STARTUP_LINES } = await import("../tools/lib/starter.mjs");
  const files = await displayFiles(ROOT);
  assert.deepEqual(files.map((f) => f.name), ["SHELL.COM", "VDP.SVC", "GLCD.SVC", "STARTUP.CMD"], "SHELL.COM the one shell");
  assert.deepEqual([...files[0].bytes], [...SHELL_COM], "the card's SHELL.COM is the build's transient shell");
  assert.deepEqual([...files[1].bytes], [...VDP_SVC], "the card's VDP.SVC is the build's");
  assert.deepEqual([...files[2].bytes], [...GLCD_SVC], "the card's GLCD.SVC is the build's");
  assert.equal(toLatin1(files[3].bytes), "SHELL.COM\r\nVDP.SVC\r\nGLCD.SVC\r\nECHO Type HELP\r\n\x1a", "the transient shell first");
  assert.deepEqual(STARTUP_LINES, ["SHELL.COM", "VDP.SVC", "GLCD.SVC", "ECHO Type HELP"]);
  const recipe = JSON.parse(readFileSync(resolve(ROOT, "dist/starter.recipe.json"), "utf8"));
  assert.ok(recipe.components.some((c) => c.name === "SHELL.COM"), "SHELL.COM on the starter card");
});

const startupOf = (image) => toLatin1(volume(image, "A").read("STARTUP.CMD")).split("\x1a")[0];

test("SH14 display line after the shell", () => {
  // The LCD's console is the ROM's: no line for it; CON GLCD for the GLCD
  // and CON VDP for the VDP; a GLCD.SVC or a VDP.SVC line taken out.
  for (const [display, lines] of [["lcd", []], ["glcd", ["CON GLCD"]], ["tms", ["CON VDP 40"]]]) {
    for (const old of ["GLCD.SVC", "VDP.SVC"]) {
      const image = shellCard({}, { startup: ["SHELL.COM", old, "TYPE HELLO.TXT"] });
      setDisplayLine(image, display, 40);
      assert.equal(startupOf(image), ["SHELL.COM", ...lines, "TYPE HELLO.TXT"].map((l) => `${l}\r\n`).join(""), `${display}, ${old}: the shell first, the display line second`);
    }
  }
  const old = shellCard({}, { startup: ["GLCD.SVC"] });
  setDisplayLine(old, "tms", 80);
  assert.equal(startupOf(old), "CON VDP 80\r\n", "a card that names no shell: the display line first");
  // A card that names SHELL.COM keeps it first.
  for (const [startup, shell] of [[["VDP.SVC", "TYPE HELLO.TXT", "SHELL.COM"], "SHELL.COM"], [["A:SHELL.COM!GLCD.SVC"], "A:SHELL.COM"], [["!A:SHELL.COM!GLCD.SVC!"], "A:SHELL.COM"]]) {
    const image = shellCard({ "SHELL.COM": PUT_COM }, { startup });
    setDisplayLine(image, "tms", 40);
    const rest = startup.includes("TYPE HELLO.TXT") ? ["TYPE HELLO.TXT"] : [];
    assert.equal(startupOf(image), [shell, "CON VDP 40", ...rest].map((l) => `${l}\r\n`).join(""), JSON.stringify(startup));
  }
});

test("SH14 card pieces", () => {
  const cases = [
    [["GLCD.SVC &TYPE X!DIR"], "GLCD.SVC &TYPE X!DIR"],
    [["SAY!GLCD.SVC &TYPE X"], "SAY!GLCD.SVC &TYPE X"],
    [["SAY!CON VDP 40!:TYPE X"], "SAY &TYPE X"],
    [["SAY!GLCD.SVC!:TYPE X"], "SAY &TYPE X"],
    [["SAY!VDP.SVC!:TYPE X"], "SAY &TYPE X"],
    [["SAY &:TYPE X"], "SAY &TYPE X"],
    [["X /M:&HE000"], "X /M:&HE000"],
  ];
  for (const [lines, rest] of cases) {
    const image = shellCard({}, { startup: ["SHELL.COM", ...lines] });
    setDisplayLine(image, "tms", 40);
    assert.equal(startupOf(image), `SHELL.COM\r\nCON VDP 40\r\n${rest}\r\n`, JSON.stringify(lines));
    assert.doesNotMatch(startupOf(image), /(^|[!& ]):/m, "no : is written");
  }
});

test("SH14 mutant: an INIT that loses bit 1 lets a second copy install", async () => {
  const src = readFileSync(resolve(ROOT, "test/programs/svcexec.asm"), "utf8");
  const before = "        SET     0,(HL)          ; ready, bit 1 kept";
  assert.equal(src.split(before).length - 1, 1);
  const dir = resolve(ROOT, "build/svc-variants");
  mkdirSync(dir, { recursive: true });
  const path = resolve(dir, "nobit1.asm");
  writeFileSync(path, src.replace('%INCLUDE "../../src/abi.inc"', `%INCLUDE "${resolve(ROOT, "src/abi.inc")}"`).replace(before, "        LD      (HL),1          ; ready"));
  const mut = await makeSvc(path, { defs: { V_NRDY: 0, V_NODEV: 0, V_KEEP: 0, FLAGS: 1, RECVER: 1, ENTER: 1, HDRNAME: '"X       "' }, work: resolve(ROOT, "build/svc") });
  const m = shellMachine(shellCard({ "X.SVC": mut.file }, { startup: [] }));
  assert.doesNotMatch(at(m, "X.SVC"), /EXEC X/, "installed, not entered");
  at(m, "X.SVC");
  assert.equal(owners(m).length, 2);
});

test("SH14 mutant: withoutDisplay keeping its : makes a kept piece a bad name", async () => {
  const mut = await cardVariant([["const body = text.replace(/^(\\s*):/, \"$1\");", "const body = text;"]]);
  const image = shellCard({ "VDP.SVC": VDP_SVC }, { startup: ["SHELL.COM", "GLCD.SVC!:SAY &:SAY"] });
  mut.setDisplayLine(image, "glcd");
  const m = shellMachine(image, { matrix: true, glcd: true, noWait: true });
  m.runUntil(() => m.ready() && m.read(m.sym("CONMOD")) === 3, 900_000_000, "the prompt");
  assert.match(m.text(0), /:SAY\?/);
});

const LONG = Buffer.from(`${"W".repeat(100)}\r\n${Array.from({ length: 40 }, (_, i) => `line ${i}\r\n`).join("")}\x1a`, "latin1");

// --- Pieces, separators and lines ------------------------------------------

/** A machine with the shell and the code setters, at its first prompt. */
const pm = (files = {}) => shelled({ "LINE.COM": LINEP, ...MARKS, ...files });

test("SH8 bang always", () => {
  const m = pm();
  for (const f of ["F", "FE", "OK", "ONE", "FFFF"]) assert.equal(hellos(at(m, `${f}!TYPE HELLO.TXT`)), 1, `${f}!TYPE runs TYPE`);
  assert.equal(hellos(at(m, "F !TYPE HELLO.TXT")), 1);
});

test("SH8 amp on success", () => {
  const m = pm();
  const runs = (line) => hellos(at(m, line));
  assert.equal(runs("F &TYPE HELLO.TXT"), 0, "after FF00h it skips");
  assert.equal(runs("FE &TYPE HELLO.TXT"), 0, "after FFFEh it skips");
  assert.equal(runs("OK &TYPE HELLO.TXT"), 1, "after 0 it runs");
  assert.equal(runs("ONE &TYPE HELLO.TXT"), 1, "after 1 it runs");
  assert.equal(runs("FFFF &TYPE HELLO.TXT"), 1, "after FFFFh it runs");
  assert.equal(runs("F & TYPE HELLO.TXT"), 0, "& with blanks round it");
  assert.equal(runs("OK X\t&TYPE HELLO.TXT"), 1, "a tab before & is a blank");
  assert.equal(runs("F X\t&TYPE HELLO.TXT"), 0, "a tab before & is a blank, after a failure");
  assert.equal(runs("OK\t&TYPE HELLO.TXT"), 1, "the piece ends before the tab: OK runs");
  const w = at(m, "TYPE HELLO.TXT\t!SAY");
  assert.equal(hellos(w), 1, "a tab before ! leaves the tail's name whole");
  assert.doesNotMatch(w, /\?/, "nothing refused");
});

test("SH8 amp after blank only", () => {
  const m = pm({ "OK&TYPE.COM": null });
  const w = at(m, "OK&TYPE HELLO.TXT");
  assert.match(w, /OK&TYPE\?/, "an & inside a word is text: the name OK&TYPE");
  assert.equal(hellos(w), 0);
});

test("SH8 runs", () => {
  const m = pm();
  assert.equal(hellos(at(m, "F &!TYPE HELLO.TXT")), 1, "&! runs");
  assert.equal(hellos(at(m, "F !&TYPE HELLO.TXT")), 1, "!& runs");
  assert.equal(hellos(at(m, "F &&TYPE HELLO.TXT")), 0, "&& is one conditional run");
  assert.equal(hellos(at(m, "F & & TYPE HELLO.TXT")), 0);
  assert.equal(hellos(at(m, "F ! & TYPE HELLO.TXT")), 1);
});

test("SH8 skipped leaves the code", () => {
  const m = pm();
  assert.equal(hellos(at(m, "F &OK &TYPE HELLO.TXT")), 0, "both skipped");
  assert.equal(code(m), 0xff00);
  assert.equal(hellos(at(m, "F &OK !TYPE HELLO.TXT")), 1, "! after a skipped piece runs");
});

test("SH8 leading amp refused", () => {
  const m = pm();
  at(m, "OK");
  for (const line of ["&TYPE HELLO.TXT", " !&TYPE HELLO.TXT", "\t&TYPE HELLO.TXT"]) {
    const t = at(m, line);
    assert.match(t, /\r\n&TYPE\?\r\n\r\nA(:\S*)?>$/, `${JSON.stringify(line)}: refused, a blank line before the prompt`);
    assert.equal(hellos(t), 0, "nothing of it runs");
    assert.equal(code(m), 0xff00);
  }
});

test("SH8 codes", () => {
  const m = pm();
  assert.equal(hellos(at(m, "NOSUCH &TYPE HELLO.TXT")), 0, "a refused command is a failure");
  assert.equal(hellos(at(m, "TYPE NONE.TXT &TYPE HELLO.TXT")), 0, "NO FILE is a failure");
  assert.equal(hellos(at(m, "ERA NONE.TXT &TYPE HELLO.TXT")), 0);
  assert.equal(hellos(at(m, "COPY NONE.TXT X.TXT &TYPE HELLO.TXT")), 0, "the shell's own failures too");
  assert.equal(hellos(at(m, "COPY HELLO.TXT X.TXT &TYPE HELLO.TXT")), 1);
});

test("SH8 lines go on", () => {
  const m = pm();
  at(m, "F");
  assert.equal(hellos(at(m, "TYPE HELLO.TXT")), 1, "each new line runs whatever the last returned");
  const m2 = pm({ "S.CMD": Buffer.from("F\r\nTYPE HELLO.TXT\r\n\x1a", "latin1") });
  assert.equal(hellos(at(m2, "S.CMD")), 1, "a script's line after a failing line runs");
});

test("SH8 amp on script lines", () => {
  const m = pm({ "S.CMD": Buffer.from("F &TYPE HELLO.TXT\r\n&TYPE HELLO.TXT\r\nOK &TYPE HELLO.TXT\r\n\x1a", "latin1") });
  const t = at(m, "S.CMD");
  assert.equal(hellos(t), 1, "the & piece after F skipped, the one after OK run");
  assert.match(t, /&TYPE\?/, "a script line starting & refused");
  assert.match(t, /\r\nA(:\S*)?>OK\r\n\r\nA(:\S*)?>TYPE HELLO\.TXT\r\nhello/, "and the next line runs, each piece echoed");
});

test("SH8 colon refused", () => {
  const m = pm();
  const t = at(m, "OK!:TYPE HELLO.TXT");
  assert.match(t, /:TYPE\?/);
  assert.equal(code(m), 0xff00);
  assert.match(at(m, ":TYPE HELLO.TXT"), /:TYPE\?/);
});

test("SH8 echo", () => {
  const m = pm();
  const e = at(m, "OK!TYPE HELLO.TXT &TYPE C.TXT");
  assert.match(e, /\r\nA(:\S*)?>TYPE HELLO\.TXT\r\n/, "echoed after its prompt, up to the blanks before its separator");
  assert.match(e, /\r\nA(:\S*)?>TYPE C\.TXT\r\n/);
  assert.doesNotMatch(e, /A(:\S*)?>OK!/);
});

test("SH8 drops", () => {
  const m = pm({ "L.TXT": LONG });
  m.mark = m.output.length;
  m.type("LINE!TYPE HELLO.TXT\r");
  m.runUntil(() => lineMax(m) === 20 && m.waitingForInput(), 400_000_000, "LINE's input");
  m.type("\x03");
  m.runUntil(() => m.ready() && P.test(m.text(m.mark)), 400_000_000, "the prompt after ^C");
  assert.equal(hellos(m.text(m.mark)), 0, "^C at a program's line input drops the rest");
  // ^C at [more] drops the rest; Esc and Q stop only the listing.
  for (const [key, n] of [["\x03", 0], ["\x1b", 1], ["Q", 1]]) {
    m.mark = m.output.length;
    m.type("TYPE L.TXT!TYPE HELLO.TXT\r");
    m.runUntil(() => /\[more\]$/.test(m.text(m.mark)), 400_000_000, "[more]");
    m.type(key);
    m.runUntil(() => m.ready() && P.test(m.text(m.mark)), 400_000_000, "the prompt");
    assert.equal(hellos(m.text(m.mark)), n, `${JSON.stringify(key)} at [more]`);
  }
});

test("SH8 function 47 line", () => {
  const m = pm({ "CH.COM": chain("F &TYPE HELLO.TXT!TYPE HELLO.TXT"), "CH2.COM": chain("&TYPE HELLO.TXT") });
  assert.equal(hellos(at(m, "CH")), 1, "under the shell, ! and & take a function 47 line apart");
  assert.match(at(m, "CH2"), /&TYPE\?/, "and its leading & is refused");
});

test("SH8 ted build line", () => {
  // TED's A:TAS NAME!A:TED: the build fails, and TED comes back.
  const tas = Uint8Array.from([0x11, 0x00, 0xff, 0x0e, 108, 0xcd, 0x05, 0x00, 0xc9]);
  const ted = Uint8Array.from([0x1e, 0x54, 0x0e, 0x02, 0xcd, 0x05, 0x00, 0xc9]); // prints T
  const m = pm({ "TAS.COM": tas, "TED.COM": ted });
  const t = at(m, "A:TAS NAME!A:TED");
  assert.match(t, /A(:\S*)?>A:TED\r\nT/, "TED runs after a failed build");
});

// --- .CMD scripts ----------------------------------------------------------

const crlf = (...lines) => Buffer.from(lines.join("\r\n") + "\r\n\x1a", "latin1");

test("SH9 records", () => {
  const pad = Array.from({ length: 6 }, (_, i) => `; padding ${i} to pass one record`);
  const script = crlf("TYPE 1", ...pad, "TYPE 2", ...pad, ...pad, "TYPE 3");
  assert.ok(script.length > 256, "three records");
  const m = pm({ "S.CMD": script });
  at(m, "S.CMD");
  assert.equal(marked(m), 3, "every record's lines run");
  const m2 = pm({ "Z.CMD": Buffer.from("TYPE 4\r\n\x1aTYPE 5\r\n", "latin1"), "Y.CMD": Buffer.from("TYPE 6\r\n\0TYPE 7\r\n", "latin1"), "W.CMD": Buffer.from("TYPE 8", "latin1") });
  at(m2, "Z.CMD");
  assert.equal(marked(m2), 4, "1Ah ends it");
  at(m2, "TYPE 0"); // the marker back to 0
  at(m2, "Y.CMD");
  assert.equal(marked(m2), 6, "a zero ends it");
  at(m2, "TYPE 0");
  at(m2, "W.CMD");
  assert.equal(marked(m2), 8, "the last record's end ends an unended line");
});

test("SH9 127", () => {
  const long = `SAY ${"X".repeat(123)}`; // 127 characters
  const m = pm({ "S.CMD": crlf(`${long}YYYY`, "TYPE 2") });
  const t = at(m, "S.CMD");
  assert.match(t, new RegExp(`A(:\\S*)?>${long}\\r`), "the first 127 kept");
  assert.doesNotMatch(t, /XY/);
  assert.equal(marked(m), 2, "the rest of the line dropped, the next line read");
});

test("SH9 line ends", () => {
  const m = pm({ "S.CMD": Buffer.from("TYPE 1\rTYPE 2\nTYPE 3\r\nTYPE 4\n\rTYPE 5\r\n\x1a", "latin1") });
  const t = at(m, "S.CMD");
  assert.equal(count(t, /A(:\S*)?>TYPE \d\r/g), 5, "CR, LF and CR LF each end a line");
  assert.equal(marked(m), 5);
});

test("SH9 passed over", () => {
  const m = pm({ "S.CMD": crlf("; a comment", "", "   ", " ! !", "\t", "TYPE HELLO.TXT") });
  const t = at(m, "S.CMD");
  assert.doesNotMatch(t, /; a comment|A(:\S*)?> |A(:\S*)?>\t|A(:\S*)?>\r/);
  assert.equal(count(t, /\r\n\d*A(:\S*)?>/g), 2, "one prompt for the line that runs, one after");
  assert.equal(hellos(t), 1);
  const m2 = pm({ "S.CMD": crlf("  ; after blanks") });
  assert.match(at(m2, "S.CMD"), /;\?/, "a ; after blanks is not a comment: the CCP refuses it");
});

test("SH9 echo", () => {
  const m = pm({ "S.CMD": crlf("SAY!TYPE HELLO.TXT") });
  assert.match(at(m, "S.CMD"), /A(:\S*)?>SAY\r\n[\s\S]*\r\nA(:\S*)?>TYPE HELLO\.TXT\r\nhello/, "each piece echoed after its own prompt");
});

test("SH9 where", () => {
  const image = shellCard(MARKS, { startup: ["SHELL.COM"] });
  volume(image, "B").write("S.CMD", crlf("TYPE 4"));
  volume(image, "A").write("T.CMD", crlf("TYPE 5"));
  const m = shellMachine(image);
  at(m, "B:S.CMD");
  assert.equal(marked(m), 4, "the drive named");
  at(m, "TYPE 0");
  at(m, "B:");
  assert.match(at(m, "T.CMD"), /T\.CMD\?/, "the current drive, no fallback to A:");
  assert.equal(code(m), 0xff00);
  at(m, "A:");
  at(m, "T.CMD");
  assert.equal(marked(m), 5);
});

test("SH9 no nesting", () => {
  const m = pm({ "S.CMD": crlf("T.CMD", "TYPE 3"), "T.CMD": crlf("TYPE 9") });
  const t = at(m, "S.CMD");
  assert.match(t, /T\.CMD\?/, "a script piece inside a script is refused");
  assert.equal(marked(m), 3, "and the next line runs");
});

test("SH9 pieces after", () => {
  const m = pm({ "S.CMD": crlf("TYPE 9") });
  const t = at(m, "S.CMD!TYPE 2");
  assert.doesNotMatch(t, /S\.CMD\?/);
  assert.match(t, /#2\r\n[^]*#9\r\n/, "the line's other pieces first, then the script's lines");
});

test("SH9 tail", () => {
  const m = pm({ "S.CMD": crlf("TYPE 6") });
  at(m, "S.CMD ANY TEXT");
  assert.equal(marked(m), 6);
});

test("SH9 typed origin", () => {
  const m = shellMachine(shellCard({ "S.CMD": crlf("NODEV.SVC"), "NODEV.SVC": VDP_SVC }, { startup: ["SHELL.COM"] }), { glcd: false });
  assert.match(at(m, "S.CMD"), /NODEV\.SVC\?/, "no startup quiet path in a script");
});

// The scripts are the ROM's from ABI 6.7 (TN_SCRPT): their mutants are the
// ROM's. SCRLINE tests a line's first byte alone for ;, so a ; after
// blanks has no code of its own to break.

test("SH9 mutant: SCROPEN starting a record late skips the script's first record", () => {
  const mut = romMutant((b, s) => {
    // SCROPEN clears the record number with the rest of the FCB's tail. The
    // mutant counts it up once before the open, from the ROM's unused end.
    const sfcb = s("SFCB") + 0xc000;
    const i = find(b, s("SCROPEN"), [0x11, sfcb & 0xff, sfcb >> 8, 0x0e, 15], 48); // LD DE,SFCB; LD C,15
    const patch = 0x3ff0;
    assert.ok(b.subarray(patch, patch + 8).every((v) => v === 0xff), "the patch is in unused ROM");
    b.set([0x21, (sfcb + 33) & 0xff, (sfcb + 33) >> 8, 0x34, 0x11, sfcb & 0xff, sfcb >> 8, 0xc9], patch); // LD HL,SFCB+33; INC (HL); LD DE,SFCB; RET
    b.set([0xcd, patch & 0xff, 0xc0 + (patch >> 8)], i);
  });
  // The ROM alone: the mutant skips STARTUP.CMD's one record too, so no
  // shell loads; ECHO marks the lines.
  const pad = Array.from({ length: 6 }, (_, i) => `; padding ${i} to pass one record`);
  const m = shellMachine(shellCard({ "S.CMD": crlf("ECHO #1", ...pad, "ECHO #2") }, { startup: [] }), mut);
  const t = at(m, "S.CMD");
  assert.doesNotMatch(t, /^#1\r$/m, "the first record's line not run");
  assert.equal(marked(m), 2);
});

test("SH9 mutant: SCRLINE testing ; with CP ends the script at a line starting with a blank", () => {
  const mut = romMutant((b, s) => {
    const i = find(b, s("SCRDONE"), [0xee, 0x3b], 16); // XOR ';'
    b[i] = 0xfe; // CP ';': carry for any byte below it
  });
  const m = shellMachine(shellCard({ "LINE.COM": LINEP, ...MARKS, "S.CMD": crlf("   ", "TYPE 3") }, { startup: ["SHELL.COM"] }), mut);
  m.runUntil(() => m.ready(), 900_000_000, "the prompt");
  at(m, "S.CMD");
  assert.equal(marked(m), 0);
});

// --- The rest of STARTUP.CMD -----------------------------------------------

/** A machine booting STARTUP.CMD of LINES, on a card with the marker files, run until its prompt. */
function boots(lines, files = {}, opts = {}) {
  const m = shellMachine(shellCard({ ...MARKS, ...files }, { startup: lines }), { noWait: true, ...opts });
  m.runUntil(() => m.ready(), 900_000_000, "the prompt after startup");
  return m;
}

test("SH10 the rest runs", () => {
  const pad = Array.from({ length: 6 }, (_, i) => `; padding ${i} to pass one record`);
  const m = boots(["SHELL.COM", "; the rest", "TYPE HELLO.TXT", ...pad, "TYPE 2!TYPE 5"]);
  assert.equal(marked(m), 5, "every later line, from every record");
  assert.equal(hellos(m.text(0)), 1, "once");
});

test("SH10 shell again runs the rest once", () => {
  const m = boots(["SHELL.COM", "TYPE HELLO.TXT", "SHELL.COM", "TYPE 2"]);
  assert.equal(hellos(m.text(0)), 1);
  assert.equal(marked(m), 2, "the file goes on after the second SHELL.COM");
  assert.ok(transient(m), "SHELL.COM at the prompt");
});

test("SH10 quiet paths", () => {
  const m = boots(["SHELL.COM", "NODEV.SVC", "TYPE 3"], { "NODEV.SVC": VDP_SVC }, { glcd: false });
  assert.doesNotMatch(m.text(0), /NODEV\.SVC\?/, "the startup line's quiet path for an absent device");
  assert.equal(marked(m), 3);
});

test("SH10 key skips", () => {
  const m = shellMachine(shellCard(MARKS, { startup: ["SHELL.COM", "TYPE 3"] }), { noWait: true });
  m.tec1g.applyKeySilent(0x01, true); // a keypad key held through reset
  m.runUntil(() => m.ready(), 900_000_000, "the prompt");
  assert.ok(!transient(m), "the shell is not in");
  assert.equal(marked(m), 0, "nothing ran");
});

test("SH10 warm boot", () => {
  const m = boots(["SHELL.COM", "TYPE HELLO.TXT"]);
  const t = at(m, "SAY");
  assert.equal(hellos(t), 0, "a warm boot never runs the file again");
});

test("SH10 no shell every line", () => {
  // The ROM runs the whole file from ABI 6.7; TYPE is the shell's, so the
  // markers are ECHO's.
  const m = boots(["ECHO #3", "ECHO #5"], {});
  assert.equal(marked(m), 5, "without the shell every line runs");
});

// STARTUP.CMD is the ROM's script (STBOOT): these mutants are the ROM's.

test("SH10 mutant: STBOOT without its one-shot runs the file again at a warm boot", () => {
  const mut = romMutant((b, s) => {
    const i = find(b, s("STBOOT"), [0xc0], 8); // RET NZ: tried before
    b[i] = 0;
  });
  const m = boots(["ECHO #1"], {}, mut);
  assert.equal(marked(m), 1);
  const from = m.output.length;
  m.type("SAY\r");
  m.runUntil(() => marked(m, from) === 1 || (m.ready() && P.test(m.text(from))), 900_000_000, "the prompt after SAY");
  assert.equal(marked(m, from), 1, "the file again after SAY's warm boot");
});

test("SH10 mutant: STBOOT giving typed origin says NODEV.SVC?", () => {
  const mut = romMutant((b, s) => {
    const i = find(b, s("STBOOT"), [0x3e, 0xff], 24); // LD A,FFh: startup origin
    b[i + 1] = 0;
  });
  const m = boots(["SHELL.COM", "NODEV.SVC"], { "NODEV.SVC": VDP_SVC }, { glcd: false, ...mut });
  assert.match(m.text(0), /NODEV\.SVC\?/);
});

// --- Mutants of the moved commands (their tests are in their own files) ----

// --- Docs, the CP/M 3 departures and TED -----------------------------------

const doc = (n) => readFileSync(resolve(ROOT, n), "utf8");
const ROMDOCS = ["docs/services.md", "docs/mon3.md", "docs/rom-services.md", "docs/ccp-integration.md", "docs/compatibility.md", "docs/console.md", "docs/memory-map.md", "README.md"];

test("SH15 docs agree", () => {
  for (const n of ROMDOCS) {
    const t = doc(n);
    assert.doesNotMatch(t, /MON3\.SVC \/E/, `${n}: no MON3.SVC /E`);
    assert.doesNotMatch(t, /!:/, `${n}: no !: example`);
    assert.doesNotMatch(t, /one record[^.]*at most 128 bytes/i, `${n}: not one record of lines`);
  }
  const shell = doc("docs/shell.md");
  for (const s of [".CMD", "&", "!", "STARTUP.CMD"]) assert.ok(shell.includes(s), `docs/shell.md names ${s}`);
  assert.match(shell, /TED/);
  assert.match(shell, /whole/);
});

test("SH15 compatibility departures", () => {
  const t = doc("docs/compatibility.md");
  assert.match(t, /TED X\.ASM!TAS X &X/);
  assert.match(t, /BASEC BAD &TIMES/);
  assert.match(t, /`&`/);
  assert.match(t, /`:`/);
});

test("SH15 ted build returns", () => {
  const tas = Uint8Array.from([0x11, 0x00, 0xff, 0x0e, 108, 0xcd, 0x05, 0x00, 0xc9]);
  const ted = chain("A:TAS NAME!A:TED2");
  const ted2 = Uint8Array.from([0x1e, 0x54, 0x0e, 0x02, 0xcd, 0x05, 0x00, 0xc9]);
  const m = pm({ "TAS.COM": tas, "TED.COM": ted, "TED2.COM": ted2 });
  const t = at(m, "TED");
  assert.match(t, /A(:\S*)?>A:TED2\r\nT/, "TED's build line comes back to TED after a failed build");
});
