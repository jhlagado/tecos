// The shell: the retired shell services, enter-on-install and MON3.SVC,
// SHELL.COM's pieces, scripts and startup, the docs and the version fields.
// The minimal ROM CCP's own tests are in commands.test.mjs and
// startup.test.mjs; the tests moved with COPY, the history and chained lines
// are in copy.test.mjs, history.test.mjs and chain.test.mjs. Emulator
// evidence; each mutant is built and run here, one at a time.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { mon3Service } from "../tools/lib/mon3.mjs";
import { ABI, MARKS, PUT_COM, ROOT, VDP_SVC, marked, romFor, service, volume } from "./lib/fixtures.mjs";
import { execFile } from "./lib/mon3.mjs";
import { LINEP, at, code, execSvc, hellos, owners, shellCard, shellMachine } from "./lib/shell.mjs";
import { setDisplayLine } from "../host/card.mjs";
import { toLatin1 } from "../tools/lib/bytes.mjs";


const EXEC = await execSvc();
const MON3 = await mon3Service(ROOT);
 // the CCP's or SHELL.COM's
const lowest = (m) => m.read(m.sym("SVCHEAD")) << 8;

/** A bare card: no STARTUP.CMD, FILES on A:. */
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

// --- Pieces, separators and lines ------------------------------------------

/** A machine with the shell and the code setters, at its first prompt. */
const pm = (files = {}) => shelled({ "LINE.COM": LINEP, ...MARKS, ...files });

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

// --- .CMD scripts ----------------------------------------------------------

// The scripts are the ROM's from ABI 6.7 (TN_SCRPT): their mutants are the
// ROM's. SCRLINE tests a line's first byte alone for ;, so a ; after
// blanks has no code of its own to break.

// --- The rest of STARTUP.CMD -----------------------------------------------

/** A machine booting STARTUP.CMD of LINES, on a card with the marker files, run until its prompt. */
function boots(lines, files = {}, opts = {}) {
  const m = shellMachine(shellCard({ ...MARKS, ...files }, { startup: lines }), { noWait: true, ...opts });
  m.runUntil(() => m.ready(), 900_000_000, "the prompt after startup");
  return m;
}

test("SH10 quiet paths", () => {
  const m = boots(["SHELL.COM", "NODEV.SVC", "TYPE 3"], { "NODEV.SVC": VDP_SVC }, { glcd: false });
  assert.doesNotMatch(m.text(0), /NODEV\.SVC\?/, "the startup line's quiet path for an absent device");
  assert.equal(marked(m), 3);
});

// STARTUP.CMD is the ROM's script (STBOOT): these mutants are the ROM's.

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

