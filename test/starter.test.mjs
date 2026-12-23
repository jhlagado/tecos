// The starter card built by tools/media.mjs is also the Viewer's card:
// the system files on A:, booting to the shell. BASEC builds BOUNCE's game
// on BASIC, TAS builds DEMO and HELLO3 from source on ASM, and the core's
// standalone MON3.SVC installs. The web host offers a new starter card to a
// card whose files differ from it.
// Emulator evidence; external programs are pinned in test/inputs.json.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";
import { test } from "node:test";
import assert from "node:assert/strict";
import { GLCD_SVC, VDP_SVC, ROOT, boot, fnDigit, starterOn, volume } from "./lib/fixtures.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { fontBytes } from "../tools/lib/font.mjs";
import { digitsOf, find, lcdRows, line, mon3Svc, svcMutant } from "./lib/mon3.mjs";
import { assembleProgram } from "../tools/lib/assemble.mjs";
import { buildRecipe, fileFetcher } from "../tools/tecvol.mjs";
import { STOCK_TBG3 } from "../host/hello.mjs";
import { prepareCard, setDisplayLine } from "../host/card.mjs";
import { CpmVolume } from "../tools/lib/cpmfs.mjs";
import { createContainer, descriptorAt, headerChecksum, parseContainer } from "../tools/lib/container.mjs";
import { format } from "../tools/lib/format.mjs";
import { cmdrProgram } from "../tools/lib/cmdr.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";
import { startupBytes, transientShell } from "../tools/lib/starter.mjs";
import { CARD_TAS as TAS, TED } from "./lib/apps.mjs";
import { BASE, BASEC, BOUNCE, LIFE, RTL } from "./lib/basec.mjs";
import { at, cardVariant, owners, shellMachine, word } from "./lib/shell.mjs";

const PAGE_SKIP = BASEC.skip || RTL.skip || BASE.skip || BOUNCE.skip || LIFE.skip;
const sha = (b) => createHash("sha256").update(b).digest("hex");
const textAt = (path) => Buffer.from(readFileSync(resolve(ROOT, path), "utf8").replace(/\n/g, "\r\n") + "\x1a", "latin1");
const text = (name) => textAt(`programs/${name}`);
// The pinned LF Bounce source, held as CP/M text.
const bounceText = () => Buffer.from(readFileSync(BOUNCE.path, "latin1").replace(/\n/g, "\r\n") + "\x1a", "latin1");
// The pinned LF Life source, held as CP/M text.
const lifeText = () => Buffer.from(readFileSync(LIFE.path, "latin1").replace(/\n/g, "\r\n") + "\x1a", "latin1");

// The Viewer's board: the VDP at 40 columns and the matrix keyboard, no GLCD.
// The card's VDP.SVC line loads the VDP's driver, at 40 columns, and makes the
// VDP the console in place of the ROM's LCD console; GLCD.SVC's line after it
// finds no GLCD and loads nothing. With a GLCD too, VDP.SVC's line, the first,
// would still take the console, and GLCD.SVC's give way.
const VIEWER = { tms: true, matrix: true, glcd: false, width: 40 };
/** True while CRT:, the VDP, is M's console. */
const onVdp = (m) => m.read(m.sym("CONMOD")) === 1;

let built;
/** The starter card and its recipe, made once by tools/media.mjs. */
function starter() {
  if (!built) {
    execFileSync(process.execPath, ["tools/media.mjs"], { cwd: ROOT, stdio: "ignore" });
    built = {
      card: new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img"))),
      recipe: JSON.parse(readFileSync(resolve(ROOT, "dist/starter.recipe.json"), "utf8")),
      // A copy of the card with the themed volume LABEL on A:, as CD A:LABEL leaves it.
      on: (label) => starterOn(label, Uint8Array.from(built.card)),
    };
  }
  return built;
}

test("each A: volume holds the core set and its theme's files, each by its hash, the LCD's console being the ROM's, VDP.SVC the VDP's and GLCD.SVC the GLCD's", { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
  check(BASEC);
  check(RTL);
  check(BASE);
  check(BOUNCE);
  check(LIFE);
  const { card, recipe } = starter();
  const snake = await assembleProgram(resolve(ROOT, "programs/SNAKE9.ASM"), { base: 0x4000 });
  assert.equal(sha(snake.bytes), "c1fa08cc2e19f13a56b41a484a56d9c9d1876ffa2d9ec4a82cdb780b962c3c5d", "the published Snake9 binary is preserved");
  const want = {
    ...Object.fromEntries(["LIVE.SVC", "LIVEED.SVC", "LIVEOV1.SVC", "LIVEOV2.SVC", "LIVEOV3.SVC", "LIVEOV4.SVC", "LIVEDBG.SVC", "LIVEIDX.SVC", "LIVEDSK.SVC", "LIVESAV.SVC", "LIVE.HLP", "LIVEX.COM", "HELLO.COM", "HELLO.TBG"].map(name => {
      const pin = pinned(name);
      check(pin);
      return [name, sha(readFileSync(pin.path))];
    })),
    "STARTUP.CMD": sha(Buffer.from("SHELL.COM\r\nVDP.SVC\r\nGLCD.SVC\r\n\x1a", "latin1")),
    "SHELL.COM": sha(await transientShell(ROOT)),
    "VDP.SVC": sha(VDP_SVC),
    "GLCD.SVC": sha(GLCD_SVC),
    "TED.COM": sha(readFileSync(TED.path)),
    "CMDR.COM": sha((await cmdrProgram(ROOT)).bytes),
    "TAS.COM": sha(readFileSync(TAS.path)),
    "BASEC.COM": sha(readFileSync(BASEC.path)),
    "BASEC.RTL": sha(readFileSync(RTL.path)),
    "BASE.COM": sha(readFileSync(BASE.path)),
    "SAMPLE.ASM": sha(text("SAMPLE.ASM")),
    "DIGTONE.INC": sha(text("DIGTONE.INC")),
    "RTC.INC": sha(text("RTC.INC")),
    "TIMES.BAS": sha(text("TIMES.BAS")),
    "BOUNCE.BAS": sha(bounceText()),
    "LIFE.BAS": sha(lifeText()),
    "CAVERNS.BAS": sha(text("CAVERNS.BAS")),
    "CAVERNS.TXT": sha(text("CAVERNS.TXT")),
    "DEMO.ASM": sha(text("DEMO.ASM")),
    "LIFE.ASM": sha(text("LIFE.ASM")),
    "M3DEMO.ASM": sha(text("M3DEMO.ASM")),
    "MON3.SVC": sha(await mon3Service(ROOT)),
    "HELLO3.ASM": sha(text("HELLO3.ASM")),
    "SNAKE9.ASM": sha(text("SNAKE9.ASM")),
  };
  const core = ["STARTUP.CMD", "SHELL.COM", "VDP.SVC", "GLCD.SVC", "MON3.SVC", "TAS.COM", "TED.COM", "CMDR.COM", "LIVE.SVC", "LIVEED.SVC", "LIVEOV1.SVC", "LIVEOV2.SVC", "LIVEOV3.SVC", "LIVEOV4.SVC", "LIVEDBG.SVC", "LIVEIDX.SVC", "LIVEDSK.SVC", "LIVESAV.SVC", "LIVE.HLP", "LIVEX.COM"];
  const themes = {
    SYSTEM: ["SAMPLE.ASM", "DIGTONE.INC", "HELLO.COM", "HELLO.TBG"],
    ASM: ["SAMPLE.ASM", "DIGTONE.INC", "DEMO.ASM", "RTC.INC", "LIFE.ASM", "HELLO3.ASM", "M3DEMO.ASM", "SNAKE9.ASM"],
    BASIC: ["BASE.COM", "BASEC.COM", "BASEC.RTL", "TIMES.BAS", "LIFE.BAS", "BOUNCE.BAS", "CAVERNS.BAS", "CAVERNS.TXT"],
  };
  // BOUNCE.BAS as it is: the font through ROM 17, and no call
  // to the retired ROM 4 or ROM 15.
  const bounce = Buffer.from(volume(card, "BASIC").read("BOUNCE.BAS", { text: true })).toString("latin1");
  assert.match(bounce, /DEF CALL gl = ROM 17\b/, "the glyph service");
  assert.doesNotMatch(bounce, /\bROM\s*(4|15)\b/, "no call to ROM 4 or ROM 15");
  assert.equal(volume(card, "A").list().length, core.length + themes.SYSTEM.length, "SYSTEM is on A:");
  for (const label of [...Object.keys(themes), "WORK"]) {
    const shells = volume(card, label).list().filter(f => f.name.startsWith("SHELL."));
    assert.deepEqual(shells.map(f => f.name), label === "WORK" ? [] : ["SHELL.COM"], label);
  }
  const placed = [];
  for (const [label, theme] of Object.entries(themes)) {
    const v = volume(card, label);
    const names = [...core, ...theme];
    assert.deepEqual(v.list().map((f) => f.name).sort(), [...names].sort(), `${label}'s files`);
    for (const name of names) {
      const bytes = v.read(name);
      const c = recipe.components.find((x) => x.files[0].name === name && x.files[0].drive === label);
      assert.ok(c, `${name} on ${label} in the recipe`);
      assert.equal(c.id, `${label}-${name}`.toLowerCase().replace(/\W/g, "-"));
      assert.equal(sha(bytes.subarray(0, c.files[0].bytes)), want[name], `${name} on ${label}`);
      assert.equal(c.files[0].sha256, want[name], `${name} on ${label} in the recipe`);
      placed.push(c.id);
    }
  }
  assert.deepEqual(recipe.components.map((c) => c.id).sort(), placed.sort(), "the recipe places nothing else");
  assert.deepEqual(Object.keys(want).sort(), [...new Set(recipe.components.map((c) => c.name))].sort(), "every card file on some volume");
  assert.deepEqual(volume(card, "B").list(), [], "B: is empty");
  assert.equal(recipe.widths, undefined, "no drivers' widths in the recipe");
  for (const name of ["PICO.SVC", "PICO40.SVC", "PICO32.SVC"]) assert.equal(existsSync(resolve(ROOT, "dist/files", name)), false, `no ${name} in dist/files`);
});

test("the starter card boots, and CD ? lists its volumes", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const m = boot(Uint8Array.from(starter().card));
  assert.match(m.command("CD ?"), /\r\nSYSTEM +A:\r\nWORK +B:\r\nASM *\r\nBASIC *\r\nA:SYSTEM>$/);
  const top = m.read(7);
  const slot = Array.from({ length: 8 }, (_, i) => m.read(0x10 + i));
  const prompt = m.command("MON3.SVC");
  assert.match(prompt, /A:SYSTEM>$/);
  assert.doesNotMatch(prompt, /MON3>/);
  assert.ok(m.read(7) < top, "the standalone service is resident");
  assert.deepEqual(Array.from({ length: 8 }, (_, i) => m.read(0x10 + i)), slot);
  assert.deepEqual(m.violations, []);
});

test("CMDR starts from the starter card, shows LCD Help and quits to the shell", { skip: PAGE_SKIP }, () => {
  const m = boot(Uint8Array.from(starter().card), { matrix: true });
  m.typeMatrix("CMDR\r");
  m.runUntil(() => lcdRows(m).some((row) => row.includes("A:SYSTEM") && row.includes("B:WORK")),
    100_000_000, "Commander panel");
  fnDigit(m, 1);
  m.runUntil(() => lcdRows(m).some((row) => row.includes("F1 Help")), 50_000_000, "Commander Help");
  m.typeMatrix("\x1b");
  m.runUntil(() => lcdRows(m).some((row) => row.includes("A:SYSTEM") && row.includes("B:WORK")),
    100_000_000, "return to the panel");
  fnDigit(m, 0);
  m.runUntil(() => m.ready() && lcdRows(m).some((row) => row.includes("A:SYSTEM>")),
    100_000_000, "return to the shell");
  assert.deepEqual(m.violations, []);
});

const BOOTABLE = ["SYSTEM", "ASM", "BASIC"];
const twice = /\none\r[\s\S]*\ntwo\r/;
/** M once its startup has finished: the prompt, with N services resident and DISPLAY the console. */
const settled = (m, n, display = null) => m.runUntil(() => m.ready() && owners(m).length === n && (display === null || m.consoleDisplay() === display) && /GLCD\.SVC\r/.test(m.text(0)), 900_000_000, "the startup's last line");

test("each bootable volume starts the transient SHELL.COM with nothing resident, EXIT leaves it and A:SHELL.COM restores the prompt", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  for (const label of BOOTABLE) {
    const m = shellMachine(starterOn(label, Uint8Array.from(starter().card)), { noWait: true });
    settled(m, 0);
    assert.ok(m.text(0).endsWith(`A:${label}>`), `${label}: its prompt`);
    assert.doesNotMatch(m.text(0), /\?\r\n/, `${label}: no startup line refused`);
    assert.equal(word(m, 6), word(m, m.sym("STUBAD")), `${label}: the whole TPA, no shell page`);
    assert.match(at(m, "ECHO one!ECHO two"), twice, `${label}: the line chains`);
    at(m, "EXIT");
    assert.equal(m.read(m.sym("STPOS")) & 1, 0);
    assert.match(at(m, "ECHO one!ECHO two"), twice);
    at(m, "A:SHELL.COM");
    assert.match(at(m, "ECHO one!ECHO two"), twice);
    assert.deepEqual(m.violations, []);
  }
});

test("the starter's SHELL.COM leaves the whole TPA, EXIT leaves it and A:SHELL.COM starts it again", { skip: PAGE_SKIP }, () => {
  const image = Uint8Array.from(starter().card);
  const m = shellMachine(image);
  const top = word(m, 6);
  assert.equal(top - 0x100, 47158, "the starter's bare TPA"); // 47,157 before LISTEN left the BDOS
  assert.match(at(m, "SERVICES"), /\r\n/, "the transient shell's SERVICES");
  at(m, "EXIT");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
  assert.match(at(m, "ECHO one!ECHO two"), twice, "the bare CCP after EXIT");
  assert.equal(word(m, 6), top);
  at(m, "A:SHELL.COM");
  assert.match(at(m, "ECHO one!ECHO two"), twice, "A:SHELL.COM starts the transient shell again");
  assert.deepEqual(owners(m), []);
  assert.deepEqual(m.violations, []);
});

test("on each display the starter's SHELL.COM leaves only the driver resident: VDP.SVC's three pages, GLCD.SVC's four, and none on the LCD", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  for (const [opts, display, owner, top] of [
    [{ tms: true, glcd: true }, "vdp", ["VDP"], 0xb600],
    [{ tms: true }, "vdp", ["VDP"], 0xb600],
    [{ glcd: true }, "glcd", ["GLCD"], 0xb500],
    [{}, "lcd", [], null],
  ]) {
    const image = Uint8Array.from(starter().card);
    const m = shellMachine(image, { matrix: true, ...opts, noWait: true });
    settled(m, owner.length, display);
    const why = JSON.stringify(opts);
    assert.deepEqual(owners(m).map((o) => o.name), owner, why);
    assert.equal(word(m, 6), top ?? word(m, m.sym("STUBAD")), why);
    assert.doesNotMatch(m.text(0), /\.SVC\?/, `${why}: the other display's line passes quietly`);
    assert.match(at(m, "ECHO one!ECHO two"), twice, why);
    at(m, "EXIT");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
    assert.deepEqual(owners(m).map((o) => o.name), owner, `${why}: EXIT keeps the driver`);
    assert.equal(word(m, 6), top ?? word(m, m.sym("STUBAD")));
    assert.deepEqual(m.violations, []);
  }
});

/** The card as the web page makes it: from the recipe and dist/'s files. */
async function pageCard() {
  const { recipe } = starter();
  return buildRecipe(recipe, fileFetcher(resolve(ROOT, "dist")));
}

test("the web page's card is the starter card, byte for byte, its instruction naming each program and no DEMO.COM on any volume", { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
  const { card, recipe } = starter();
  assert.equal(existsSync(resolve(ROOT, "dist/page.recipe.json")), false, "no second recipe");
  assert.equal(sha(await pageCard()), sha(card), "the recipe's card is dist/starter.img");
  assert.deepEqual(readdirSync(resolve(ROOT, "dist/files")).sort(), [...new Set(recipe.components.map((c) => c.name))].sort(), "dist/files holds the recipe's files");
  assert.match(recipe.instruction, /TAS DEMO then DEMO/);
  assert.match(recipe.instruction, /BASE TIMES.*Ctrl-R.*Ctrl-B.*Ctrl-Q.*BASEC TIMES/);
  assert.match(recipe.instruction, /BASEC BOUNCE then BOUNCE a game on the VDP/);
  assert.match(recipe.instruction, /BASEC CAVERNS then CAVERNS builds and plays the adventure/);
  assert.match(recipe.instruction, /TAS HELLO3 HELLO3\.MN3 then HELLO3 shows/);
  assert.match(recipe.instruction, /tap W\/A\/S\/D or the arrow keys, Q to quit/);
  assert.doesNotMatch(recipe.instruction, /CHAIN/);
  for (const label of BOOTABLE)
    assert.ok(!volume(card, label).list().some((f) => f.name === "DEMO.COM"), `no DEMO.COM on ${label}: TAS DEMO makes it`);
});

// Port 01h's bit 7 drives the speaker (src/layout.asm). Counts the times
// a write changes it.
function speakerOf(m) {
  const write = m.cpu.hardware.ioWrite;
  const speaker = { toggles: 0, bit: null };
  m.cpu.hardware.ioWrite = (port, value) => {
    if ((port & 0xff) === 1) {
      const bit = value & 0x80;
      if (speaker.bit !== null && bit !== speaker.bit) speaker.toggles += 1;
      speaker.bit = bit;
    }
    write(port, value);
  };
  return speaker;
}

// BOUNCE.BAS as the card's BASEC compiles it.
const BOUNCE_COM = { bytes: 14080, sha256: "fb0b3d9784f28f12037e90eb72f7164a35125bdb63e43292d84499aeb4394d9e" };

// BOUNCE.BAS, BASEC's CALL demonstration, on a card as the Viewer runs it: the
// VDP at 40 columns and the matrix keyboard. What it checks follows
// BASEC's tools/qualify-call-demo.mjs.
function bounceRound(card) {
  const m = boot(card, VIEWER);
  const vdp = () => m.tec1g.state.display.tms9918.stateSnapshot();
  const run = (cycles) => {
    const end = m.cycles + cycles;
    m.runUntil(() => m.cycles >= end, cycles + 1_000_000, "BOUNCE running");
  };
  const keys = (s, what, done) => {
    m.enqueueInput(s, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), 600_000_000, what);
  };
  const text = (registers) => Array.from(registers.slice(0, 8));
  const console40 = text(vdp().registers);
  let mark = m.output.length;
  keys("basec bounce\r", "BASEC's build", () => m.ready() && /A(:\S*)?>$/.test(m.text(mark)));
  assert.match(m.text(mark), /COM written\r\n/);
  const com = Buffer.from(volume(card, "A").read("BOUNCE.COM"));
  assert.equal(com.length, BOUNCE_COM.bytes, "BOUNCE.COM's length");
  assert.equal(sha(com), BOUNCE_COM.sha256, "BOUNCE.COM as the card's BASEC compiles it");
  const speaker = speakerOf(m);
  m.enqueueInput("bounce\r", "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length), 50_000_000, "the command line");
  run(150_000_000);
  let s = vdp();
  assert.deepEqual(text(s.registers), [0, 0xc2, 6, 0x80, 0, 0x36, 7, 1], "Graphics I with 16 x 16 sprites");
  assert.deepEqual(Array.from(s.vram.slice(0x100, 0x400)), Array.from(fontBytes(ROOT)), "the ROM's font at 0100h, glyph by glyph through service 17");
  const title = " BAZ BASIC ON THE VDP ";
  assert.equal(Buffer.from(s.vram.slice(0x1802, 0x1802 + title.length)).toString("latin1"), title, "the title in the name table");
  const attrs = (v) => Array.from(v.slice(0x1b00, 0x1b18));
  const first = attrs(s.vram);
  assert.deepEqual([2, 3, 6, 7, 10, 11, 14, 15, 18, 19, 20].map((i) => first[i]), [0, 8, 0, 3, 0, 7, 0, 13, 4, 15, 208], "four balls, the ship and the table's end");
  assert.deepEqual([first[16], first[17]], [150, 120], "the ship at Y 150, X 120");
  const tap = (k) => {
    m.typeMatrix(k);
    run(20_000_000);
  };
  for (const k of "DDDD") tap(k);
  for (const k of "AA") tap(k);
  for (const k of "WWW") tap(k);
  tap("S");
  s = vdp();
  const moved = attrs(s.vram);
  assert.deepEqual([moved[16], moved[17]], [150 - 18 + 6, 120 + 24 - 12], "the ship after DDDD AA WWW S");
  assert.notDeepEqual(moved.slice(0, 16), first.slice(0, 16), "the balls move");
  // The arrow keys as the Viewer sends them from the VDP's screen: the
  // matrix's own arrow keys, which Tecos turns into ESC [ A, B, C or D.
  const ship = () => {
    const a = attrs(vdp().vram);
    return [a[16], a[17]];
  };
  for (const [key, name, dy, dx] of [["\x05", "left", 0, -6], ["\x06", "right", 0, 6], ["\x03", "up", -6, 0], ["\x04", "down", 6, 0]]) {
    const [y, x] = ship();
    tap(key);
    assert.deepEqual(ship(), [y + dy, x + dx], `the ship after the ${name} arrow`);
  }
  // A sequence that isn't an arrow's moves nothing, and the game goes on.
  const before = attrs(vdp().vram);
  m.typeMatrix("\x1b[Z");
  run(20_000_000);
  const after = attrs(vdp().vram);
  assert.deepEqual([after[16], after[17]], [before[16], before[17]], "the ship after ESC [ Z");
  assert.notDeepEqual(after.slice(0, 16), before.slice(0, 16), "the balls move after ESC [ Z");
  const [y, x] = ship();
  tap("\x05");
  assert.deepEqual(ship(), [y, x - 6], "the left arrow after ESC [ Z");
  mark = m.output.length;
  m.typeMatrix("Q");
  m.runUntilChecked(() => m.ready() && /A(:\S*)?>$/.test(m.text(mark)), 400_000_000, "the prompt after Q");
  assert.match(m.text(mark), /THANKS FOR PLAYING\. SCORE -?\d+ \r\n/);
  assert.deepEqual(text(vdp().registers), console40, "the console's VDP mode back");
  assert.ok(onVdp(m), "the VDP is the console again");
  assert.ok(m.screen().some((l) => /^THANKS FOR PLAYING\. SCORE/.test(l)), "on the console's screen");
  assert.equal(speaker.toggles, 0, "BOUNCE is silent");
  assert.deepEqual(m.violations, []);
}

test("on the card, BASEC BOUNCE compiles, BOUNCE takes Graphics I with sprites, W/A/S/D and the arrow keys move the ship, ESC [ Z moves nothing, and Q gives the display back at A>", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  check(BOUNCE);
  bounceRound(starter().on("BASIC"));
});

test("on the card, BASE returns to the faulty line and Ctrl-B builds the correction", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = starter().on("BASIC");
  const disk = volume(card, "A");
  disk.write("TRIAL.BAS", Buffer.from('10 PRINT "FIRST"\r\n20 A='), { text: true });
  const m = boot(card, VIEWER);
  function keys(input, done) {
    const mark = m.output.length;
    m.enqueueInput(input, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && done(m.text(mark))), 400_000_000, JSON.stringify(input));
  }
  const editor = () => m.screen()[0].includes("TRIAL.BAS");
  keys("base trial\r", editor);
  // BASE discards typeahead before accepting a key on its return from BASEC.
  keys("\x02", () => m.screen()[0].includes("SYNTAX ERROR IN 20") && m.waitingForInput());
  keys(" ", editor);
  // At the end of the returned row replace A=, preserving both line numbers.
  keys("\x1b[F\x08\x08PRINT 7", () => m.screen().some(line => line.includes("20 PRINT 7")));
  keys("\x02", () => m.screen()[0].includes("COM WRITTEN") && m.waitingForInput());
  keys(" ", editor);
  keys("\x11", () => m.ready());
  assert.match(Buffer.from(volume(card, "A").read("TRIAL.BAS")).toString("latin1"), /^10 PRINT "FIRST"\r\n20 PRINT 7/);
  keys("trial\r", out => m.ready() && /FIRST\s+7/.test(out));
  assert.deepEqual(m.violations, []);
});

test("on the card, BASE TIMES opens the token editor on TIMES.BAS and Ctrl-Q returns to the shell", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  const m = boot(starter().on("BASIC"), VIEWER);
  m.enqueueInput("base times\r", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.screen().some((l) => l.startsWith("10 REM TIMES.BAS"))), 100_000_000, "BASE editor with the listing");
  m.enqueueInput("\x11", "matrix"); // Ctrl-Q
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.ready()), 100_000_000, "the shell");
  assert.deepEqual(m.violations, []);
});

// BASE, the interpreter, runs the card's BOUNCE.BAS as far as its title.
test("on the card, BASE BOUNCE takes Graphics I, loads the ROM's font through service 17 and draws its title, silently", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  const m = boot(starter().on("BASIC"), VIEWER);
  const speaker = speakerOf(m);
  const vdp = () => m.tec1g.state.display.tms9918.stateSnapshot();
  const title = " BAZ BASIC ON THE VDP ";
  const drawn = (s) => Buffer.from(s.vram.slice(0x1802, 0x1802 + title.length)).toString("latin1") === title;
  m.enqueueInput("base bounce\r", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.screen()[0].includes("BOUNCE.BAS")), 100_000_000, "BASE editor");
  m.enqueueInput("\x12", "matrix"); // Ctrl-R
  m.runUntil(() => (m.pumpInput(), !m.pending?.length), 50_000_000, "the command line");
  for (let n = 0; n < 60 && !drawn(vdp()); n++) {
    const end = m.cycles + 10_000_000;
    m.runUntil(() => m.cycles >= end, 11_000_000, "interpreted BOUNCE");
  }
  const s = vdp();
  assert.ok(drawn(s), "the title in the name table");
  assert.deepEqual(Array.from(s.registers.slice(0, 8)), [0, 0xc2, 6, 0x80, 0, 0x36, 7, 1], "Graphics I with 16 x 16 sprites");
  assert.deepEqual(Array.from(s.vram.slice(0x100, 0x400)), Array.from(fontBytes(ROOT)), "the ROM's font at 0100h, glyph by glyph through service 17");
  assert.equal(speaker.toggles, 0, "silent");
  assert.deepEqual(m.violations, []);
});

// The card holds the demo as source only: TAS DEMO makes the pinned
// 1,378-byte DEMO.COM, and DEMO runs it.
test("on the card, TAS DEMO builds DEMO.COM and DEMO runs it until a key", { skip: PAGE_SKIP, timeout: 1_800_000 }, async () => {
  const card = starter().on("ASM");
  const m = boot(card, VIEWER);
  let mark = m.output.length;
  const keys = (s, what, done) => {
    m.enqueueInput(s, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), 3_000_000_000, what);
  };
  keys("tas demo\r", "TAS's build", () => m.ready() && /A(:\S*)?>$/.test(m.text(mark)));
  assert.match(m.text(mark), /DEMO\.COM written/);
  const built = Buffer.from(volume(card, "A").read("DEMO.COM"));
  assert.equal(sha(built.subarray(0, 1378)), "9d5bc0c6f402241c1618235a0a4a87b0b90f2b5920c1054550bbec264260684b", "the pinned DEMO.COM");
  assert.ok(built.subarray(1378).every((b) => b === 0 || b === 0x1a), "nothing after the program but the record's padding");
  mark = m.output.length;
  keys("demo\r", "the demo's loop", () => /Press any key to stop\./.test(m.text(mark)));
  const end = m.cycles + 100_000_000;
  m.runUntil(() => m.cycles >= end, 101_000_000, "the demo running");
  assert.deepEqual(Array.from(m.tec1g.state.display.tms9918.stateSnapshot().registers.slice(0, 8)), [0, 0xc2, 6, 0x80, 0, 0x36, 7, 1], "Graphics I on the VDP");
  assert.equal(String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(0, 20)), "Tecos hardware demo ", "the LCD's first row");
  m.enqueueInput(" ", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), m.ready() && /Demo stopped\.\r\n[^]*A(:\S*)?>$/.test(m.text(mark))), 400_000_000, "the prompt after a key");
  assert.ok(onVdp(m), "the VDP is the console again");
  assert.deepEqual(m.violations, []);
});

// The historical session's HELLO3, which uses RST 20h too.
function historicalAsm() {
  const card = starter().on("ASM");
  volume(card, "A").write("HELLO3.ASM", textAt("test/programs/hello3.asm"));
  return card;
}

const HELLO3_ROWS = ["MON-3 ON TECOS      ", "LCD BY RST 10H      ", "DIGITS BY RST 20H   ", "KEY BEEPS, AD QUITS "];

// HELLO3 with the historical service supplied by the test, as the old page ran
// it: the VDP at 40 columns and the matrix keyboard, whose Esc MON-3
// takes as AD. Esc goes in as the page sends a key, held until Tecos's
// console has read it: the service waits for it to go up, and the line
// after MON3> must not see it.
function hello3Round(card) {
  const m = boot(card, VIEWER);
  assert.match(m.command("TAS HELLO3 HELLO3.BIN", { maxCycles: 3_000_000_000 }), /HELLO3\.BIN written/);
  assert.ok(line(m, "MON3.SVC").mon3, "MON3.SVC gives MON3>");
  assert.match(line(m, "LOAD HELLO3.BIN").out, /MON3>$/);
  m.type("GO\r");
  m.runUntilChecked(() => lcdRows(m).join("") === HELLO3_ROWS.join(""), 50_000_000, "HELLO3's lines on the LCD");
  const digits = () => Array.from(m.tec1g.state.display.digits);
  const shown = digits();
  const end = m.cycles + 4_000_000;
  m.runUntil(() => m.cycles >= end, 5_000_000, "HELLO3 counting");
  assert.notDeepEqual(digits(), shown, "the count moves on the digits");
  const from = m.output.length;
  m.enqueueInput("\x1b", "matrix");
  // LINKEY+3 follows its first GETCHAR: A is the key the line reads.
  const step = m.step.bind(m), lineKey = m.sym("LINKEY") + 3;
  let heldEscapes = 0;
  m.step = () => {
    if (m.pc === lineKey && m.cpu.cpu.a === 0x1b) heldEscapes++;
    return step();
  };
  try {
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && m.text(from).includes("MON3>")), 50_000_000, "MON3> after Esc");
  } finally {
    m.step = step;
  }
  assert.equal(heldEscapes, 0, "no held Escape reaches monitor line input");
  assert.match(m.text(from), /\r\nMON3>$/, "nothing after MON3>");
  assert.deepEqual(lcdRows(m), HELLO3_ROWS, "the LCD as HELLO3 left it");
  const exit = line(m, "EXIT");
  assert.equal(exit.out, "EXIT\r\r\n\r\nA:ASM>", "EXIT, the first line typed, goes to A>, ASM on it");
  assert.ok(onVdp(m), "the VDP is the console again");
  assert.deepEqual(m.violations, []);
}

test("with the historical service, LOAD HELLO3.BIN and GO write HELLO3's four lines on the LCD, Esc returns to MON3> and EXIT to A>", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = historicalAsm();
  volume(card, "A").write("MON3.SVC", (await mon3Svc()).file);
  hello3Round(card);
});

/** The service's matrix scan without its LD (KBLAST),A: Tecos's held-key byte left as it was. */
function noRecord(b, at) {
  const i = find(b, at("MATNEXT"), [0x7b, 0x32, 0xef, 0xbf, 0xfe, 0x40], 16);
  b.fill(0, i + 1, i + 4);
}

// The matrix scan's record alone keeps a held Esc from the MON3> line, so this
// mutant drops it too, to show what the wait does. Observe delivery before
// buffered input can discard Escape without echoing it.
test("mutant: a MON3.SVC that doesn't wait for release or record keys delivers Esc to monitor line input", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const svc = await mon3Svc();
  const file = svcMutant(svc, (b, at) => {
    const i = find(b, at("KEYUP"), [0x3a, 0x03, 0x00, 0x0f, 0x30], 6);
    b[i + 4] = 0x18; // JR: no wait, whatever the keys
    noRecord(b, at);
  });
  const card = historicalAsm();
  volume(card, "A").write("MON3.SVC", file);
  assert.throws(() => hello3Round(card), /no held Escape reaches monitor line input/);
});

// The same after CON TTY, the console the page's serial terminal gives: Tecos
// reads no matrix key there, so the page never lets Esc go, and the return
// must not wait for it.
function hello3OnTty(card) {
  const m = boot(card, VIEWER);
  m.command("CON TTY");
  assert.ok(!m.videoConsole(), "the serial terminal is the console");
  assert.match(m.command("TAS HELLO3 HELLO3.BIN", { maxCycles: 3_000_000_000 }), /HELLO3\.BIN written/);
  assert.ok(line(m, "MON3.SVC").mon3, "MON3.SVC gives MON3>");
  assert.match(line(m, "LOAD HELLO3.BIN").out, /MON3>$/);
  m.type("GO\r");
  m.runUntilChecked(() => lcdRows(m).join("") === HELLO3_ROWS.join(""), 50_000_000, "HELLO3's lines on the LCD");
  const from = m.output.length;
  m.enqueueInput("\x1b", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), m.waitingForInput() && m.text(from).includes("MON3>")), 20_000_000, "MON3> after Esc on TTY");
  assert.match(m.text(from), /\r\nMON3>$/, "nothing after MON3>");
  const exit = line(m, "EXIT");
  assert.equal(exit.out, "EXIT\r\r\n\r\nA:ASM>", "EXIT, the first line typed, goes to A>, ASM on it");
  assert.deepEqual(m.violations, []);
}

test("with the historical service after CON TTY, Esc held as the page holds it returns to MON3> and EXIT to A>", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = historicalAsm();
  volume(card, "A").write("MON3.SVC", (await mon3Svc()).file);
  hello3OnTty(card);
});

// The wait's own scan records the key, so the page lets it go and the wait
// ends: this mutant drops the record too, to show what the console test does.
test("mutant: a MON3.SVC that waits for the keys whatever the console, and doesn't record them, hangs after CON TTY", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const svc = await mon3Svc();
  const file = svcMutant(svc, (b, at) => {
    const i = find(b, at("KEYUP"), [0x3a, 0x03, 0x00, 0x0f, 0x30], 6);
    b[i + 4] = 0x00; // NOP NOP: the wait on any console
    b[i + 5] = 0x00;
    noRecord(b, at);
  });
  const card = historicalAsm();
  volume(card, "A").write("MON3.SVC", file);
  assert.throws(() => hello3OnTty(card), /no MON3> after Esc on TTY/);
});

// A key, then Esc, on the card at 40 columns on CRT:, each held as the page
// holds a key, until Tecos's held-key byte shows it. While HELLO3 runs, only
// MON3.SVC's scan reads the matrix, so it must record the key there too, or
// the 1 is never let go and the Esc never comes.
function hello3KeyThenEsc(card) {
  const m = boot(card, VIEWER);
  assert.ok(onVdp(m), "CRT: is the console");
  assert.match(m.command("TAS HELLO3 HELLO3.BIN", { maxCycles: 3_000_000_000 }), /HELLO3\.BIN written/);
  assert.ok(line(m, "MON3.SVC").mon3, "MON3.SVC gives MON3>");
  assert.match(line(m, "LOAD HELLO3.BIN").out, /MON3>$/);
  m.type("GO\r");
  m.runUntilChecked(() => lcdRows(m).join("") === HELLO3_ROWS.join(""), 50_000_000, "HELLO3's lines on the LCD");
  m.enqueueInput("1", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && digitsOf(m).key === 0x01), 20_000_000, "key 1 on HELLO3's digits, and let go");
  const from = m.output.length;
  m.enqueueInput("\x1b", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && m.text(from).includes("MON3>")), 50_000_000, "MON3> after 1 and Esc");
  assert.match(m.text(from), /\r\nMON3>$/, "nothing after MON3>");
  const exit = line(m, "EXIT");
  assert.equal(exit.out, "EXIT\r\r\n\r\nA:ASM>", "EXIT, the first line typed, goes to A>, ASM on it");
  assert.deepEqual(m.violations, []);
}

test("with the historical service, a key and then Esc, held as the page holds them, reach HELLO3, which shows the key and returns to MON3>, and EXIT to A>", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = historicalAsm();
  volume(card, "A").write("MON3.SVC", (await mon3Svc()).file);
  hello3KeyThenEsc(card);
});

test("mutant: a MON3.SVC whose matrix scan doesn't record the key leaves the 1 held, and the Esc never comes", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const svc = await mon3Svc();
  const file = svcMutant(svc, noRecord);
  const card = historicalAsm();
  volume(card, "A").write("MON3.SVC", file);
  assert.throws(() => hello3KeyThenEsc(card), /no key 1 on HELLO3's digits, and let go/);
});

// The starter holds only the source; the card's assembler makes the image.
test("on the card, TAS HELLO3 HELLO3.MN3 builds the source-only example and its name runs it", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = starter().on("ASM");
  const { bytes: want } = await assembleProgram(resolve(ROOT, "programs/HELLO3.ASM"), { base: 0x4000 });
  const m = boot(card, { matrix: true });
  assert.ok(!volume(card, "A").list().some((f) => f.name === "HELLO3.MN3"), "no prebuilt image");
  assert.match(m.command("TAS HELLO3 HELLO3.MN3", { maxCycles: 3_000_000_000 }), /HELLO3\.MN3 written/);
  const built = Buffer.from(volume(card, "A").read("HELLO3.MN3"));
  assert.equal(sha(built.subarray(0, want.length)), sha(want), "the card's HELLO3.MN3");
  assert.ok(built.subarray(want.length).every((b) => b === 0 || b === 0x1a), "nothing after the program but the record's padding");
  m.command("MON3.SVC");
  m.type("HELLO3.MN3\r");
  m.runUntilChecked(() => lcdRows(m).join("") === HELLO3_ROWS.join("").replace("20H", "10H"), 50_000_000, "HELLO3's four lines on the LCD");
  m.enqueueInput("1", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && digitsOf(m).key === 1), 20_000_000, "the key on the digits");
  m.enqueueInput("\x1b", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), m.ready() && /A:ASM>$/.test(m.text(0))), 50_000_000, "Esc returns to ASM");
  assert.deepEqual(m.violations, []);
});

// At the Viewer's 40 columns, TED shows BOUNCE.BAS's lines cut at column 40
// and scrolls sideways to reach the rest. At the end of the longest line the
// view shows the 40 columns that end there, every row cut at the same place,
// and back at column 1 it starts at column 1 again. A TED that didn't scroll
// sideways would keep the first 40 columns in view and fail the check at the line's end.
test("on the card at 40 columns, TED BOUNCE.BAS scrolls sideways along its longest line and back", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  check(BOUNCE);
  const card = starter().on("BASIC");
  const m = boot(card, VIEWER);
  const keys = (s, what, done) => {
    m.enqueueInput(s, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), 3_000_000_000, what);
  };
  const source = Buffer.from(volume(card, "A").read("BOUNCE.BAS")).toString("latin1")
    .split("\x1a", 1)[0].replace(/\r\n/g, "\n").replace(/\n$/, "").split("\n");
  const n = source.reduce((best, l, i) => (l.length > source[best].length ? i : best), 0);
  const len = source[n].length;
  assert.ok(len > 40, "a line longer than the screen");
  const rows = 23;
  const view = () => m.screen().slice(0, rows).map((l) => l.trimEnd());
  const cut = (from, top) => source.slice(top, top + rows).map((l) => l.slice(from, from + 40).trimEnd());
  const status = () => m.screen()[rows];
  keys("ted bounce.bas\r", "TED", () => /L1 C1\b/.test(status() ?? ""));
  assert.equal(m.read(m.sym("VWID")), 40, "a 40-column console");
  assert.deepEqual(view(), cut(0, 0), "each line cut at column 40");
  const at = (col) => new RegExp(`L${n + 1} C${col}\\b`);
  // Going down to the line scrolls just far enough to bring it to the last row.
  const top = Math.max(0, n - (rows - 1));
  keys("\x1b[B".repeat(n), `line ${n + 1}`, () => at(1).test(status()));
  assert.deepEqual(view(), cut(0, top), `the rows from line ${top + 1}, cut at column 40`);
  keys("\x1b[C".repeat(len - 1), `column ${len}`, () => at(len).test(status()));
  assert.deepEqual(view(), cut(len - 40, top), `the view of columns ${len - 39} to ${len}`);
  assert.equal(view()[n - top], source[n].slice(len - 40), "the longest line's last 40 columns");
  keys("\x1b[D".repeat(len - 1), "column 1", () => at(1).test(status()));
  assert.deepEqual(view(), cut(0, top), "back to the view from column 1");
  keys("\x11", "the prompt", () => m.screen().some((l) => l.startsWith("A:BASIC>")));
  assert.deepEqual(m.violations, []);
});

// TED keeps the document on the card. It opens SAMPLE.ASM where it lies,
// takes a typed line at the top, saves and quits: the card's SAMPLE.ASM is
// then that line and the old file after it.
test("on SYSTEM, TED SAMPLE.ASM opens the file in place, and a line typed at the top is saved before the old text", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  const card = starter().on("SYSTEM");
  const before = Buffer.from(volume(card, "A").read("SAMPLE.ASM")).toString("latin1").split("\x1a", 1)[0];
  const m = boot(card, VIEWER);
  const keys = (s, what, done) => {
    m.enqueueInput(s, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), 3_000_000_000, what);
  };
  const status = () => m.screen()[23] ?? "";
  keys("ted sample.asm\r", "TED", () => /L1 C1\b/.test(status()));
  assert.equal(m.screen()[0].trimEnd(), before.split("\r\n")[0].slice(0, 40).trimEnd(), "the file's first line at the top");
  keys("; TED\r", "the typed line", () => /L2 C1\b/.test(status()));
  const saved = () => Buffer.from(volume(card, "A").read("SAMPLE.ASM")).toString("latin1").split("\x1a", 1)[0];
  keys("\x13", "the save", () => saved() === `; TED\r\n${before}`);
  keys("\x11", "the prompt", () => m.screen().some((l) => l.startsWith("A:SYSTEM>")));
  assert.equal(saved(), `; TED\r\n${before}`, "the typed line, then the old file");
  assert.deepEqual(m.violations, []);
});

const NOTES = Buffer.from("my own notes\r\n\x1a", "latin1");
const EDIT = Buffer.from("; the user's own edit\r\n\x1a", "latin1");
const filesOf = (card, drive) => Object.fromEntries(volume(card, drive).list().map((f) => [f.name, sha(volume(card, drive).read(f.name))]));
const startupOf = (card) => Buffer.from(volume(card, "A").read("STARTUP.CMD")).toString("latin1").split("\x1a")[0];
/** IMAGE is BEFORE byte for byte; on a difference, the first offset, never a diff of 10 MiB. */
function sameImage(image, before, what) {
  if (Buffer.compare(Buffer.from(image.buffer, image.byteOffset, image.length), Buffer.from(before.buffer, before.byteOffset, before.length)) === 0) return;
  const at = image.findIndex((b, i) => b !== before[i]);
  assert.fail(`${what}: the card differs at ${at < 0 ? `its length, ${image.length} against ${before.length}` : `${at.toString(16)}h`}`);
}
test("the web host: a current card gets its display line and nothing else", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = Uint8Array.from(starter().card);
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: true }, "the display's line");
  const ready = card.slice();
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: false }, "once is enough");
  sameImage(card, ready, "byte for byte");
  assert.equal(startupOf(card), "SHELL.COM\r\nCON VDP 40\r\n", "the display's line after the card's own SHELL.COM");
});

// A card with each kind of change the refresh meets: a changed program, a
// missing one, an edited source, LIVE's project rebuilt, the user's own files
// and a program the user marked read-only. PREPARE is prepareCard or a
// mutant's.
const OLD = Buffer.from("an earlier program\r\n");
const HELLO_EDIT = Buffer.from("LIVE's project, rebuilt\r\n");
function refreshed(prepare) {
  const card = Uint8Array.from(starter().card);
  volume(card, "ASM").write("TED.COM", OLD);
  volume(card, "BASIC").erase("BASEC.COM");
  volume(card, "BASIC").write("BAZC.COM", OLD);
  volume(card, "SYSTEM").write("SAMPLE.ASM", EDIT);
  volume(card, "SYSTEM").write("HELLO.COM", HELLO_EDIT);
  volume(card, "WORK").write("NOTES.TXT", NOTES);
  volume(card, "SYSTEM").write("NOTES.TXT", NOTES);
  volume(card, "BASIC").write("CMDR.COM", OLD, { readOnly: true });
  volume(card, "ASM").write("MRUN.COM", OLD);
  return { card, got: prepare(card, "tms", "40", starter().card) };
}
/** The file's records, or null where the volume hasn't it. */
const bytesOf = (card, label, name) => (volume(card, label).find(name) ? Buffer.from(volume(card, label).read(name)) : null);
const shipped = (label, name) => bytesOf(starter().card, label, name);
const padded = (b) => Buffer.concat([b, Buffer.alloc(-b.length & 127)]);
const REFRESH = {
  "the old BASIC compiler is retired": ({ card }) => assert.equal(bytesOf(card, "BASIC", "BAZC.COM"), null),
  "MRUN.COM is retired": ({ card }) => assert.equal(bytesOf(card, "ASM", "MRUN.COM"), null),
  "a changed TED.COM is replaced": ({ card }) => assert.ok(bytesOf(card, "ASM", "TED.COM")?.equals(shipped("ASM", "TED.COM")), "ASM's TED.COM the starter's"),
  "an edited SAMPLE.ASM is kept": ({ card }) => assert.ok(bytesOf(card, "SYSTEM", "SAMPLE.ASM")?.equals(padded(EDIT)), "SYSTEM's SAMPLE.ASM the user's"),
  "an edited HELLO.COM is kept": ({ card }) => assert.ok(bytesOf(card, "SYSTEM", "HELLO.COM")?.equals(padded(HELLO_EDIT)), "SYSTEM's HELLO.COM the user's"),
  "a user's file is kept": ({ card }) => {
    for (const label of ["WORK", "SYSTEM"]) assert.ok(bytesOf(card, label, "NOTES.TXT")?.equals(padded(NOTES)), `${label}'s NOTES.TXT`);
  },
  "a read-only program is kept": ({ card, got }) => {
    assert.ok(bytesOf(card, "BASIC", "CMDR.COM")?.equals(padded(OLD)), "BASIC's CMDR.COM the user's");
    assert.ok(volume(card, "BASIC").find("CMDR.COM").readOnly, "still read-only");
    assert.equal(got.note, null, "left alone, with no note");
  },
};

test("the web host: the starter card's programs and services are brought up to date, and sources, LIVE's project, the user's files and read-only programs are kept", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const r = refreshed(prepareCard);
  assert.deepEqual(r.got, { problem: null, note: null, changed: true });
  for (const check of Object.values(REFRESH)) check(r);
  assert.ok(bytesOf(r.card, "BASIC", "BASEC.COM")?.equals(shipped("BASIC", "BASEC.COM")), "a missing BASEC.COM put back");
  assert.equal(startupOf(r.card), "SHELL.COM\r\nCON VDP 40\r\n", "the display's line");
});

test("the web host: a program that doesn't fit is skipped and named, and the rest go on", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = Uint8Array.from(starter().card);
  const asm = volume(card, "ASM");
  asm.write("TED.COM", OLD);
  asm.write("FILL.DAT", new Uint8Array(asm.freeBytes()));
  volume(card, "BASIC").erase("BASEC.COM");
  const got = prepareCard(card, "tms", "40", starter().card);
  assert.deepEqual(got, { problem: null, note: "No room to update ASM:TED.COM.", changed: true });
  assert.ok(bytesOf(card, "ASM", "TED.COM")?.equals(padded(OLD)), "ASM's TED.COM as it was");
  assert.ok(bytesOf(card, "BASIC", "BASEC.COM")?.equals(shipped("BASIC", "BASEC.COM")), "BASIC's BASEC.COM put back");
});

test("LIVE refresh replaces only the unchanged TBG3 example and retires writable old help", { skip: PAGE_SKIP }, () => {
  assert.equal(sha(STOCK_TBG3), "bab77437f6f5dc24831fc8ff3d40a90cf9630e1696503c0a3991df7d95e20afa");
  for (const variant of ["stock", "edited COM", "edited TBG", "read-only", "blocked"]) {
    const card = starter().card.slice();
    const disk = volume(card, "SYSTEM");
    disk.write("TAS.COM", OLD);
    disk.write("LIVE.SVC", OLD);
    disk.write("LIVEDBG.HLP", OLD);
    disk.erase("LIVEOV4.SVC");
    if (variant === "blocked") disk.write("LIVEIDX.SVC", OLD, { readOnly: true });
    if (variant === "edited COM") disk.write("HELLO.COM", HELLO_EDIT);
    const project = STOCK_TBG3.slice();
    if (variant === "edited TBG") project[20] ^= 1;
    disk.write("HELLO.TBG", project, { readOnly: variant === "read-only" });
    const com = disk.read("HELLO.COM").slice();
    prepareCard(card, "lcd", 40, starter().card);
    const after = volume(card, "SYSTEM");
    assert.deepEqual(after.read("HELLO.COM"), com);
    assert.deepEqual(Buffer.from(after.read("HELLO.TBG")), variant === "stock" ? shipped("SYSTEM", "HELLO.TBG") : Buffer.from(project));
    const blocked = variant === "blocked";
    assert.equal(!!after.find("LIVEDBG.HLP"), blocked);
    assert.equal(!!after.find("LIVEOV4.SVC"), !blocked);
    for (const name of ["TAS.COM", "LIVE.SVC"]) {
      assert.deepEqual(Buffer.from(after.read(name)), blocked ? padded(OLD) : shipped("SYSTEM", name));
    }
  }
});

test("the web host: BASE replaces the trial editor and keeps saved listings", { skip: PAGE_SKIP }, () => {
  const card = Uint8Array.from(starter().card);
  const disk = volume(card, "BASIC");
  disk.write("BASE.COM", OLD);
  disk.write("BASET.COM", OLD);
  disk.write("MINE.BAS", OLD);
  prepareCard(card, "lcd", 80, starter().card);
  const after = volume(card, "BASIC");
  assert.ok(!after.find("BASET.COM"));
  assert.deepEqual(Buffer.from(after.read("BASE.COM")), shipped("BASIC", "BASE.COM"));
  assert.deepEqual(Buffer.from(after.read("MINE.BAS")), padded(OLD));
});

test("the web host: BASEC reuses the three BAZ files' space and retires only writable user-0 copies", { skip: PAGE_SKIP }, () => {
  const card = Uint8Array.from(starter().card);
  setDisplayLine(card, "lcd");
  const disk = volume(card, "BASIC");
  const tools = [["BAZ.COM", "BASE.COM"], ["BAZC.COM", "BASEC.COM"], ["BAZC.RTL", "BASEC.RTL"]];
  for (const [old, name] of tools) {
    disk.erase(name);
    disk.write(old, shipped("BASIC", name));
    disk.write(old, OLD, { user: 1 });
  }
  disk.write("FILL.DAT", new Uint8Array(disk.freeBytes()));
  const refresh = () => prepareCard(card, "lcd", 80, starter().card);
  assert.deepEqual(refresh(), { problem: null, note: null, changed: true });
  for (const [old, name] of tools) {
    assert.equal(disk.find(old), undefined);
    assert.deepEqual(Buffer.from(disk.read(old, { user: 1 })), padded(OLD));
    assert.deepEqual(bytesOf(card, "BASIC", name), shipped("BASIC", name));
  }
  disk.erase("FILL.DAT");
  disk.write("BAZ.COM", OLD, { readOnly: true });
  disk.write("BAZC.COM", OLD);
  disk.write("BAZC.RTL", OLD);
  assert.deepEqual(refresh(), { problem: null, note: null, changed: true });
  assert.deepEqual(bytesOf(card, "BASIC", "BAZ.COM"), padded(OLD));
  assert.equal(disk.find("BAZC.COM"), undefined);
  assert.equal(disk.find("BAZC.RTL"), undefined);
  disk.write("BAZC.COM", OLD, { readOnly: true });
  disk.write("BAZC.RTL", OLD, { readOnly: true });
  assert.deepEqual(refresh(), { problem: null, note: null, changed: false });
  for (const [old] of tools) {
    assert.equal(disk.find(old).readOnly, true);
    assert.deepEqual(bytesOf(card, "BASIC", old), padded(OLD));
  }
});

test("the web host: a failed BASEC update preserves the complete BASIC volume", { skip: PAGE_SKIP }, () => {
  for (const protectedRTL of [false, true]) {
    const card = Uint8Array.from(starter().card);
    setDisplayLine(card, "lcd");
    const disk = volume(card, "BASIC");
    disk.erase("BASE.COM");
    disk.erase("BASEC.COM");
    disk.erase("BASEC.RTL");
    disk.write("BAZ.COM", shipped("BASIC", "BASE.COM"));
    disk.write("BAZC.COM", shipped("BASIC", "BASEC.COM"));
    disk.write("BAZC.RTL", OLD);
    // Enough room for both COMs after retirement, but not the library.
    if (protectedRTL) disk.write("BASEC.RTL", OLD, { readOnly: true });
    else disk.write("FILL.DAT", new Uint8Array(disk.freeBytes()));
    // Commit an independent change so a partial BASIC write would be visible.
    volume(card, "ASM").erase("TED.COM");
    const before = disk.data.slice();
    const note = protectedRTL ? null : "No room to update BASIC:BASEC.";
    assert.deepEqual(prepareCard(card, "lcd", 80, starter().card), { problem: null, note, changed: true });
    assert.deepEqual(bytesOf(card, "ASM", "TED.COM"), shipped("ASM", "TED.COM"));
    sameImage(disk.data, before, "no partial install or retirement");
  }
});

test("the web host: BASEC updates roll back even with no BAZ files to retire", { skip: PAGE_SKIP }, async () => {
  function checkRollback(prepare) {
    const card = Uint8Array.from(starter().card);
    setDisplayLine(card, "lcd");
    const disk = volume(card, "BASIC");
    // A same-size editor update fits. The missing library then fails.
    const editor = disk.read("BASE.COM");
    editor[0] ^= 1;
    disk.write("BASE.COM", editor);
    disk.erase("BASEC.RTL");
    disk.write("FILL.DAT", new Uint8Array(disk.freeBytes()));
    const before = disk.data.slice();
    // Force a commit elsewhere so an unstaged editor write reaches the card.
    volume(card, "ASM").erase("TED.COM");
    assert.deepEqual(prepare(card, "lcd", 80, starter().card),
      { problem: null, note: "No room to update BASIC:BASEC.", changed: true });
    assert.deepEqual(bytesOf(card, "ASM", "TED.COM"), shipped("ASM", "TED.COM"));
    sameImage(disk.data, before, "partial BASEC update");
  }
  checkRollback(prepareCard);
  const mutant = await cardVariant([["retired.length > 0 || names.length > 1", "retired.length > 0"]]);
  assert.throws(() => checkRollback(mutant.prepareCard), /partial BASEC update/);
});

test("the web host: the Commander rename reuses the old space and keeps the old file if the replacement won't fit", { skip: PAGE_SKIP }, () => {
  const card = Uint8Array.from(starter().card);
  for (const [label, old, bytes] of [
    ["ASM", "TECO.COM", shipped("ASM", "CMDR.COM")],
    ["BASIC", "TC.COM", OLD],
  ]) {
    const v = volume(card, label);
    v.erase("CMDR.COM");
    v.write(old, bytes);
    v.write("FILL.DAT", new Uint8Array(v.freeBytes()));
  }
  const system = volume(card, "SYSTEM");
  system.write("TC.COM", OLD, { user: 1 });
  system.write("TC.COM", OLD, { readOnly: true });
  const basic = volume(card, "BASIC").data.slice();
  assert.deepEqual(prepareCard(card, "lcd", 80, starter().card), { problem: null, note: "No room to update BASIC:CMDR.COM.", changed: true });
  assert.equal(bytesOf(card, "ASM", "TECO.COM"), null);
  assert.deepEqual(bytesOf(card, "ASM", "CMDR.COM"), shipped("ASM", "CMDR.COM"));
  sameImage(volume(card, "BASIC").data, basic, "the failed replacement leaves the volume intact");
  assert.deepEqual(bytesOf(card, "SYSTEM", "TC.COM"), padded(OLD), "the protected old copy stays");
  assert.deepEqual(Buffer.from(system.read("TC.COM", { user: 1 })), padded(OLD));
});

test("the web host: a current CMDR.COM retires both older executables and saves the change", { skip: PAGE_SKIP }, () => {
  const card = Uint8Array.from(starter().card);
  setDisplayLine(card, "lcd");
  volume(card, "ASM").write("TC.COM", OLD);
  volume(card, "ASM").write("TECO.COM", OLD);
  assert.deepEqual(prepareCard(card, "lcd", 80, starter().card), { problem: null, note: null, changed: true });
  assert.equal(bytesOf(card, "ASM", "TC.COM"), null);
  assert.equal(bytesOf(card, "ASM", "TECO.COM"), null);
  assert.deepEqual(bytesOf(card, "ASM", "CMDR.COM"), shipped("ASM", "CMDR.COM"));
  assert.deepEqual(prepareCard(card, "lcd", 80, starter().card), { problem: null, note: null, changed: false });
});

test("the web host: a card with two volumes named alike but for case is left as it is, with a note", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = createContainer([{ geometry: "G2M", label: "SYSTEM", mount: "A" }, { geometry: "G2M", label: "SPARE", mount: "B" }]);
  // createContainer takes labels in capitals: B:'s is made lower case by hand.
  card.set(Buffer.from("system     ", "latin1"), descriptorAt(1) + format.descriptor.fields.label.offset);
  const sum = headerChecksum(card.subarray(0, format.blockBytes));
  card[format.header.fields.checksum.offset] = sum & 0xff;
  card[format.header.fields.checksum.offset + 1] = sum >> 8;
  assert.deepEqual(parseContainer(card).volumes.map((v) => v.label), ["SYSTEM", "system"], "the card parses");
  volume(card, "A").write("TED.COM", OLD);
  const before = Uint8Array.from(card);
  assert.deepEqual(prepareCard(card, "lcd", 80, starter().card), { problem: null, note: "This card has two volumes named SYSTEM, so its programs weren't updated.", changed: false });
  sameImage(card, before, "nothing written to either");
});

test("the web host: a card that can't take the display's line still gets its programs, and keeps the note", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  // A read-only STARTUP.CMD that needs the VDP's line: the line is refused, TED.COM brought up to date.
  let card = Uint8Array.from(starter().card);
  volume(card, "ASM").write("TED.COM", OLD);
  const system = volume(card, "SYSTEM");
  const startup = startupOf(card);
  system.write("STARTUP.CMD", system.read("STARTUP.CMD"), { readOnly: true });
  let got = prepareCard(card, "tms", "40", starter().card);
  assert.deepEqual([got.note, got.changed], [null, true]);
  assert.match(got.problem ?? "", /STARTUP\.CMD is read-only/);
  assert.ok(bytesOf(card, "ASM", "TED.COM")?.equals(shipped("ASM", "TED.COM")), "ASM's TED.COM the starter's");
  assert.equal(startupOf(card), startup, "STARTUP.CMD as it was");
  // A full SYSTEM with no VDP.SVC: the VDP is refused and VDP.SVC named, TED.COM brought up to date.
  card = Uint8Array.from(starter().card);
  volume(card, "ASM").write("TED.COM", OLD);
  const full = volume(card, "SYSTEM");
  full.erase("VDP.SVC");
  full.write("FILL.DAT", new Uint8Array(full.freeBytes()));
  got = prepareCard(card, "tms", "40", starter().card);
  assert.deepEqual(got, { problem: "This card has no VDP.SVC: it boots as its STARTUP.CMD says. A new starter card has it.", note: "No room to update SYSTEM:VDP.SVC.", changed: true });
  assert.ok(bytesOf(card, "ASM", "TED.COM")?.equals(shipped("ASM", "TED.COM")), "ASM's TED.COM the starter's");
});

test("the web host: a Node Buffer changes only when the result says so, and as a Uint8Array does", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  /** The starter card with a read-only STARTUP.CMD, which refuses the VDP's line. */
  const refusing = () => {
    const card = Uint8Array.from(starter().card);
    const system = volume(card, "SYSTEM");
    system.write("STARTUP.CMD", system.read("STARTUP.CMD"), { readOnly: true });
    return card;
  };
  const still = Buffer.from(refusing());
  const before = Buffer.from(still);
  assert.equal(prepareCard(still, "tms", "40", starter().card).changed, false);
  assert.ok(still.equals(before), "nothing to change: the Buffer as it was");
  const plain = refusing();
  volume(plain, "ASM").write("TED.COM", OLD);
  const buffer = Buffer.from(plain);
  assert.deepEqual(prepareCard(buffer, "tms", "40", starter().card), prepareCard(plain, "tms", "40", starter().card));
  assert.ok(buffer.equals(Buffer.from(plain)), "the Buffer and the Uint8Array the same card");
});

/** NAME on V made unreadable: its first block pointer past DSM. */
function damage(v, name) {
  assert.ok(v.wide, "16-bit block pointers");
  const e = v.entry(v.find(name).entries[0].index);
  const b = v.d.dsm + 1;
  [e[16], e[17]] = [b & 0xff, b >> 8];
}

test("the web host: a program the refresh can't read is skipped and named, and the rest go on", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = Uint8Array.from(starter().card);
  volume(card, "SYSTEM").write("TED.COM", OLD);
  damage(volume(card, "ASM"), "TED.COM");
  const want = Uint8Array.from(card);
  volume(want, "SYSTEM").write("TED.COM", shipped("SYSTEM", "TED.COM"));
  setDisplayLine(want, "tms", "40");
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: "Couldn't update ASM:TED.COM.", changed: true });
  sameImage(card, want, "SYSTEM's TED.COM and the display's line, and nothing else");
});

/**
 * A Node Buffer of a card whose refresh stages SYSTEM's TED.COM, then meets
 * an error it doesn't expect at ASM's, and whose read-only STARTUP.CMD then
 * refuses the VDP's line; PREPARE's result and whether the Buffer changed.
 */
function failingRefresh(prepare) {
  const card = Uint8Array.from(starter().card);
  const system = volume(card, "SYSTEM");
  system.write("TED.COM", OLD);
  system.write("STARTUP.CMD", system.read("STARTUP.CMD"), { readOnly: true });
  volume(card, "ASM").write("TED.COM", OLD);
  const buffer = Buffer.from(card);
  const before = Buffer.from(buffer);
  const write = CpmVolume.prototype.write;
  let calls = 0;
  CpmVolume.prototype.write = function (...args) {
    if (++calls === 2) throw new Error("an error the refresh doesn't expect");
    return write.apply(this, args);
  };
  try {
    return { got: prepare(buffer, "tms", "40", starter().card), touched: !buffer.equals(before) };
  } finally {
    CpmVolume.prototype.write = write;
  }
}

test("the web host: a refresh that fails part way leaves even a Node Buffer as it was", { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
  const { got, touched } = failingRefresh(prepareCard);
  assert.deepEqual([got.note, got.changed], [null, false]);
  assert.match(got.problem ?? "", /STARTUP\.CMD is read-only/);
  assert.equal(touched, false, "the SYSTEM update the refresh staged never reaches the Buffer");
  // Mutant: each step's copy a slice, which for a Buffer is a view of it.
  const views = await cardVariant([
    ["let card = Uint8Array.from(image);", "let card = image.slice();"],
    ["    const copy = Uint8Array.from(card);\n    try {", "    const copy = card.slice();\n    try {"],
    ["  const copy = Uint8Array.from(card);\n  try {\n    problem", "  const copy = card.slice();\n  try {\n    problem"],
  ]);
  const mutant = failingRefresh(views.prepareCard);
  assert.equal(mutant.got.changed, false);
  assert.equal(mutant.touched, true, "with views, the staged update reaches the Buffer though nothing changed");
});

test("the web host: a VDP.SVC the refresh puts back lets the display's line go in", { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
  const lost = () => {
    const card = Uint8Array.from(starter().card);
    volume(card, "SYSTEM").erase("VDP.SVC");
    return card;
  };
  const card = lost();
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: true });
  assert.ok(bytesOf(card, "SYSTEM", "VDP.SVC")?.equals(shipped("SYSTEM", "VDP.SVC")), "VDP.SVC the starter's");
  assert.equal(startupOf(card), "SHELL.COM\r\nCON VDP 40\r\n", "the VDP's line");
  // Mutant: the display step checks the card as it came, without the refresh.
  const stale = await cardVariant([["problem = cardProblem(copy, display);", "problem = cardProblem(image, display);"]]);
  assert.match(stale.prepareCard(lost(), "tms", "40", starter().card).problem ?? "", /no VDP\.SVC/);
});

test("the web host: the refresh leaves another user's copy and an unpaired HELLO.TBG alone", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = Uint8Array.from(starter().card);
  const asm = volume(card, "ASM");
  asm.erase("TED.COM");
  asm.write("TED.COM", OLD, { user: 1 });
  const system = volume(card, "SYSTEM");
  system.erase("HELLO.COM");
  system.write("HELLO.TBG", OLD);
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: true });
  assert.ok(bytesOf(card, "ASM", "TED.COM")?.equals(shipped("ASM", "TED.COM")), "user 0's TED.COM the starter's");
  assert.ok(Buffer.from(volume(card, "ASM").read("TED.COM", { user: 1 })).equals(padded(OLD)), "user 1's TED.COM its own");
  assert.equal(volume(card, "SYSTEM").find("HELLO.COM"), undefined, "no HELLO.COM put back");
  assert.ok(bytesOf(card, "SYSTEM", "HELLO.TBG")?.equals(padded(OLD)), "HELLO.TBG as the user left it");
});

test("the web host: a read-only MRUN.COM is kept", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = Uint8Array.from(starter().card);
  volume(card, "ASM").write("MRUN.COM", OLD, { readOnly: true });
  prepareCard(card, "tms", "40", starter().card);
  assert.ok(bytesOf(card, "ASM", "MRUN.COM")?.equals(padded(OLD)));
});

test("the web host: a program a full directory can't take is skipped and named", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = Uint8Array.from(starter().card);
  const asm = volume(card, "ASM");
  asm.erase("TED.COM");
  for (let i = 0; ; i += 1) {
    try {
      asm.write(`F${String(i).padStart(4, "0")}.DAT`, new Uint8Array(0)); // an entry and no block
    } catch (e) {
      assert.match(e.message, /directory full/);
      break;
    }
  }
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: "No room to update ASM:TED.COM.", changed: true });
  assert.equal(volume(card, "ASM").find("TED.COM"), undefined);
});

test("the web host: a power on that only brings programs up to date is a change, and the next is none", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = Uint8Array.from(starter().card);
  assert.equal(prepareCard(card, "tms", "40", starter().card).changed, true, "the display's line");
  volume(card, "ASM").write("TED.COM", OLD);
  const startup = startupOf(card);
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: true }, "TED.COM alone");
  assert.equal(startupOf(card), startup, "the line already right");
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: false }, "nothing left to do");
});

// Each mutant breaks one of the refresh's promises, and that promise's check
// catches it.
const REFRESH_MUTANTS = [
  ["the old BASIC compiler is retired", [["group ? OLD_BASIC :", "group ? [] :"]]],
  ["MRUN.COM is retired", [['["MRUN.COM"]', "[]"]]],
  ["a changed TED.COM is replaced", [["if (current) continue;", "if (had) continue;"]]],
  ["an edited SAMPLE.ASM is kept", [["const PROGRAM = /\\.(COM|SVC|HLP|RTL)$/;", "const PROGRAM = /\\.(COM|SVC|HLP|RTL|ASM)$/;"]]],
  ["an edited HELLO.COM is kept", [['const KEEP = new Set(["HELLO.COM"]);', "const KEEP = new Set();"]]],
  ["a user's file is kept", [["    for (const { name } of from.list({ user: 0 })) {", "    for (const f of to.list({ user: 0 })) if (!from.find(f.name)) to.erase(f.name);\n    for (const { name } of from.list({ user: 0 })) {"]]],
  ["a read-only program is kept", [["if (had?.readOnly) return false;", ""], ["next.write(name, bytes);", "next.write(name, bytes, { force: true });"]]],
];
for (const [what, edits] of REFRESH_MUTANTS) {
  test(`mutant: a refresh that breaks "${what}" is caught`, { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
    const mut = await cardVariant(edits);
    assert.throws(() => REFRESH[what](refreshed(mut.prepareCard)), assert.AssertionError);
  });
}

test("display changes respect bare CCP and shell aliases", { skip: PAGE_SKIP }, () => {
  const fresh = starter().card;
  for (const line of ["", "SHELL", "A:SHELL", "SHELL.", "A:SHELL.", "a:shell.com"]) {
    const image = Uint8Array.from(fresh);
    volume(image, "A").write("STARTUP.CMD", startupBytes([line, "VDP.SVC"]));
    prepareCard(image, "tms", 40);
    assert.equal(startupOf(image), (line ? line + "\r\n" : "") + "CON VDP 40\r\n");
  }
  const image = starterOn("BASIC", Uint8Array.from(fresh));
  const result = prepareCard(image, "tms", 40);
  assert.equal(result.problem, null);
  assert.equal(startupOf(image), "SHELL.COM\r\nCON VDP 40\r\n");
});

test("the web host: a new starter card keeps SHELL.COM first, with only the display's driver resident", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  const fresh = Uint8Array.from(starter().card);
  assert.deepEqual(prepareCard(fresh, "tms", "40"), { problem: null, note: null, changed: true });
  assert.equal(startupOf(fresh), "SHELL.COM\r\nCON VDP 40\r\n", "the new card's choice, the transient shell, first");
  const m = shellMachine(fresh, { tms: true, matrix: true, noWait: true });
  m.runUntil(() => m.ready() && owners(m).length === 1 && m.consoleDisplay() === "vdp", 900_000_000, "the page's prompt");
  assert.deepEqual([owners(m).map((o) => o.name), word(m, 6), m.read(m.sym("VWID"))], [["VDP"], 0xb600, 40], "only the driver resident");
  assert.match(at(m, "ECHO one!ECHO two"), twice);
  assert.deepEqual(m.violations, []);
});

test("a display change preserves conditional and commented startup lines", { skip: PAGE_SKIP }, () => {
  const card = Uint8Array.from(starter().card);
  const lines = "! &ECHO blocked\r\n&ECHO never\r\n; A note!VDP.SVC\r\nF &SHELL.COM !ECHO Done\r\n";
  volume(card, "A").write("STARTUP.CMD", Buffer.from(lines + "\x1a"));
  for (const display of ["lcd", "tms", "glcd", "lcd"]) {
    assert.equal(prepareCard(card, display, 40).problem, null);
    assert.ok(startupOf(card).endsWith(lines));
  }
});

for (const display of ["lcd", "vdp", "glcd"]) {
  for (const shell of [true, false]) {
    test(`LIVE HELLO on ${display} ${shell ? "with" : "without"} SHELL.COM`, { skip: PAGE_SKIP }, () => {
      const image = Uint8Array.from(starter().card);
      if (!shell) volume(image, "A").erase("SHELL.COM");
      const m = boot(image, { matrix: true, display, tms: display === "vdp" });
      const top = () => m.read(6) + 256 * m.read(7);
      const before = top();
      const vectors = () => Array.from({ length: 48 }, (_, i) => m.read(8 + i));
      const initial = vectors();
      assert.equal(m.consoleDisplay(), display);
      const armed = () => !!(m.read(m.sym("STPOS")) & 1);
      const wait = re => {
        m.runUntilChecked(() => re.test(m.lcdScreen().join("|")), 200e6, String(re));
        // LIVE reads the matrix directly after painting the LCD.
        const settled = m.cycles + 350000;
        m.runUntil(() => m.cycles >= settled, 400000, "LCD settled");
      };
      function key(k) {
        for (const down of [true, false]) {
          m.tec1g.applyMatrixKey(k >> 3, k & 7, down);
          const stop = m.cycles + (down ? 150000 : 800000);
          while (m.cycles < stop) assert.ok(!m.step().halted);
        }
      }
      assert.equal(armed(), shell);
      m.type("LIVE HELLO\r");
      wait(/0100>LD A,41.*DEBUG/);
      assert.ok(top() < before);
      key(40);
      wait(/0100~LD A,41.*EDIT  Esc to exit/);
      key(12);
      wait(/DEBUG/);
      key(52);
      wait(/Quit LIVE/);
      key(60);
      m.runUntil(() => m.ready(), 150e6, "prompt");
      assert.equal(top(), before);
      assert.equal(m.consoleDisplay(), display);
      assert.deepEqual(vectors(), initial);
      assert.equal(armed(), shell);
      assert.deepEqual(m.violations, []);
    });
  }
}

test("LIVE GREET creates a project, which opens again after a cold start", { skip: PAGE_SKIP }, () => {
  const image = Uint8Array.from(starter().card);
  const start = () => {
    const m = boot(image, { matrix: true, display: "lcd" });
    const wait = (re) => {
      m.runUntilChecked(() => re.test(m.lcdScreen().join("|")), 400e6, String(re));
      const settled = m.cycles + 350000;
      m.runUntil(() => m.cycles >= settled, 400000, "LCD settled");
    };
    const key = (k) => {
      for (const down of [true, false]) {
        m.tec1g.applyMatrixKey(k >> 3, k & 7, down);
        const stop = m.cycles + (down ? 150000 : 800000);
        while (m.cycles < stop) assert.ok(!m.step().halted);
      }
    };
    const quit = () => {
      key(52);
      wait(/Quit LIVE/);
      key(60);
      m.runUntil(() => m.ready(), 150e6, "prompt");
      assert.deepEqual(m.violations, []);
    };
    m.type("LIVE GREET\r");
    return { wait, key, quit };
  };
  const first = start();
  first.wait(/Create project\? Y\/N/);
  first.key(60);
  first.wait(/0100>RET.*DEBUG/);
  first.quit();
  const names = volume(image, "A").list().map((f) => f.name).filter((n) => n.startsWith("GREET")).sort();
  assert.deepEqual(names, ["GREET.COM", "GREET.TBG"]);
  assert.equal(volume(image, "A").read("GREET.COM")[0], 0xc9);
  const again = start();
  again.wait(/0100>RET.*DEBUG/);
  again.quit();
});
