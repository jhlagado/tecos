// The CCP's operands: one command line for each branch of the built-ins'
// argument, parser and end checks, in order, since files persist. Console
// output and the BDOS calls of each line are held against a fixture taken
// from the prior ROM, so the fixture proves the behaviour is kept; CON UC1
// was retaken when modules left, again when GLCD.SVC took its font, six
// records longer, and again when the type in its FCBs became SVC, those two
// hashes alone. A write to C: was retaken when a read-only volume came to say
// R/O, ERA *.* when Return alone came to end its answer, and COPY's two write
// errors on B: when the destination came to be closed (KE-179). SHELLC and
// SHELLE left with the nested levels. SAVE's eleven rows left with SAVE, and
// the row that made GONE.TMP for ERA became a REN of a placeholder file. The
// calls of every row but the shell's were retaken then: SAVE's two cells left
// the workspace, so the CCP's FCBs and line buffer are three bytes higher.
// Traces from the ROM before and after paired on every row: the same output,
// operands, FCB bytes and stack peaks, and each address the same buffer.
// USER's eight rows left with USER, and every row's calls were retaken again:
// the CCP no longer asks function 32 for the area at each entry, so that call
// is gone from each line, function 25's call after it carries another stale E,
// which is no operand of it, the CCP's FCBs and line buffer are three bytes
// higher, and the seventeen-page shell's line buffer and COPY's FCB are 11
// bytes lower. Traces from main and this build paired as before, every row.
// Eleven digests pair c7943e7 with
// 1518fb7. The bare lookup adds one SVC
// open after a missing COM. Its code
// and extra page move LBUF and CFCB.
// Existing FCB bytes, output and peak
// ceilings are kept.
// Raw buffer addresses are part of each call digest, so relocation alone
// changes it. Fixture updates require paired traces with identical output,
// logical buffer identities, defined operands, FCB bytes and stack peaks.
// COPY's rows, marked shell, run with the shell holding the prompt, their output the
// ROM's COPY's and their calls the shell's; they were retaken when the
// shell's prompt came to name the drive's volume, and their digests again
// when the shell came to seventeen pages and its buffers moved: paired
// traces held the output, every call's operands and FCB bytes, each buffer
// by its name in the shell, and the stack peaks. A
// function 9 call is compared by its text, not its address, since the ROM's
// data moves when the table grows. The CCP's peak is read per command against
// that ROM's: nothing may add to it, but for the drive changes B: and A:,
// whose peak was restated to 18 when a drive change came to write the cache
// out first. At ABI 5.6 the bare prompt names the volume, A:SYSTEM>, so
// every row was retaken from traces of e1ea9cc and this build paired row by
// row: output and console characters the same but for the prompt's label;
// every other call, its FCB bytes and its text the same; each buffer one
// buffer, the CCP's 90h lower and the shell's COPY FCB 0Ah higher. Bare rows
// that end at the prompt peak at 14, not 12: RDRVLBL keeps the drive while
// it prints the letter. The shell's rows reach the CCP's stack less deeply,
// 4 bytes, not 16. At ABI 6 the shell's ten COPY rows were retaken from
// traces of 90ec6e8 and this build paired row by row: the same output,
// peaks, call count, functions, FCB bytes and texts, each buffer one byte
// higher (the line buffer at B72Fh and COPY's FCB at B70Bh), which also
// moves the stale E logged with function 33. At card 37 the shell's ten
// COPY rows were retaken again from traces of eb667f9 and this build paired
// row by row: the same output, peaks, call count, functions, FCB bytes and
// texts, the line buffer and COPY's FCB 3 bytes higher (B7FBh and B81Fh)
// behind the NO OVERLAY line's CRLF, and function 33's stale E with them.
// When the GLCD console came into the ROM and the VDP's left it for
// VDP.SVC (KD-485), CON UC1 came to load nothing: its calls were retaken
// and are now CON's own, the output and peak the same. The shell's ten
// COPY rows were retaken: the BIOS's larger state put the shell a page
// lower, and the new traces with every buffer address 100h higher hash to
// the old digests, row by row, with the same output and peaks. The VDP and
// matrix row, which was CON UC1 loading GLCD.SVC under the ROM's VDP
// console, became its mirror, CON VDP loading VDP.SVC under the ROM's GLCD
// console; its peak is the old row's 14.
// When the LCD's console came into the ROM and the GLCD's left it for
// GLCD.SVC (KD-488), every row was retaken from traces of 22aa430 and this
// build paired row by row: the same output, peaks, call count, functions,
// FCB bytes and texts, each buffer one buffer. The CCP's line buffer and
// FCBs are 8 bytes lower (BDAAh, BC41h, BC65h and BC89h), under a CCP stack
// of 56 bytes, not 48; the shell's line buffer and COPY's FCB 100h higher
// (B7FBh and B81Fh), the BIOS's console state a page smaller. The VDP and
// matrix row, CON VDP loading VDP.SVC, now runs under the ROM's LCD console,
// UC1: as before, its peak 14.
// At ABI 6.7 every row was retaken, by design: the ROM's DIR packs its names
// a space apart with no summary and says NO FILE when nothing matches; TYPE,
// ERA and REN are the shell's, so the ROM refuses each with TYPE?, ERA? or
// REN?; CON names the console in one word. Every other row's output is the
// same; the calls moved with the CCP's buffers and the shell's, now in the
// TPA, and no row's peak rose (the DIR rows' fell from 16 to 14).
// At ABI 6.8 the bare rows were retaken from traces of 83c6e46 and this build
// paired row by row. DIR is the transient shell's, so the ROM refuses its
// seven rows with DIR? as it does TYPE, ERA and REN; the shell's DIR takes
// the same operands in the test below. The 31 rows that look for a file
// (NOSUCH and the TYPE, ERA and REN refusals) have the same output, call
// count, functions, FCB bytes and texts, each buffer one buffer, and a new
// digest for the script FCB's address alone. The other eleven rows hash as
// before. Every bare row's peak is 16, not 14: the prompt is now a routine,
// mlPrompt, shared with the echo of a line's later pieces, so the drive
// label prints one return address deeper (PUTCHAR under drvVol, mlPrompt
// and mlInput). CON VDP loads VDP.SVC with the direct service loader, which
// reads each record to its final page: 33 calls where the TPA load made 35,
// the same output, and a peak of 20, not 14, the loader's own frames
// (SVCREAD under SVCIMAGE, SVCFIND, SVCFRAME, DSPLD and CONFL).
// When the shell was tightened the shell's ten COPY rows were retaken from
// traces of b004697 and this build paired row by row: the same output,
// peaks, functions, FCB bytes and texts, with two calls fewer, the 14th
// overlay record's DMA and read, since the overlay is 13 records, and the
// line buffer 8 bytes lower (B808h), the resident image 8 bytes smaller.
// SHELL.COM is a block smaller, so the free space DIR prints rose 2,048.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { createContainer } from "../tools/lib/container.mjs";
import { VDP_SVC, ROOT, boot, startupFile, volume, withShell } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";

const FIXTURE = JSON.parse(readFileSync(resolve(ROOT, "test/fixtures/ccp-operands.json"), "utf8"));
const PROFILE = "debug80";

const fill = (v, size, name) => {
  try {
    for (let i = 0; i < 4096; i += 1) v.write(name(i), new Uint8Array(size).fill(i));
  } catch {
    // Full, as intended.
  }
};

/** A card with the files the lines read, B: out of blocks and D: out of directory entries. */
async function card({ vdp = false } = {}) {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "WORK", mount: "B" },
    { geometry: "G1M", label: "ARCHIVE", mount: "C", readOnly: true },
    { geometry: "G1M", label: "NAMES", mount: "D" },
  ]);
  const a = volume(image, "A");
  a.write("HELLO.TXT", Buffer.from("hello\r\n\x1a", "latin1"));
  a.write("KEEP.TXT", Buffer.from("keep\r\n\x1a", "latin1"));
  a.write("BIG.BIN", new Uint8Array(30000).fill(0x55));
  // Two files of the sizes of programs that have gone, so that DIR's rows hold.
  a.write("SHELLC.PRL", new Uint8Array(512));
  a.write("SHELLE.PRL", new Uint8Array(512));
  // VDP.SVC for CON VDP to load, and a STARTUP.CMD of no lines so that the
  // ROM's LCD console holds the prompt until then.
  if (vdp) {
    a.write("VDP.SVC", VDP_SVC);
    a.write("STARTUP.CMD", startupFile());
  }
  const b = volume(image, "B");
  fill(b, 65536, (i) => `FILL${i}.BIN`);
  fill(b, 4096, (i) => `TOP${i}.BIN`);
  fill(volume(image, "D"), 1, (i) => `N${i}.TXT`);
  return image;
}

/** Note the deepest non-LDIR write to the CCP's stack, and each BDOS call. */
function watch(m) {
  const [base, top] = [m.sym("CSTKBAS"), m.sym("CSTKTOP")];
  const seen = { low: top, calls: [] };
  const write = m.cpu.hardware.memWrite;
  m.cpu.hardware.memWrite = (addr, value) => {
    const pc = m.cpu.cpu.pc;
    const ldir = (m.read(pc) === 0xed && m.read(pc + 1) === 0xb0) || (m.read(pc - 1) === 0xed && m.read(pc) === 0xb0);
    if (!ldir && addr >= base && addr < top && addr < seen.low) seen.low = addr;
    write(addr, value);
  };
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === 5) {
      const { c, d, e } = m.cpu.cpu;
      const de = (d << 8) | e;
      // A byte argument leaves a stale D, so only an address is compared whole.
      const named = c >= 15 && c <= 23;
      const fcb = named ? [...Array(36).keys()].map((i) => m.read(de + i)) : null;
      if (c === 9) {
        let text = "";
        for (let a = de; m.read(a) !== 0x24; a += 1) text += String.fromCharCode(m.read(a));
        seen.calls.push({ c, text, fcb });
      } else seen.calls.push({ c, ...([10, 26].includes(c) || named ? { de } : { e }), fcb });
    }
    return step();
  };
  return {
    start() {
      seen.low = top;
      seen.calls = [];
    },
    peak: () => top - seen.low,
    calls: () => seen.calls,
  };
}

/** Type a line and run to the prompt, answering a [more] or an error's key. */
function run(m, line) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  const prompt = /\r\n[A-P](:\S*)?>$/;
  let seen = -1;
  for (let i = 0; i < 200; i += 1) {
    const end = m.cycles + 20_000_000;
    m.runUntil(() => m.cycles >= end || (m.waitingForInput() && prompt.test(m.text(m.mark))), 30_000_000, line);
    const t = m.text(m.mark);
    if (prompt.test(t) && m.waitingForInput()) return t;
    if (m.output.length === seen && m.waitingForInput()) m.type(/\[more\]$/.test(t) ? " " : "\r");
    seen = m.output.length;
  }
  throw new Error(`no prompt after ${JSON.stringify(line)}: ${m.text(m.mark)}`);
}

/** Run each row's line, reading what the fixture holds for it. */
function reading(m, fixture) {
  const log = watch(m);
  const rows = fixture.map(({ input }) => {
    log.start();
    const output = run(m, input);
    const calls = createHash("sha256").update(JSON.stringify(log.calls())).digest("hex");
    return { input, output, calls, peak: log.peak() };
  });
  assert.deepEqual(m.violations, []);
  const changed = rows.filter((r, i) => r.output !== fixture[i].output || r.calls !== fixture[i].calls);
  assert.deepEqual(changed.map((r) => r.input), [], JSON.stringify(changed.map(({ input, output, calls }) => ({ input, output, calls }))));
  return rows;
}

test("the built-ins' operands keep their output, BDOS calls and stack", { timeout: 300_000 }, async () => {
  assert.equal(FIXTURE.profile, PROFILE);
  assert.equal(FIXTURE.inputs.length, 59);
  const bare = FIXTURE.inputs.filter((r) => !r.shell);
  const m = boot(await card());
  const rows = reading(m, bare);
  const deep = rows.filter((r, i) => r.peak > bare[i].peak);
  assert.deepEqual(deep.map((r) => `${r.input}: ${r.peak}`), []);
});

test("SH11 COPY's operands keep their output and stack under the shell", { timeout: 300_000 }, async () => {
  const shelled = FIXTURE.inputs.filter((r) => r.shell);
  assert.equal(shelled.length, 10);
  const m = boot(withShell(await card()));
  const rows = reading(m, shelled);
  const deep = rows.filter((r, i) => r.peak > shelled[i].peak);
  assert.deepEqual(deep.map((r) => `${r.input}: ${r.peak}`), []);
});

test("DIR's operands under the transient shell: /W packs the names, a pattern and a drive select them, and a bad operand is refused whole", { timeout: 300_000 }, async () => {
  const image = withTransient(await card());
  const m = boot(image);
  const code = () => m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8);
  const packed = "HELLO.TXT KEEP.TXT BIG.BIN SHELLC.PRL SHELLE.PRL SHELL.COM STARTUP.CMD";
  assert.equal(run(m, "DIR /W"), `DIR /W\r\r\n${packed}\r\nA:SYSTEM>`);
  assert.equal(run(m, "DIR /W *.TXT"), "DIR /W *.TXT\r\r\nHELLO.TXT KEEP.TXT\r\nA:SYSTEM>");
  assert.equal(run(m, "DIR *.TXT"), "DIR *.TXT\r\r\n\r\nHELLO.TXT        128\r\nKEEP.TXT         128\r\n2 files, 256 bytes\r\n997376 free on A:SYSTEM\r\nA:SYSTEM>");
  const onB = run(m, "DIR /W B:").replace(/\[more\][^\r]*\r\n/g, "");
  const rows = onB.split("\r\n").slice(1, -1);
  assert.ok(rows.every((r) => r.length <= 80), "B:'s names packed within the 80 columns");
  assert.deepEqual(rows.join(" ").split(" ").sort(), volume(image, "B").list().map((f) => f.name).sort(), "DIR /W B: names every file on B:");
  assert.equal(run(m, "DIR /W NOFILE.TXT"), "DIR /W NOFILE.TXT\r\r\nNO FILE\r\n\r\nA:SYSTEM>");
  assert.equal(code(), 0xff00, "NO FILE is a failure");
  assert.match(run(m, "DIR NOFILE.TXT"), /^DIR NOFILE\.TXT\r\r\n\r\n0 files, 0 bytes\r\n/);
  for (const line of ["DIR <", "DIR A B", "DIR HELLO.TXT X", "DIR /W <", "DIR /W A B", "DIR /W HELLO.TXT X"]) {
    assert.equal(run(m, line), `${line}\r\r\nDIR?\r\n\r\nA:SYSTEM>`, line);
    assert.equal(code(), 0xff00, `${line}: a failure`);
  }
  assert.deepEqual(m.violations, []);
});

test("CON VDP from the ROM's LCD console on a VDP and matrix board keeps its stack peak", { timeout: 300_000 }, async () => {
  assert.equal(FIXTURE.vdpMatrix.length, 1);
  const m = boot(await card({ vdp: true }), { tms: true, matrix: true });
  assert.equal(m.read(3) & 3, 3, "the ROM's LCD console, UC1:, holds the prompt");
  const [row] = reading(m, FIXTURE.vdpMatrix);
  assert.equal(row.peak, FIXTURE.vdpMatrix[0].peak);
});
