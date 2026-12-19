// The starter card built by tools/media.mjs is also the Viewer's card:
// the system files on A:, booting to the shell. BAZC builds
// BOUNCE's game, TAS builds DEMO and HELLO3 from source, and installs the standalone MON3.SVC. The web host upgrades older system services.
// Emulator evidence; external programs are pinned in test/inputs.json.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";
import { test } from "node:test";
import assert from "node:assert/strict";
import { GLCD_SVC, VDP_SVC, ROOT, boot, starterOn, volume, SHELL_SVC } from "./lib/fixtures.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { fontBytes } from "../tools/lib/font.mjs";
import { bounceSource } from "../tools/lib/bounce-source.mjs";
import { digitsOf, find, hello3, lcdRows, line, mon3Svc, svcMutant } from "./lib/mon3.mjs";
import { assembleProgram } from "../tools/lib/assemble.mjs";
import { buildRecipe, fileFetcher } from "../tools/tecvol.mjs";
import { needsStarter, needsUpgrade, prepareCard } from "../host/card.mjs";
import { RESIDENT_LINES, startupBytes, transientShell } from "../tools/lib/starter.mjs";
import { at, owners, shellMachine, word } from "./lib/shell.mjs";
import { tcBuild } from "../tools/tc.mjs";

const TED = pinned("TED.COM");
const TAS = pinned("LIVE TAS.COM");
const BAZC = pinned("BAZC.COM");
const RTL = pinned("BAZC.RTL");
const BAZ = pinned("BAZ.COM");
const BOUNCE = pinned("BOUNCE.BAS");
const LIFE = pinned("LIFE.BAS");
const MON3 = pinned("MON3.SVC");
const MRUN = pinned("MRUN.COM");
const PAGE_SKIP = TED.skip || TAS.skip || BAZC.skip || RTL.skip || BAZ.skip || BOUNCE.skip || LIFE.skip || MON3.skip || MRUN.skip;
const sha = (b) => createHash("sha256").update(b).digest("hex");
const textAt = (path) => Buffer.from(readFileSync(resolve(ROOT, path), "utf8").replace(/\n/g, "\r\n") + "\x1a", "latin1");
const text = (name) => textAt(`programs/${name}`);
// The starter adapts the pinned LF
// example to the glyph service, then
// holds it as CP/M text.
const bounceText = () => Buffer.from(bounceSource(ROOT).toString("latin1").replace(/\n/g, "\r\n") + "\x1a", "latin1");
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
  check(TED);
  check(TAS);
  check(BAZC);
  check(RTL);
  check(BAZ);
  check(BOUNCE);
  check(LIFE);
  check(MON3);
  check(MRUN);
  const { card, recipe } = starter();
  const snake = await assembleProgram(resolve(ROOT, "programs/SNAKE9.ASM"), { base: 0x4000 });
  assert.equal(sha(snake.bytes), "c1fa08cc2e19f13a56b41a484a56d9c9d1876ffa2d9ec4a82cdb780b962c3c5d", "the published Snake9 binary is preserved");
  const want = {
    ...Object.fromEntries(["LIVE.SVC", "LIVEDBG.SVC", "LIVEED.SVC", "LIVEOV1.SVC", "LIVEOV2.SVC", "LIVEOV3.SVC", "LIVEOV4.SVC", "LIVEDSK.SVC", "LIVESAV.SVC", "LIVE.HLP", "LIVEX.COM", "HELLO.COM", "HELLO.TBG"].map(name => {
      const pin = pinned(name);
      check(pin);
      return [name, sha(readFileSync(pin.path))];
    })),
    "LIVE.TXT": sha(text("LIVE.TXT")),
    "STARTUP.CMD": sha(Buffer.from("SHELL.COM\r\nVDP.SVC\r\nGLCD.SVC\r\n\x1a", "latin1")),
    "SHELL.COM": sha(await transientShell(ROOT)),
    "VDP.SVC": sha(VDP_SVC),
    "GLCD.SVC": sha(GLCD_SVC),
    "TED.COM": sha(readFileSync(TED.path)),
    "TC.COM": sha((await tcBuild()).bytes),
    "TAS.COM": sha(readFileSync(TAS.path)),
    "BAZC.COM": sha(readFileSync(BAZC.path)),
    "BAZC.RTL": sha(readFileSync(RTL.path)),
    "BAZ.COM": sha(readFileSync(BAZ.path)),
    "SAMPLE.ASM": sha(text("SAMPLE.ASM")),
    "DIGTONE.INC": sha(text("DIGTONE.INC")),
    "RTC.INC": sha(text("RTC.INC")),
    "FILEREC.INC": sha(text("FILEREC.INC")),
    "TIMES.BAS": sha(text("TIMES.BAS")),
    "BOUNCE.BAS": sha(bounceText()),
    "LIFE.BAS": sha(lifeText()),
    "CAVERNS.BAS": sha(text("CAVERNS.BAS")),
    "CAVERNS.TXT": sha(text("CAVERNS.TXT")),
    "DEMO.ASM": sha(text("DEMO.ASM")),
    "LIFE.ASM": sha(text("LIFE.ASM")),
    "M3DEMO.ASM": sha(text("M3DEMO.ASM")),
    "MON3.SVC": sha(readFileSync(MON3.path)),
    "MRUN.COM": sha(readFileSync(MRUN.path)),
    "HELLO3.ASM": sha(textAt("test/programs/hello3.asm")),
    "SNAKE9.ASM": sha(text("SNAKE9.ASM")),
    "SNAKE9.BIN": sha(snake.bytes),
    // Compiled by the pinned BAZC as the card is built: the Caverns record's, Bounce's and Life's.
    "CAVERNS.COM": "aec3524c415cfc9f15822ae6889257ca40169b7a17d37abf2a9cb3d8ae8d178d",
    // Starter 38: LIFE.BAS and BOUNCE.BAS from BAZ 14a6982, which names the
    // "VDP" record ("PICO" before: 6ff187e8... and 888071568f...).
    "LIFE.COM": "d5eeb6728ec05fdff21a30b424d57d0accd59765d0d629ca9cd816772c14b1be",
    "BOUNCE.COM": "9a6189f941d3b38fb41056894bb36fde3188cf4e09c636505ae9d47c508220da",
  };
  const core = ["STARTUP.CMD", "SHELL.COM", "VDP.SVC", "GLCD.SVC", "TED.COM", "TC.COM", "TAS.COM", "LIVE.SVC", "LIVEDBG.SVC", "LIVEED.SVC", "LIVEOV1.SVC", "LIVEOV2.SVC", "LIVEOV3.SVC", "LIVEOV4.SVC", "LIVEDSK.SVC", "LIVESAV.SVC", "LIVE.HLP"];
  const themes = {
    SYSTEM: ["BAZC.COM", "BAZC.RTL", "BAZ.COM", "MON3.SVC", "MRUN.COM", "SAMPLE.ASM", "DIGTONE.INC", "TIMES.BAS", "HELLO.COM", "HELLO.TBG", "LIVE.TXT"],
    ASM: ["SAMPLE.ASM", "DEMO.ASM", "DIGTONE.INC", "RTC.INC", "FILEREC.INC", "HELLO3.ASM", "LIVEX.COM"],
    BASIC: ["BAZC.COM", "BAZC.RTL", "BAZ.COM", "TIMES.BAS", "BOUNCE.BAS", "LIFE.BAS", "LIFE.ASM", "CAVERNS.BAS", "CAVERNS.TXT"],
    MON3: ["MON3.SVC", "MRUN.COM", "SNAKE9.ASM", "SNAKE9.BIN", "HELLO3.ASM", "M3DEMO.ASM"],
    GAMES: ["CAVERNS.COM", "CAVERNS.TXT", "BOUNCE.COM", "LIFE.COM", "MON3.SVC", "MRUN.COM", "SNAKE9.BIN"],
  };
  // BAZ 14a6982's BOUNCE.BAS adapted (0a2dfa81... from 28b7747's, which named the PICO).
  assert.equal(sha(bounceText()), "6e54ca0664711d4eb48043ef3fb9ad42ff3296fe8c699df747842c95b093525a", "the adapted CP/M source pin");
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
  for (const name of ["SHELL.SVC", "PICO.SVC", "PICO40.SVC", "PICO32.SVC"]) assert.equal(existsSync(resolve(ROOT, "dist/files", name)), false, `no ${name} in dist/files`);
});

test("the starter card boots, and CD ? lists its volumes", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const m = boot(Uint8Array.from(starter().card));
  assert.match(m.command("CD ?"), /\r\nSYSTEM +A:\r\nWORK +B:\r\nASM *\r\nBASIC *\r\nMON3 *\r\nGAMES *\r\nA:SYSTEM>$/);
  const top = m.read(7);
  const slot = Array.from({ length: 8 }, (_, i) => m.read(0x10 + i));
  const prompt = m.command("MON3.SVC");
  assert.match(prompt, /A:SYSTEM>$/);
  assert.doesNotMatch(prompt, /MON3>/);
  assert.ok(m.read(7) < top, "the standalone service is resident");
  assert.deepEqual(Array.from({ length: 8 }, (_, i) => m.read(0x10 + i)), slot);
  assert.deepEqual(m.violations, []);
});

const BOOTABLE = ["SYSTEM", "ASM", "BASIC", "MON3", "GAMES"];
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

test("a separately installed SHELL.SVC can still be loaded and unloaded", { skip: PAGE_SKIP }, () => {
  const image = Uint8Array.from(starter().card);
  volume(image, "A").write("SHELL.SVC", SHELL_SVC);
  const m = shellMachine(image);
  const top = word(m, 6);
  assert.equal(top - 0x100, 47157, "the starter's bare TPA");
  assert.match(at(m, "SERVICES"), /\r\n/, "the transient shell's SERVICES");
  at(m, "EXIT");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
  assert.match(at(m, "ECHO one!ECHO two"), twice, "the bare CCP after EXIT");
  assert.equal(word(m, 6), top);
  at(m, "SHELL.SVC");
  assert.deepEqual(owners(m).map((o) => o.name), ["SHELL"], "SHELL.SVC by name");
  assert.equal(word(m, 6), (top & 0xff00) - 0x500, "its five pages");
  assert.match(at(m, "ECHO one!ECHO two"), twice, "and its chaining");
  at(m, "UNLOAD");
  assert.equal(word(m, 6), top, "UNLOAD gives them back");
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
    volume(image, "A").write("SHELL.SVC", SHELL_SVC);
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
    at(m, "SHELL.SVC");
    assert.deepEqual(owners(m).map(o => o.name), ["SHELL", ...owner]);
    at(m, "UNLOAD");
    assert.deepEqual(owners(m).map(o => o.name), owner);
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
  assert.match(recipe.instruction, /BOUNCE plays a game on the VDP/);
  assert.match(recipe.instruction, /BAZC CAVERNS and BAZC BOUNCE rebuild them/);
  assert.match(recipe.instruction, /TAS HELLO3 HELLO3\.BIN builds the LCD example/);
  assert.match(recipe.instruction, /tap W\/A\/S\/D or the arrow keys, Q to quit/);
  assert.doesNotMatch(recipe.instruction, /CHAIN/);
  for (const label of ["SYSTEM", "ASM", "BASIC", "MON3", "GAMES"])
    assert.ok(!volume(card, label).list().some((f) => f.name === "DEMO.COM"), `no DEMO.COM on ${label}: TAS DEMO makes it`);
});

// BOUNCE.BAS, Baza's CALL demonstration, on a card as the Viewer runs it: the
// VDP at 40 columns and the matrix keyboard. What it checks follows
// Baza's tools/qualify-call-demo.mjs.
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
  keys("bazc bounce\r", "BAZC's build", () => m.ready() && /A(:\S*)?>$/.test(m.text(mark)));
  assert.match(m.text(mark), /COM written\r\n/);
  const com = Buffer.from(volume(card, "A").read("BOUNCE.COM"));
  assert.equal(com.length, 14592, "adapted BOUNCE.COM's length");
  assert.equal(sha(com), "9a6189f941d3b38fb41056894bb36fde3188cf4e09c636505ae9d47c508220da", "adapted BOUNCE.COM as the pinned BAZC compiles it");
  const writePort = m.cpu.hardware.ioWrite;
  let heardTone = false;
  m.cpu.hardware.ioWrite = (port, value) => {
    if ((port & 0xff) === 1 && value === 0xc0) heardTone = true;
    writePort(port, value);
  };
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
  assert.ok(heardTone, "BOUNCE still drives the speaker after ROM 4 was retired");
  assert.deepEqual(m.violations, []);
}

test("on the card, BAZC BOUNCE compiles, BOUNCE takes Graphics I with sprites, W/A/S/D and the arrow keys move the ship, ESC [ Z moves nothing, and Q gives the display back at A>", { skip: PAGE_SKIP, timeout: 900_000 }, () => {
  check(BOUNCE);
  bounceRound(starter().on("BASIC"));
});

test("BAZ BOUNCE drives the speaker without ROM 4", { skip: PAGE_SKIP }, () => {
  const m = boot(starter().on("BASIC"), VIEWER);
  const writePort = m.cpu.hardware.ioWrite;
  let heardTone = false;
  m.cpu.hardware.ioWrite = (port, value) => {
    if ((port & 0xff) === 1 && value === 0xc0) heardTone = true;
    writePort(port, value);
  };
  m.enqueueInput("baz bounce\r", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), heardTone), 600_000_000, "interpreted BOUNCE's first beep");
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
  assert.equal(exit.out, "EXIT\r\r\n\r\nA:MON3>", "EXIT, the first line typed, goes to A>, MON3 on it");
  assert.ok(onVdp(m), "the VDP is the console again");
  assert.deepEqual(m.violations, []);
}

test("with the historical service, LOAD HELLO3.BIN and GO write HELLO3's four lines on the LCD, Esc returns to MON3> and EXIT to A>", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = starter().on("MON3");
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
  const card = starter().on("MON3");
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
  assert.equal(exit.out, "EXIT\r\r\n\r\nA:MON3>", "EXIT, the first line typed, goes to A>, MON3 on it");
  assert.deepEqual(m.violations, []);
}

test("with the historical service after CON TTY, Esc held as the page holds it returns to MON3> and EXIT to A>", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = starter().on("MON3");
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
  const card = starter().on("MON3");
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
  assert.equal(exit.out, "EXIT\r\r\n\r\nA:MON3>", "EXIT, the first line typed, goes to A>, MON3 on it");
  assert.deepEqual(m.violations, []);
}

test("with the historical service, a key and then Esc, held as the page holds them, reach HELLO3, which shows the key and returns to MON3>, and EXIT to A>", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = starter().on("MON3");
  volume(card, "A").write("MON3.SVC", (await mon3Svc()).file);
  hello3KeyThenEsc(card);
});

test("mutant: a MON3.SVC whose matrix scan doesn't record the key leaves the 1 held, and the Esc never comes", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const svc = await mon3Svc();
  const file = svcMutant(svc, noRecord);
  const card = starter().on("MON3");
  volume(card, "A").write("MON3.SVC", file);
  assert.throws(() => hello3KeyThenEsc(card), /no key 1 on HELLO3's digits, and let go/);
});

// The starter holds only the source; the card's assembler makes the image.
test("on the card, TAS HELLO3 HELLO3.BIN builds the source-only example", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const card = starter().on("ASM");
  const want = await hello3();
  const m = boot(card);
  assert.ok(!volume(card, "A").list().some((f) => f.name === "HELLO3.BIN"), "no prebuilt image");
  assert.match(m.command("TAS HELLO3 HELLO3.BIN", { maxCycles: 3_000_000_000 }), /HELLO3\.BIN written/);
  const built = Buffer.from(volume(card, "A").read("HELLO3.BIN"));
  assert.equal(sha(built.subarray(0, want.length)), sha(want), "the card's HELLO3.BIN");
  assert.ok(built.subarray(want.length).every((b) => b === 0 || b === 0x1a), "nothing after the program but the record's padding");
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
  check(TED);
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

// A card the Viewer saved before the shell landed: the starter card's files of
// that time, with no SHELL.SVC, a MON3.SVC that installs without being
// entered, and the startup line the page wrote then for the VDP at 40 columns,
// CON PICO 40, which the page now takes out for its CON VDP line. Its VDP.SVC
// is today's starter card's.
const OLD_MON3 = JSON.parse(readFileSync(resolve(ROOT, "test/fixtures/mon3-55f0171.json"), "utf8"));
const NOTES = Buffer.from("my own notes\r\n\x1a", "latin1");
function preShellCard(startup = "CON PICO 40\r\n") {
  const card = Uint8Array.from(starter().card);
  const a = volume(card, "A");
  a.erase("SHELL.COM");
  a.write("MON3.SVC", Buffer.from(OLD_MON3.file, "base64"));
  a.write("STARTUP.CMD", Buffer.from(`${startup}\x1a`, "latin1"));
  a.write("NOTES.TXT", NOTES);
  a.write("SAMPLE.ASM", Buffer.from("; the user's own edit\r\n\x1a", "latin1"));
  volume(card, "B").write("WORK.TXT", NOTES);
  return card;
}
const filesOf = (card, drive) => Object.fromEntries(volume(card, drive).list().map((f) => [f.name, sha(volume(card, drive).read(f.name))]));
const startupOf = (card) => Buffer.from(volume(card, "A").read("STARTUP.CMD")).toString("latin1").split("\x1a")[0];
/** IMAGE is BEFORE byte for byte; on a difference, the first offset, never a diff of 10 MiB. */
function sameImage(image, before, what) {
  if (Buffer.compare(Buffer.from(image.buffer, image.byteOffset, image.length), Buffer.from(before.buffer, before.byteOffset, before.length)) === 0) return;
  const at = image.findIndex((b, i) => b !== before[i]);
  assert.fail(`${what}: the card differs at ${at < 0 ? `its length, ${image.length} against ${before.length}` : `${at.toString(16)}h`}`);
}
const userFiles = (card) => {
  const { "SHELL.COM": _t, "MON3.SVC": _m, "STARTUP.CMD": _c, ...rest } = filesOf(card, "A");
  return { A: rest, B: filesOf(card, "B") };
};

const LABELS = ["SYSTEM", "ASM", "BASIC", "MON3", "GAMES"];
/** Each starter volume's files, by name and sha256, as CARD holds them. */
const volumesOf = (card) => Object.fromEntries([...LABELS, "WORK"].map((label) => [label, filesOf(card, label)]));
const EDIT = Buffer.from("; the user's own edit\r\n\x1a", "latin1");

test("the web host: a card saved before the shell gets the starter's SHELL.COM and MON3.SVC, SHELL.COM first in STARTUP.CMD, keeps the user's files, and boots with the shell", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = preShellCard();
  assert.equal(OLD_MON3.sha256, sha(Buffer.from(OLD_MON3.file, "base64")), "the fixture's MON3.SVC");
  const before = userFiles(card);
  const bare = boot(Uint8Array.from(card), { tms: true, matrix: true, width: 40 });
  assert.match(bare.command("SERVICES"), /SERVICES\?/, "unprepared, it boots to the ROM's own prompt");
  assert.equal(needsStarter(card), true, "the page fetches the starter card for it");
  assert.equal(needsUpgrade(card, starter().recipe), true, "and so its recipe says");
  const got = prepareCard(card, "tms", "40", starter().card);
  assert.equal(got.problem, null);
  assert.equal(got.changed, true);
  assert.equal(got.note, "This card is from before the shell: the page gave it the starter card's SHELL.COM and MON3.SVC, and put SHELL.COM first in STARTUP.CMD. SAMPLE.ASM on SYSTEM kept: you changed it. Its other files are as they were.");
  const want = filesOf(starter().card, "A");
  const now = filesOf(card, "A");
  for (const name of ["SHELL.COM", "MON3.SVC"]) assert.equal(now[name], want[name], `the starter's ${name}`);
  assert.equal(startupOf(card), "SHELL.COM\r\nCON VDP 40\r\n", "the old CON PICO line gone for CON VDP");
  assert.deepEqual(userFiles(card), before, "every other file on A: and B: as it was, the user's SAMPLE.ASM among them");
  const m = boot(card, { tms: true, matrix: true, width: 40 });
  assert.doesNotMatch(m.command("SERVICES"), /SHELL/);
  assert.match(at(m, "ECHO one!ECHO two"), twice);
  assert.ok(onVdp(m), "CON VDP 40 made the VDP the console");
  assert.equal(m.read(m.sym("VWID")), 40);
  assert.deepEqual(m.violations, []);
  assert.equal(needsUpgrade(card, starter().recipe), false, "a file the user changed is no reason to upgrade");
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: false }, "once is enough");
});

test("the web host: a current card needs no upgrade and is unchanged by the starter's files, one whose SHELL.SVC the user erased stays without it, and a MON3.SVC the user chose stays", { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
  const card = Uint8Array.from(starter().card);
  assert.equal(needsStarter(card), false, "no starter card fetched for it");
  assert.equal(needsUpgrade(card, starter().recipe), false, "its recipe says so");
  assert.equal(needsUpgrade(card, starter().card), false, "and its image");
  assert.equal(needsStarter(card, starter().recipe), false);
  assert.equal(needsStarter(new Uint8Array(4096)), false, "nor for a card with no drive A");
  assert.equal(needsUpgrade(new Uint8Array(4096), starter().recipe), false);
  prepareCard(card, "tms", "40");
  const ready = card.slice();
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: false });
  sameImage(card, ready, "byte for byte");
  volume(card, "A").write("SHELL.SVC", SHELL_SVC);
  volume(card, "A").erase("SHELL.SVC");
  assert.equal(needsStarter(card), false, "standalone MON3 identifies a current card");
  assert.equal(needsUpgrade(card, starter().recipe), false, "an erased SHELL.SVC is the user's choice");
  const erased = filesOf(card, "A");
  assert.equal(prepareCard(card, "tms", "40", starter().card).note, null);
  assert.equal(volume(card, "A").find("SHELL.SVC"), undefined, "its newer MON3.SVC says it is a current card: no SHELL.SVC put back");
  assert.equal(filesOf(card, "A")["MON3.SVC"], erased["MON3.SVC"]);
  assert.equal(startupOf(card), "SHELL.COM\r\nCON VDP 40\r\n", "the display's line after the card's own SHELL.COM, with no SHELL.SVC put back");

  // The historical MON3.SVC, which no starter card held: the user's choice, kept.
  const chosen = Uint8Array.from(ready);
  volume(chosen, "A").write("MON3.SVC", (await mon3Svc()).file);
  const kept = chosen.slice();
  assert.equal(needsUpgrade(chosen, starter().recipe), false);
  assert.deepEqual(prepareCard(chosen, "tms", "40", starter().card), { problem: null, note: null, changed: false });
  sameImage(chosen, kept, "its own MON3.SVC");
});

// A card the Viewer saved from starter card 41: every bootable volume with
// SHELL.SVC first in STARTUP.CMD and no SHELL.COM.
function card41() {
  const card = Uint8Array.from(starter().card);
  for (const label of BOOTABLE) {
    const v = volume(card, label);
    v.erase("SHELL.COM");
    v.write("SHELL.SVC", SHELL_SVC);
    v.write("STARTUP.CMD", startupBytes(RESIDENT_LINES));
  }
  return card;
}

test("display changes respect bare CCP, shell aliases and erased resident shells", { skip: PAGE_SKIP }, () => {
  const fresh = starter().card;
  for (const line of ["", "SHELL", "A:SHELL", "SHELL.", "A:SHELL.", "a:shell.com"]) {
    const image = Uint8Array.from(fresh);
    volume(image, "A").write("STARTUP.CMD", startupBytes([line, "VDP.SVC"]));
    prepareCard(image, "tms", 40, fresh);
    assert.equal(startupOf(image), (line ? line + "\r\n" : "") + "CON VDP 40\r\n");
  }
  const old = card41();
  volume(old, "A").write("STARTUP.CMD", startupBytes(["SHELL"]));
  prepareCard(old, "tms", 40, fresh);
  assert.equal(startupOf(old), "SHELL.SVC\r\nCON VDP 40\r\n");
  for (const [image, prefix] of [[card41(), ""], [starterOn("BASIC", Uint8Array.from(fresh)), "SHELL.COM\r\n"]]) {
    if (prefix) volume(image, "A").write("SHELL.SVC", SHELL_SVC);
    volume(image, "A").erase("SHELL.SVC");
    const result = prepareCard(image, "tms", 40, fresh);
    assert.equal(result.problem, null);
    assert.doesNotMatch(result.note ?? "", /before the shell/);
    assert.equal(volume(image, "A").find("SHELL.SVC"), undefined);
    assert.equal(startupOf(image), prefix + "CON VDP 40\r\n");
  }
});

test("the web host: a card from starter card 41 keeps its resident shell at startup and gains SHELL.COM, and a new starter card keeps SHELL.COM first", { skip: PAGE_SKIP, timeout: 900_000 }, async () => {
  const { STARTER_HISTORY } = await import("../host/starter-history.mjs");
  const was = STARTER_HISTORY.starters.find((s) => s.revision === "41").files;
  assert.equal(sha(startupBytes(RESIDENT_LINES)), was["STARTUP.CMD"].sha256, "card 41's STARTUP.CMD");
  assert.equal(was["SHELL.COM"], undefined, "card 41 had no SHELL.COM");
  const card = card41();
  assert.equal(needsUpgrade(card, starter().recipe), true, "SHELL.COM is a shipped file it lacks");
  const got = prepareCard(card, "tms", "40", starter().card);
  assert.equal(got.note, "This card is from an older starter card. The page added the starter card's SHELL.COM. Its other files are as they were.");
  for (const label of BOOTABLE) assert.ok(volume(card, label).find("SHELL.COM"), `SHELL.COM on ${label}`);
  assert.equal(startupOf(card), "SHELL.SVC\r\nCON VDP 40\r\n", "its own choice, the resident shell, first");
  const old = shellMachine(card, { tms: true, matrix: true, noWait: true });
  old.runUntil(() => old.ready() && owners(old).length === 2 && old.consoleDisplay() === "vdp", 900_000_000, "card 41's prompt");
  assert.deepEqual(owners(old).map((o) => o.name), ["VDP", "SHELL"], "the resident shell and the driver");
  assert.deepEqual(prepareCard(card, "tms", "40", starter().card), { problem: null, note: null, changed: false }, "once is enough");

  const fresh = Uint8Array.from(starter().card);
  assert.deepEqual(prepareCard(fresh, "tms", "40"), { problem: null, note: null, changed: true });
  assert.equal(startupOf(fresh), "SHELL.COM\r\nCON VDP 40\r\n", "the new card's choice, the transient shell, first");
  const m = shellMachine(fresh, { tms: true, matrix: true, noWait: true });
  m.runUntil(() => m.ready() && owners(m).length === 1 && m.consoleDisplay() === "vdp", 900_000_000, "the page's prompt");
  assert.deepEqual([owners(m).map((o) => o.name), word(m, 6), m.read(m.sym("VWID"))], [["VDP"], 0xb600, 40], "only the driver resident");
  assert.match(at(m, "ECHO one!ECHO two"), twice);
  assert.deepEqual(m.violations, []);
});

test("the web host: a pre-shell card's own STARTUP.CMD lines follow SHELL.COM and the display's line and run under the shell, and a read-only one leaves the card as it was", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = preShellCard("GLCD.SVC\r\nTYPE NOTES.TXT\r\nDIR B: &CON");
  const prepared = prepareCard(card, "tms", "40", starter().card);
  assert.equal(prepared.changed, true);
  assert.match(prepared.note, /its later lines, which the ROM alone never ran, now run under the shell/);
  assert.equal(startupOf(card), "SHELL.COM\r\nCON VDP 40\r\nTYPE NOTES.TXT\r\nDIR B: &CON\r\n");
  const m = boot(card, { tms: true, matrix: true, width: 40 });
  assert.match(m.text(0), />TYPE NOTES\.TXT\r\nmy own notes\r\n/, "the user's TYPE ran");
  assert.match(m.text(0), />DIR B:\r\n\r\nWORK\.TXT +\d+\r\n[\s\S]*? free on B:WORK\r\nA(:\S*)?>CON\r\n/, "and the chained line, piece by piece under the shell");
  assert.deepEqual(m.violations, []);

  const locked = preShellCard();
  volume(locked, "A").write("STARTUP.CMD", Buffer.from("CON VDP 40\r\n\x1a", "latin1"), { readOnly: true });
  const before = locked.slice();
  const got = prepareCard(locked, "tms", "40", starter().card);
  assert.equal(got.problem, null, "its display line is already right");
  assert.match(got.note, /couldn't add the shell .*STARTUP\.CMD is read-only.*boots without the shell/);
  assert.equal(got.changed, false);
  sameImage(locked, before, "no SHELL.COM without its line: the card boots as it is");

  const old = preShellCard();
  volume(old, "A").write("STARTUP.CMD", Buffer.from("CON PICO 40\r\n\x1a", "latin1"), { readOnly: true });
  const was = old.slice();
  const refused = prepareCard(old, "tms", "40", starter().card);
  assert.match(refused.problem, /STARTUP\.CMD is read-only/, "an old CON PICO line it can't take out: the page says so");
  assert.equal(refused.changed, false);
  sameImage(old, was, "and the card boots as it is");
});

test("the web host: a pre-shell card with no MON3.SVC gets SHELL.COM and the starter's MON3.SVC, a shipped file it lacks, and only user 0's files count", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = preShellCard();
  volume(card, "A").erase("MON3.SVC");
  const got = prepareCard(card, "tms", "40", starter().card);
  assert.match(got.note, /starter card's SHELL\.COM, and put SHELL\.COM first in STARTUP\.CMD\. The page also added the starter card's MON3\.SVC\. /, "the note names what was written");
  for (const name of ["SHELL.COM", "MON3.SVC"]) assert.equal(filesOf(card, "A")[name], filesOf(starter().card, "A")[name]);

  // Another user's SHELL.COM and newer MON3.SVC aren't the ROM's: user 0 is upgraded, and they stay.
  const others = preShellCard();
  const a = volume(others, "A");
  const from = volume(starter().card, "A");
  a.write("SHELL.COM", from.read("SHELL.COM"), { user: 2 });
  a.write("MON3.SVC", from.read("MON3.SVC"), { user: 3 });
  const theirs = [sha(a.read("SHELL.COM", { user: 2 })), sha(a.read("MON3.SVC", { user: 3 }))];
  assert.equal(needsStarter(others), true);
  assert.match(prepareCard(others, "tms", "40", starter().card).note, /SHELL\.COM and MON3\.SVC/);
  const now = filesOf(others, "A");
  for (const name of ["SHELL.COM", "MON3.SVC"]) assert.equal(now[name], filesOf(starter().card, "A")[name], `user 0's ${name}, the starter's`);
  assert.deepEqual([sha(a.read("SHELL.COM", { user: 2 })), sha(a.read("MON3.SVC", { user: 3 }))], theirs, "users 2 and 3 as they were");
});

test("the web host: a pre-shell card whose files can't be written, a full A: or a full directory, gets its display line alone and a note; a read-only MON3.SVC is kept, and the rest go on", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const fill = (a) => a.write("FILL.DAT", new Uint8Array(a.freeBytes()));
  const cases = [
    ["a full A:", fill, /disk full/],
    ["a full directory", (a) => {
      for (let i = 0; a.scan().length < a.entries; i += 1) a.write(`E${i}.DAT`, new Uint8Array());
    }, /directory full/],
  ];
  for (const [what, spoil, why] of cases) {
    const card = preShellCard("GLCD.SVC\r\nTYPE NOTES.TXT\r\n");
    spoil(volume(card, "A"));
    const mon3 = sha(volume(card, "A").read("MON3.SVC"));
    const others = volumesOf(card);
    const got = prepareCard(card, "tms", "40", starter().card);
    assert.equal(got.problem, null, what);
    assert.equal(got.changed, true, `${what}: the display's line is set`);
    assert.match(got.note, /couldn't add the shell/, what);
    assert.match(got.note, why, what);
    assert.equal(startupOf(card), "CON VDP 40\r\nTYPE NOTES.TXT\r\n", `${what}: the display's line alone, as with no starter card`);
    assert.equal(volume(card, "A").find("SHELL.COM"), undefined, `${what}: no SHELL.COM`);
    assert.equal(sha(volume(card, "A").read("MON3.SVC")), mon3, `${what}: its own MON3.SVC`);
    const { SYSTEM: _a, ...rest } = volumesOf(card);
    const { SYSTEM: _b, ...was } = others;
    assert.deepEqual(rest, was, `${what}: nothing written on the other volumes either`);
  }

  // A read-only MON3.SVC is the user's mark: kept, and the shell added all the same.
  const card = preShellCard("GLCD.SVC\r\nTYPE NOTES.TXT\r\n");
  volume(card, "A").write("MON3.SVC", Buffer.from(OLD_MON3.file, "base64"), { readOnly: true });
  const mon3 = sha(volume(card, "A").read("MON3.SVC"));
  const got = prepareCard(card, "tms", "40", starter().card);
  assert.equal(got.note, "This card is from before the shell: the page gave it the starter card's SHELL.COM, and put SHELL.COM first in STARTUP.CMD, so its later lines, which the ROM alone never ran, now run under the shell. MON3.SVC on SYSTEM kept: it is read-only. SAMPLE.ASM on SYSTEM kept: you changed it. Its other files are as they were.");
  assert.equal(sha(volume(card, "A").read("MON3.SVC")), mon3, "its own MON3.SVC");
  assert.equal(filesOf(card, "A")["SHELL.COM"], filesOf(starter().card, "A")["SHELL.COM"]);
});

test("the web host: a pre-shell card that can't show the display chosen, the VDP with a VDP.SVC of its own, says so and is left as it was, starter card or not; one with none gets the starter's; for the LCD it needs nothing", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const old = Uint8Array.from(volume(starter().card, "A").read("VDP.SVC"));
  old[1] = 2;
  const own = (a) => {
    a.erase("VDP.SVC");
    a.write("VDP.SVC", old);
  };
  for (const from of [starter().card, null]) {
    const card = preShellCard("PICO.SVC\r\n");
    own(volume(card, "A"));
    const before = card.slice();
    const got = prepareCard(card, "tms", "40", from);
    assert.match(got.problem, /VDP\.SVC is format 2, from an older Tecos/, "no starter card's VDP.SVC was ever that one: the user's, kept");
    assert.deepEqual([got.note, got.changed], [null, false]);
    sameImage(card, before, "no SHELL.COM and no display line on a card with a problem");
  }
  const none = preShellCard("PICO.SVC\r\n");
  volume(none, "A").erase("VDP.SVC");
  const before = none.slice();
  assert.match(prepareCard(none, "tms", "40").problem, /no VDP\.SVC/, "with no starter card, the page can only say so");
  sameImage(none, before, "and leaves it");
  const added = prepareCard(none, "tms", "40", starter().card);
  assert.equal(added.problem, null);
  assert.match(added.note, /The page also added the starter card's VDP\.SVC\./);
  assert.equal(filesOf(none, "A")["VDP.SVC"], filesOf(starter().card, "A")["VDP.SVC"]);

  // The LCD's console is the ROM's: the old lines out and none in.
  const card = preShellCard("PICO.SVC\r\nCON PICO 40\r\nTYPE NOTES.TXT\r\n");
  own(volume(card, "A"));
  const got = prepareCard(card, "lcd", "40", starter().card);
  assert.equal(got.problem, null);
  assert.equal(got.changed, true);
  assert.match(got.note, /starter card's SHELL\.COM and MON3\.SVC.* VDP\.SVC on SYSTEM kept: you changed it\./);
  assert.equal(startupOf(card), "SHELL.COM\r\nTYPE NOTES.TXT\r\n", "SHELL.COM first and no display line");
});

// Earlier starter cards' files, from their builds (tools/starter-history.mjs
// --rebuild): card 38's STARTUP.CMD, VDP.SVC, TBUG.SVC and TBUG.HLP, in which
// it differs from card 40 but for GLCD.SVC, which it lacks, and card 36's
// SAMPLE.ASM.
const EARLIER = JSON.parse(readFileSync(resolve(ROOT, "test/fixtures/starter-earlier.json"), "utf8")).files;
const earlier = (revision, name) => {
  const f = EARLIER.find((e) => e.revision === revision && e.name === name);
  const bytes = Buffer.from(f.base64, "base64");
  assert.equal(sha(bytes), f.sha256, `the fixture's ${name}`);
  return bytes;
};
const CARD38 = ["STARTUP.CMD", "SHELL.SVC", "VDP.SVC", "TBUG.SVC", "TBUG.HLP", "TED.COM"];

/**
 * The starter card as card 38 made it, on every volume, with the user's own
 * changes: SYSTEM's SAMPLE.ASM edited, NOTES.TXT on SYSTEM and WORK.TXT on
 * WORK, and ASM's SAMPLE.ASM still card 36's. READONLY lists LABEL:NAME
 * files marked read-only.
 */
function card38({ readOnly = [] } = {}) {
  const card = Uint8Array.from(starter().card);
  for (const label of LABELS) {
    const v = volume(card, label);
    v.erase("GLCD.SVC");
    v.erase("SHELL.COM");
    for (const name of CARD38) v.write(name, earlier("38", name), { readOnly: readOnly.includes(`${label}:${name}`) });
  }
  volume(card, "SYSTEM").write("SAMPLE.ASM", EDIT);
  volume(card, "SYSTEM").write("NOTES.TXT", NOTES);
  volume(card, "ASM").write("SAMPLE.ASM", earlier("36", "SAMPLE.ASM"));
  volume(card, "WORK").write("WORK.TXT", NOTES);
  return card;
}

test("the web host: a card from starter card 38 gets every shipped file brought up to date on every volume, GLCD.SVC added and an earlier SAMPLE.ASM and VDP.SVC replaced, keeps the SAMPLE.ASM its user changed and the user's own files, and CON GLCD takes the GLCD", { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
  const { STARTER_HISTORY } = await import("../host/starter-history.mjs");
  const card = card38();
  // Card 38's own files, by the history, but for what the user changed.
  const was = STARTER_HISTORY.starters.find((s) => s.revision === "38").files;
  for (const label of LABELS) {
    const v = volume(card, label);
    for (const { name } of v.list()) {
      if (!was[name] && name !== "NOTES.TXT") v.erase(name);
    }
    v.write("TAS.COM", readFileSync(pinned("TAS.COM").path));
  }
  for (const label of LABELS) {
    for (const f of volume(card, label).list()) {
      if (f.name === "NOTES.TXT" || f.name === "SAMPLE.ASM") continue;
      const bytes = volume(card, label).read(f.name);
      assert.equal(sha(bytes.subarray(0, was[f.name].bytes)), was[f.name].sha256, `${label}:${f.name} as card 38 had it`);
    }
  }
  const users = { SYSTEM: { "NOTES.TXT": sha(volume(card, "SYSTEM").read("NOTES.TXT")), "SAMPLE.ASM": sha(volume(card, "SYSTEM").read("SAMPLE.ASM")) }, WORK: filesOf(card, "WORK") };
  assert.match(prepareCard(card.slice(), "glcd", "40").problem, /no GLCD\.SVC/, "with no starter card, the page can only say so");
  assert.equal(needsStarter(card), true, "no GLCD.SVC: the page fetches the starter card");
  assert.equal(needsUpgrade(card, starter().recipe), true, "its recipe says so");
  assert.equal(needsUpgrade(card, starter().card), true);

  const got = prepareCard(card, "glcd", "40", starter().card);
  assert.equal(got.problem, null);
  assert.equal(got.changed, true);
  assert.match(got.note, /older starter card/);
  for (const name of ["GLCD.SVC", "SHELL.COM", "LIVE.SVC", "TAS.COM", "VDP.SVC"]) {
    assert.ok(got.note.includes(name), got.note);
  }
  assert.match(got.note, /SAMPLE\.ASM on SYSTEM kept: you changed it/);
  const want = volumesOf(starter().card);
  const now = volumesOf(card);
  for (const label of LABELS) {
    for (const name of ["TBUG.SVC", "TBUG.HLP"]) {
      const old = earlier("38", name);
      assert.deepEqual(Buffer.from(volume(card, label).read(name).subarray(0, old.length)), old);
    }
    const prior = earlier("38", "SHELL.SVC");
    assert.deepEqual(Buffer.from(volume(card, label).read("SHELL.SVC").subarray(0, prior.length)), prior);
    for (const [name, hash] of Object.entries(want[label])) {
      if (name === "STARTUP.CMD" || (label === "SYSTEM" && name === "SAMPLE.ASM")) continue;
      assert.equal(now[label][name], hash, `${label}:${name}, the starter's`);
    }
  }
  assert.equal(now.SYSTEM["SAMPLE.ASM"], users.SYSTEM["SAMPLE.ASM"], "the SAMPLE.ASM its user changed");
  assert.equal(now.SYSTEM["NOTES.TXT"], users.SYSTEM["NOTES.TXT"], "the user's own file");
  assert.deepEqual(now.WORK, users.WORK, "WORK as it was");
  assert.equal(startupOf(card), "SHELL.SVC\r\nCON GLCD\r\n", "the GLCD's line");
  assert.equal(needsUpgrade(card, starter().recipe), false, "current now");
  assert.equal(needsStarter(card), false);
  assert.deepEqual(prepareCard(card, "glcd", "40", starter().card), { problem: null, note: null, changed: false }, "once is enough");
  const m = boot(card, { matrix: true, glcd: true });
  assert.equal(m.consoleDisplay(), "glcd", "STARTUP.CMD's CON GLCD loaded GLCD.SVC and took the GLCD");
  assert.match(m.command("CON"), /\r\nCON: GLCD\r\n/);
  assert.deepEqual(m.violations, []);
});

test("the web host: on a card from starter card 38 a read-only shipped file is kept and named, the rest brought up to date; a full volume changes nothing", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = card38({ readOnly: ["SYSTEM:VDP.SVC", "GAMES:VDP.SVC"] });
  const got = prepareCard(card, "tms", "40", starter().card);
  assert.equal(got.problem, null);
  assert.match(got.note, /replaced its SAMPLE\.ASM, TED\.COM and VDP\.SVC with the starter card's\. SAMPLE\.ASM on SYSTEM kept: you changed it\. VDP\.SVC on SYSTEM and GAMES kept: they are read-only\. /);
  const vdp38 = sha(Buffer.concat([earlier("38", "VDP.SVC"), Buffer.alloc(Math.ceil(844 / 128) * 128 - 844)]));
  const vdp = (label) => filesOf(card, label)["VDP.SVC"];
  assert.deepEqual([vdp("SYSTEM"), vdp("GAMES")], [vdp38, vdp38], "the read-only ones, card 38's");
  for (const label of ["ASM", "BASIC", "MON3"]) assert.equal(vdp(label), filesOf(starter().card, label)["VDP.SVC"], `${label}'s, the starter's`);
  assert.equal(filesOf(card, "SYSTEM")["GLCD.SVC"], filesOf(starter().card, "SYSTEM")["GLCD.SVC"], "GLCD.SVC added beside it");
  assert.equal(needsUpgrade(card, starter().recipe), false, "a read-only file is no reason to upgrade again");

  // Room for some of the files and not all: nothing changes, and the note says why.
  for (const label of ["SYSTEM", "GAMES"]) {
    const full = card38();
    prepareCard(full, "tms", "40");
    const v = volume(full, label);
    v.write("FILL.DAT", new Uint8Array(v.freeBytes()));
    const before = full.slice();
    const refused = prepareCard(full, "tms", "40", starter().card);
    assert.equal(refused.problem, null, label);
    assert.equal(refused.changed, false, `${label}: its display line was already right`);
    assert.match(refused.note, /^This card is from an older starter card, and the page couldn't bring its files up to date \(disk full\), so it keeps its own\./, label);
    sameImage(full, before, `${label} full: not one file written on any volume`);
    const glcd = prepareCard(full, "glcd", "40", starter().card);
    assert.match(glcd.problem, /no GLCD\.SVC/, `${label}: the GLCD needs the GLCD.SVC that couldn't be added`);
    sameImage(full, before, `${label}: and the card boots as it is`);
  }
});

test("the web host: a card from before the shell with card 38's files gets SHELL.COM and MON3.SVC and the rest brought up to date at once", { skip: PAGE_SKIP, timeout: 300_000 }, () => {
  const card = card38();
  const a = volume(card, "A");
  a.erase("SHELL.SVC");
  a.write("MON3.SVC", Buffer.from(OLD_MON3.file, "base64"));
  a.write("STARTUP.CMD", Buffer.from("CON PICO 40\r\n\x1a", "latin1"));
  assert.equal(needsUpgrade(card, starter().recipe), true);
  const got = prepareCard(card, "tms", "40", starter().card);
  assert.equal(got.note, "This card is from before the shell: the page gave it the starter card's SHELL.COM and MON3.SVC, and put SHELL.COM first in STARTUP.CMD. The page also added the starter card's GLCD.SVC and replaced its SAMPLE.ASM, TED.COM and VDP.SVC with the starter card's. SAMPLE.ASM on SYSTEM kept: you changed it. Its other files are as they were.");
  const want = filesOf(starter().card, "A");
  for (const name of ["SHELL.COM", "MON3.SVC", "GLCD.SVC", "VDP.SVC"]) assert.equal(filesOf(card, "A")[name], want[name], `the starter's ${name}`);
  assert.equal(startupOf(card), "SHELL.COM\r\nCON VDP 40\r\n");
  assert.equal(needsUpgrade(card, starter().recipe), false);
});

test("the web host's starter history holds every file of the current starter card under its revision, and card 27 onwards from git history", { skip: PAGE_SKIP, timeout: 300_000 }, async () => {
  starter();
  const { STARTER_HISTORY } = await import(`../host/starter-history.mjs?${Date.now()}`);
  const { recipe } = starter();
  const mine = STARTER_HISTORY.starters.filter((s) => s.revision === recipe.revision);
  for (const c of recipe.components) {
    for (const f of c.files) assert.ok(mine.some((s) => s.files[f.name]?.sha256 === f.sha256 && s.files[f.name].bytes === f.bytes), `${f.name} of starter card ${recipe.revision} in host/starter-history.mjs`);
  }
  const built = new Set(STARTER_HISTORY.starters.filter((s) => s.commit).map((s) => Number(s.revision)));
  for (let r = 27; r < Number(recipe.revision); r += 1) assert.ok(built.has(r), `starter card ${r} rebuilt from git history`);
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

test("a starter upgrade leaves an existing HELLO project unpaired", { skip: PAGE_SKIP }, () => {
  for (const name of ["HELLO.TBG", "HELLO.COM"]) {
    const card = Uint8Array.from(starter().card);
    const a = volume(card, "A");
    for (const f of ["HELLO.TBG", "HELLO.COM"]) a.erase(f);
    a.write(name, NOTES);
    a.erase("LIVE.SVC");
    const before = a.read(name).slice();
    assert.equal(prepareCard(card, "lcd", 40, starter().card).problem, null);
    assert.ok(a.list().some(f => f.name === "LIVE.SVC"));
    assert.deepEqual(a.list().filter(f => /^HELLO\./.test(f.name)).map(f => f.name), [name]);
    assert.deepEqual(a.read(name), before);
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
      const wait = re => m.runUntil(() => m.pc === 0xbf40 && m.cpu.cpu.c === 6 &&
        re.test(m.lcdScreen().join("|")), 200e6, String(re));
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
      // The Editor marks its selected line with the LCD's right arrow, 7Eh.
      wait(/~LD A,41.*EDIT/);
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
