#!/usr/bin/env node
import { fontPackage } from "./lib/font-package.mjs";
// Produce the release set in dist/: the ROM image, its map and census,
// the card's programs, a recipe that lists them with their digests, the
// starter card built from that recipe, and the memory map document. The
// starter card is the one card: the Viewer runs it too.
//
// Run after npm run build.

import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { displayFiles } from "./lib/starter.mjs";
import { SOURCE_VOLUMES, sourceFiles } from "./lib/source-volumes.mjs";
import { cmdrProgram } from "./lib/cmdr.mjs";
import { basecBytes } from "./lib/basec.mjs";
import { tasProgram } from "./lib/tas.mjs";
import { tedProgram } from "./lib/ted.mjs";
import { mon3Service } from "./lib/mon3.mjs";
import { buildRecipe, saveImage } from "./tecvol.mjs";
import { live } from "../apps/live/tools/live.mjs";
import { LIVE } from "./lib/live.mjs";
import { PROFILES } from "./build.mjs";
import { pageZeroDeclarations } from "./lib/media-source.mjs";
import { tasAssembler, traceRom } from "./lib/tas-rom.mjs";

import { assembleDistributionCom, assembleGlcd, assembleVdp } from "./lib/tas-distribution.mjs";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const DIST = resolve(ROOT, "dist");
const FILES = resolve(DIST, "files");
const hex = (v, w = 4) => v.toString(16).toUpperCase().padStart(w, "0") + "h";
const sha = (b) => createHash("sha256").update(b).digest("hex");

const REVISION = "110";

// Programs assembled from the tree onto the card: none, since the ROM's CD
// puts a volume on a drive and lists them.
const PROGRAMS = [];

// Every volume but WORK carries the same core, so the shell, the
// editor, the assemblers, the debugger and the MON-3 runner are there
// whichever volume is on A:, plus its own files (KD-527). Nothing compiled
// from a source on the card is on it: the user builds it. B: is the WORK
// disk and C: and D: spare drives for any of them.
const CORE = ["STARTUP.CMD", "SHELL.COM", "HELP.COM", "VDP.SVC", "GLCD.SVC", "MON3.SVC", "TAS.COM", "TED.COM", "CMDR.COM", ...LIVE];
const THEMES = [
  { label: "SYSTEM", files: ["SAMPLE.ASM", "DIGTONE.INC", "HELLO.COM", "HELLO.TBG"] },
  { label: "ASM", files: ["SAMPLE.ASM", "DIGTONE.INC", "DEMO.ASM", "RTC.INC", "LIFE.ASM", "HELLO3.ASM", "M3DEMO.ASM", "SNAKE9.ASM"] },
  { label: "BASIC", files: ["BASE.COM", "BASEC.COM", "BASEC.RTL", "TIMES.BAS", "LIFE.BAS", "BOUNCE.BAS", "CAVERNS.BAS", "CAVERNS.TXT"] },
];

/** Tecos's fixed state in page zero, 0040h-004Fh, from the EQUs in src/layout.asm. */
function pageZeroState() {
  const src = ["abi.inc", "layout.asm"].map(file => readFileSync(resolve(ROOT, "src", file), "utf8")).join("\n");
  return pageZeroDeclarations(src)
    .map((r) => `| ${hex(r.at)} | \`${r.name}\` | ${r.what} |`)
    .join("\n");
}

/**
 * The ROM figures in docs/rom-services.md, from the debug80 build: each
 * "<!-- media: name -->...<!-- end -->" span is rewritten, so the figures
 * follow the ROM. The free space is one gap, from the end of the code to the
 * end of the ROM.
 */
function romServicesFigures(census) {
  const n = (v) => v.toLocaleString("en-US");
  const spans = {
    "rom-space": `It holds ${n(census.rom.used)} bytes (\`${census.profile}\`) and has ${n(census.rom.free)} free,\nin one gap after the code at the end of the ROM.`,
    "rom-free": n(census.rom.free),
  };
  const path = resolve(ROOT, "docs/rom-services.md");
  let text = readFileSync(path, "utf8");
  for (const [name, value] of Object.entries(spans)) {
    const re = new RegExp(`(<!-- media: ${name} -->)[\\s\\S]*?(<!-- end -->)`);
    if (!re.test(text)) throw new Error(`docs/rom-services.md has no ${name} span`);
    text = text.replace(re, (_, open, close) => `${open}${value}${close}`);
  }
  return { path, text };
}

function memoryMap(census, symbols) {
  const rows = (list) => list.map((r) => `| ${hex(r.start)}–${hex(r.end - 1)} | ${r.bytes} | ${r.label} |`).join("\n");
  const s = census.ram.stacks;
  const starter = census.ram.cards.starter;
  const starterRegions = [
    { start: starter.entry, end: starter.entry + 3, bytes: 3, label: "BDOS entry jump, starter card" },
    { start: starter.alvBase, end: census.ram.fixedBase, bytes: census.ram.fixedBase - starter.alvBase, label: "allocation vectors, starter card" },
    ...census.ram.regions.slice(3),
  ].filter((region) => region.bytes);
  const at = (name) => {
    const x = symbols.find((y) => y.name === name);
    return x.address ?? x.value;
  };
  const lines = at("NLINES");
  const span = (a, n, what) => `| ${hex(a)}–${hex(a + n - 1)} | ${n} | ${what} |`;
  const expand1 = [
    span(0x8000, lines * 512, `the block cache's ${lines} lines, 512 bytes each`),
    span(at("CTAB"), lines * 4, "each line's card block, 4 bytes, FFFFFFFFh while empty"),
    span(at("CDIRTY"), lines, "each line's dirty byte, nonzero while the card lacks its changes"),
    span(0xbd00, 768, "free, watched by the host so that a stray write fails"),
  ].join("\n");
  const cacheState = [
    ["SDXB", "LATEXP while a card block goes to or from a cache line"],
    ["CNEXT", "the next line in turn"],
    ["CWTYPE", "BIOS WRITE's type, C"],
    ["CIFF", "the flags a BIOS entry found, its interrupt state in P/V"],
    ["CANY", "nonzero when a data line may be held behind on the logged drive: line + 2 names the line whose last data write was to record 0, 1 or 2 of its block, which ordinary entry passes over while HKERR is zero (in silent error mode a refusal can leave HKERR set after the card recovers, and entry then writes the line partly filled), and 1 names none"],
    ["CPEND", "the pending block outside the logged drive: its line plus one, 0 for none"],
    ["HKCNT", "number of dirty first-dirty queue entries"],
    ["HKRPOS", "next position in the frozen eligibility round"],
    ["HKRLEN", "number of positions in the frozen round"],
    ["HKDEP", "logical outer/nested API depth"],
    ["HKBUSY", "private worker/report callback guard"],
    ["HKERR", "deferred or reported failed-write episode"],
  ]
    .map(([n, what]) => `| ${hex(at(n))} | \`${n}\` | ${what} |`)
    .join("\n");
  return `# Memory map

Generated by \`tools/media.mjs\` from the \`${census.profile}\` build
(ROM SHA-256 \`${census.sha256}\`), the one image for every board.

## CPU address space

| Addresses | Contents |
| --- | --- |
| 0000h–07FFh at reset | Boot overlay: ROM C000h–C7FFh |
| 0000h–00FFh | CP/M page zero; RST 1–5 (0008h–002Fh) programs', RST 6 (0030h) the debugger's, RST 7 (0038h) the interrupt vector, the only one a service may claim; 0040h the latch's shadow, 0041h–004Fh unused by Tecos |
| 0100h–${hex(starter.entry - 1)} | Bare starter TPA, ${starter.tpa} bytes |
| ${hex(starter.entry)}–BFFFh | BDOS entry jump and resident workspace in EXPAND 0 |
| 8000h–BFFFh | EXPAND 0 (classic workspace and TPA) or EXPAND 1 |
| C000h–FFFFh | Tecos ROM |

The word at 0006h is ${hex(starter.entry)} on the starter card; cold boot sets it
below four 64-byte allocation-vector slots, a page, including the spare
drives C: and D:.
The startup shell, SHELL.COM, takes no resident pages, so the word stays
there until a service loads: B600h, leaving 46,336 bytes, with the VDP's
driver and B500h, 46,080, with the GLCD's.
The two-volume reference card, with no drives field, instead has
${hex(census.ram.cards.twoVolume.entry)} and ${census.ram.cards.twoVolume.tpa} bytes bare. The word at 0001h points into the RAM BIOS table at
${hex(census.ram.ramBios)}.

## ROM (${census.rom.used} of ${census.rom.bytes} bytes used, ${census.rom.free} free)

| Addresses | Bytes | Region |
| --- | ---: | --- |
${rows(census.rom.regions)}

## Restart vectors, 0008h–003Fh

RST 1 to RST 5 are the running program's: it starts after a warm boot, with
them at their defaults, writes the ones it uses and saves nothing, and the
warm boot it ends with sweeps them. RST 6 is kept for the
debugger's breakpoints, and no one else's: \`BASEC.COM\` takes only RST 1 to
RST 5 while it compiles. RST 7 is the interrupt
vector, and the only one a service may claim (Origo KD-434). Every warm boot,
unload and failed \`INIT\` gives RST 1 to RST 6 seven zeros and a RET,
whatever they hold, and 0038h EI, RETI and zeros unless it holds a jump above
the top (\`docs/services.md\`).

## Page zero, 0040h–004Fh

CP/M leaves these bytes to the BIOS. Tecos keeps one here, the latch's
shadow, the only byte read while EXPAND 1 is in view; 0041h–004Fh are unused
by Tecos, cleared at cold boot, and the console's state is in the workspace.
The standalone \`MON3.SVC\` installs \`RST 10h\` on client activation.
Warm boot restores that slot to its default.

| Address | Name | Contents |
| --- | --- | --- |
${pageZeroState()}

## Classic resident RAM, starter card

| Addresses | Bytes | Region |
| --- | ---: | --- |
${rows(starterRegions)}

The block cache and housekeeping state, in classic RAM above:

| Address | Name | Contents |
| --- | --- | --- |
${cacheState}

Housekeeping uses126 previously reserved bytes: two thirty-byte line-index
queues at \`${hex(at("HKQ"))}\` and \`${hex(at("HKROUND"))}\`, eight context
bytes, a two-byte guard and its56-byte private stack. The outer hardware/BIOS
return PC is the separate two-byte \`APIRTPC\` slot at \`${hex(at("APIRTPC"))}\`;
nested calls inherit that owner. These are internal workspace, not public ABI.

## EXPAND 1

Cold boot clears it. Programs reach none of it: no Tecos interface leaves
it in view. A program that puts it in view itself and ends without putting
EXPAND 0 back finds BF03h empty and runs on into the ROM at C000h; the ROM
tells that from a reset, since the overlay is off, and warm boots, so the
cache's lines are attempted as at any exit, retaining failed data for retry.

| Addresses | Bytes | Contents |
| --- | ---: | --- |
${expand1}

## Stacks

| Stack | Range | Bytes |
| --- | --- | ---: |
| Cold boot | below 8000h, then the BDOS's once the workspace is clear (KE-173) | — |
| BIOS (warm boot) | ${hex(s.bios.base)}–${hex(s.bios.top - 1)} | ${s.bios.bytes} |
| CCP | ${hex(s.ccp.base)}–${hex(s.ccp.top - 1)} | ${s.ccp.bytes} |
| BDOS (and cold boot's mount and DIAG) | ${hex(s.bdos.base)}–${hex(s.bdos.top - 1)} | ${s.bdos.bytes} |
| Housekeeping private worker | ${hex(s.worker.base)}–${hex(s.worker.top - 1)} | ${s.worker.bytes} |

The worker temporarily owns the physical stack for maintenance and notices;
logical BDOS nonreentrancy and console-hook restrictions still apply.

## Serial timing

Bit time ${census.serial.bitCycles.toFixed(1)} T-states at 4 MHz; transmit
loop ${census.serial.txBitCycles}, receive loop ${census.serial.rxBitCycles}.
`;
}

async function main() {
  const fontNotices = fontPackage(ROOT).notices;
  const builds = Object.keys(PROFILES).map(profile => {
    const dir = resolve(ROOT, "build", profile);
    const mapBytes = readFileSync(resolve(dir, "tecos.d8.json"));
    const map = JSON.parse(mapBytes);
    if (map.generator?.name !== "tas") throw new Error("main ROM map was not generated with tas; rebuild with npm run build");
    const rom = readFileSync(resolve(dir, "tecos.rom"));
    const censusBytes = readFileSync(resolve(dir, "census.json"));
    const census = JSON.parse(censusBytes);
    const sha256 = sha(rom);
    if (rom.length !== 0x4000 || census.rom.bytes !== rom.length || census.sha256 !== sha256) {
      throw new Error(`main ROM size or SHA-256 differs from the census for ${profile}`);
    }
    return { profile, dir, rom, mapBytes, censusBytes, census, sha256, mapDocument: memoryMap(census, map.symbols) };
  });
  const tas = tasProgram(ROOT);
  const ted = (await tedProgram(ROOT)).bytes;
  const basec = basecBytes(ROOT, "BASEC.COM");
  const rtl = basecBytes(ROOT, "BASEC.RTL");
  const run = await tasAssembler();
  const program = (name) => assembleDistributionCom(ROOT, run, name);
  const files = [];
  for (const p of PROGRAMS) {
    files.push({ ...p, bytes: await program(p.name) });
  }
  files.push(...await displayFiles(ROOT, {
    assembleVdp: () => assembleVdp(ROOT, run),
    assembleGlcd: () => assembleGlcd(ROOT, run),
    assembleTransient: async () => (await run({
      root: ROOT, entry: "programs/shell.asm", origin: 0x100, phase: "final", target: "SHELL.COM", flat: true,
    })).image,
  }));
  files.push({ name: "TED.COM", description: "TED, the editor: TED NAME, F9 builds with TAS, F5 builds and runs, ^S save, ^Q quit", bytes: ted });
  files.push({ name: "CMDR.COM", description: "Commander file manager. F1 opens Help, F3 views a file and F9 checks free space. Exit the MON3 session before starting CMDR.", bytes: (await cmdrProgram(ROOT)).bytes });
  // SAMPLE.ASM, a first program for TAS, and TIMES.BAS, a first program for
  // BASEC, as CP/M text files. The card holds no text file but source, apart
  // from CAVERNS.TXT, the adventure's rules and commands.
  const textAt = (path) => Buffer.from(readFileSync(resolve(ROOT, path), "utf8").replace(/\n/g, "\r\n") + "\x1a", "latin1");
  const text = (name) => textAt(`programs/${name}`);
  const liveFiles = (await live()).files;
  for (const name of [...LIVE, "HELLO.COM", "HELLO.TBG"]) {
    files.push({ name, description: name === "LIVEX.COM" ? "Export a LIVE project to assembly source" : "LIVE HELLO on SYSTEM. F1 opens help.", bytes: liveFiles[name] });
  }
  files.push({ name: "SAMPLE.ASM", description: "a first program to build: TAS SAMPLE, then SAMPLE", bytes: text("SAMPLE.ASM") });
  for (const name of ["DIGTONE.INC", "RTC.INC"]) {
    files.push({ name, description: "TAS hardware routines linked by the starter programs", bytes: text(name) });
  }
  files.push({ name: "TIMES.BAS", description: "a first BASIC program: BASEC TIMES, then TIMES", bytes: text("TIMES.BAS") });
  files.push({ name: "TAS.COM", description: "TAS, the assembler: TAS NAME, NAME.ASM to NAME.COM and NAME.TBG", bytes: tas });
  files.push({ name: "BASEC.COM", description: "BASEC, the BASIC compiler: BASEC NAME, NAME.BAS to NAME.COM", bytes: basec });
  files.push({ name: "BASE.COM", description: "BASE NAME opens the token editor. Ctrl-F finds and Ctrl-T replaces text. F5 runs it and F9 saves and compiles it", bytes: basecBytes(ROOT, "BASE.COM") });
  files.push({ name: "BASEC.RTL", description: "BASEC links the routines each program needs from this library", bytes: rtl });
  // Bounce, as CP/M text.
  const bounce = Buffer.from(basecBytes(ROOT, "BOUNCE.BAS").toString("latin1").replace(/\n/g, "\r\n") + "\x1a", "latin1");
  files.push({ name: "BOUNCE.BAS", description: "a BASIC game with sprites on the VDP: BASEC BOUNCE, then BOUNCE; W/A/S/D or the arrow keys steer, Q quits", bytes: bounce });
  // The Game of Life, as CP/M text.
  const life = Buffer.from(basecBytes(ROOT, "LIFE.BAS").toString("latin1").replace(/\n/g, "\r\n") + "\x1a", "latin1");
  files.push({ name: "LIFE.BAS", description: "Conway's Game of Life on the VDP, 32 x 24 cells, four to a tile: BASEC LIFE, then LIFE, or BASE LIFE and F5 to interpret it; R starts a new field, Q quits", bytes: life });
  // LIFE.ASM, the same Life in Z80 assembly, as source: TAS LIFE builds it.
  files.push({ name: "LIFE.ASM", description: "Conway's Game of Life in Z80 assembly, as LIFE.BAS draws it: TAS LIFE, then LIFE; R starts a new field, Q quits", bytes: text("LIFE.ASM") });
  files.push({ name: "CAVERNS.BAS", description: "BASE CAVERNS opens the adventure. F5 plays it. BASEC CAVERNS builds a standalone program", bytes: text("CAVERNS.BAS") });
  files.push({ name: "CAVERNS.TXT", description: "Playing Caverns and rebuilding it with BASEC", bytes: text("CAVERNS.TXT") });
  const abi = readFileSync(resolve(ROOT, "src/abi.inc"));
  const demo = await program("DEMO.COM");
  // DEMO.COM is built and checked here, but the card holds only its source:
  // TAS DEMO on the card makes it.
  files.push({ name: "DEMO.ASM", description: "a demonstration of the hardware, LCD, digits, LEDs and VDP, as source: TAS DEMO builds DEMO.COM, TED DEMO.ASM reads it", bytes: text("DEMO.ASM") });
  // The MON-3 service, from services/mon3/src. The ROM runs .MN3 programs
  // under it. The MON-3 examples are source: TAS builds each MN3 on the card.
  const mon3 = await mon3Service(ROOT);
  files.push({ name: "MON3.SVC", description: "MON-3 compatibility service: load it, then type a program's name, as SNAKE9", bytes: mon3 });
  files.push({ name: "HELLO3.ASM", description: "HELLO3's source: TAS HELLO3 HELLO3.MN3 builds it, TED HELLO3.ASM reads it", bytes: text("HELLO3.ASM") });

  files.push({ name: "M3DEMO.ASM", description: "MON-3 LCD demo's source: TAS M3DEMO M3DEMO.MN3 builds it", bytes: text("M3DEMO.ASM") });

  files.push({ name: "SNAKE9.ASM", description: "Tutankhamen's Snake source: TAS SNAKE9 SNAKE9.MN3 builds the game, MON3.SVC then SNAKE9 plays it", bytes: text("SNAKE9.ASM") });

  // Revision 27 introduces the 2 MiB starter volume geometry; 28 adds LIFE
  // and BAZ 28b7747; 29 takes LIFE at 16 x 12 cells from BAZ 7e68f77; 30
  // takes the faster BAZ and BAZC from BAZ e630611; 31 takes LIFE at 32 x
  // 24 cells from BAZ 688950b; 32 takes LIFE's quicker start from BAZ
  // 8971788; 33 takes LIFE double buffered from BAZ 70c4d85; 34 takes
  // LIFE in 67 lines from BAZ 4624796; 35 takes LIFE in 39 lines from
  // BAZ fba1c2e; 36 adds LIFE.ASM to BASIC; 37 puts NO OVERLAY on its own
  // line and has SAMPLE.ASM's comments name major 6; 38 has VDP.SVC in
  // place of GLCD.SVC, the GLCD's console now the ROM's (KD-485), and takes
  // LIFE and BOUNCE naming the VDP record from BAZ 14a6982; 39 takes TBUG
  // a8e6b7a, whose W saves the program over its COM file; 40 has GLCD.SVC
  // again, the LCD's console now the ROM's (KD-488), and STARTUP.CMD
  // SHELL.SVC, VDP.SVC and GLCD.SVC; 41 has the five-page shell of ABI 6.7,
  // its stack in the TPA, with scripts, ECHO and PAUSE in the ROM and TYPE,
  // ERA and REN the shell's; 42 starts the transient SHELL.COM from
  // STARTUP.CMD and keeps SHELL.SVC for use by name; 43 has SHELL.COM as
  // its one shell, with no SHELL.SVC; 47 tidies the card (KD-527): one
  // core on SYSTEM, ASM and BASIC, no GAMES or MON3 volume, nothing compiled
  // from a source on the card, and no text file but source and CAVERNS.TXT;
  // 49 renames TC.COM to TECO.COM. 50 ships the pinned CMDR.COM, TED
  // 165aa3c and TAS 763cc5a, with the ROM giving Ctrl+arrows their own keys.
  // 51 replaces BAZ and BAZC with the BASE editor and BASEC compiler.
  // 52 adds BASET.COM, the token editor under development, beside BASE.
  // 53 ships Commander's tall panel on the GLCD and VDP, at ABI 6.12.
  // 54 moves BASET.COM to its TN_ROW build.
  // 55 takes Commander's picker page-size and ~ fixes.
  // 56 takes Commander's Ctrl+F4, Ctrl+F3 and Shift+F3 file prompts and
  // BASET's faster listing of tokenised rows.
  // 57 completes Commander’s Ctrl and Shift file prompts for F3 to F6.
  // 58 lets Commander finish an interrupted F6 rename.
  // 59 speeds up tokenising and listing rows in BASET.
  // 60 reduces CMDR.COM by 1,320 bytes.
  // 61 updates BASET row editing and console recovery.
  // 62 shows both Commander panels on 40- and 80-column VDPs.
  // 63 pairs LIVE and TAS with TBG4 and updates Commander and BASET.
  // 64 updates TED row writes, Commander loading and the TBG4 card assembler.
  // 65 updates card TAS arithmetic and value checks.
  // 66 packs the shared instruction descriptors in card TAS.
  // 67 updates card TAS to capture TBG4 fields during evaluation.
  // 68 updates Commander save recovery, replacement and panel refresh.
  // 69 updates card TAS to handle long TBG4 expressions.
  // 70 makes the token editor BASE.COM and retires BASET.COM.
  // 71 updates BASE to leave more room for BASIC programs.
  // 72 loads the BASE editor and interpreter in turn so CAVERNS fits.
  // 73 updates BASE stack checks, load recovery and drive restoration.
  // 74 adds Commander progress, marked totals and the F9 space check.
  // 75 fixes a failed F9 drive login and keeps small BASE programs resident.
  // 76 leaves RST 10h alone, corrects F9 rounding and expands the F3 viewer.
  // 77 fixes TED outdent at column one and large Go To line numbers.
  // 78 updates TED document lookup and the matched LIVE trial services.
  // 79 speeds up TED forward search and shrinks Commander.
  // 80 updates TED save and failed search recovery.
  // 81 shortens TED literal matching.
  // 82 logs a drive in only after its whole directory is read.
  // 83 updates TAS with an arena fix, a TBG4 addend fix and a smaller file.
  // 84 runs .MN3 programs from the ROM, retires MRUN.COM and moves HELLO3 to
  // RST 10h and M3DEMO to 4000h.
  // 85 reads and writes card blocks faster.
  // 86 builds CMDR.COM from apps/cmdr, with three fixes for data loss after
  // a failed disk call.
  // 87 runs an .MN3 program by its bare name.
  // 88 takes BASE.COM from apps/basec, with fixes to loading its parts from
  // the card.
  // 89 keeps BASE open when Esc is pressed before its failed load message.
  // 90 takes the 72-page LIVE, which creates projects and opens on the GLCD.
  // 91 takes Commander's mount, .MN3, viewer and display updates and LIVE's
  // general row editing and faster first Editor entry. It was not published.
  // 92 takes BASIC with ON CHANGE, YIELD, KEY and SWAP and more free memory,
  // and goes back to the LIVE of 90 until the newer one lands.
  // 93 reads INPUT in compiled programs as BASE does, with Ctrl-C to stop.
  // 94 gives BASE and BASEC the same errors for malformed statements.
  // 95 warns against inserting lines above a $ operand in LIVE. The card is
  // unchanged.
  // 96 adds a paged HELP command and a startup hint. It was not published.
  // 97 gives TED and BASE the same save and quit keys.
  // 98 explains app help navigation and puts TED save and quit first. It was
  // not published.
  // 99 adds the CMDR, TED and TAS source volumes.
  // 100 adds full-screen TED help and safe prompt input.
  // 101 takes the LIVE that edits, inserts, moves and deletes source rows and
  // saves $ operands correctly.
  // 102 makes the source volumes G2M: the ROM no longer mounts G1M.
  // 103 takes the LIVE whose F10 clears the program's disk error mode, and a
  // ROM that mounts G2M volumes only.
  // 104 labels View as 3Vw on Commander’s 40-column display.
  // 105 gives Commander full-height lists and centred prompts.
  // 110 adds F5 Run and F9 Build in BASE.
  // 109 unifies Commander prompts and confirmation keys.
  // 108 frames Commander prompts and standardises confirmation keys.
  // 107 distinguishes oversized text from low memory in Commander.
  // 106 splits Commander into smaller sources under CMDR.ASM.

  files.push(...sourceFiles(ROOT, REVISION, (name) => files.find((f) => f.name === name).bytes));
  // A file is kept by its name, or on a source volume by the volume's too:
  // two of them hold different files of one name.
  const ref = (f) => `files/${f.volume ? `${f.volume}/` : ""}${f.name}`;
  const component = (label, f) => ({
    id: `${label}-${f.name}`.toLowerCase().replace(/\W/g, "-"),
    name: f.name,
    description: f.description,
    files: [{ name: f.name, url: ref(f), drive: label, bytes: f.bytes.length, sha256: sha(f.bytes) }],
  });
  const recipe = {
    schema: "tecos-file-recipe-v1",
    id: "starter",
    revision: REVISION,
    name: "Tecos starter",
    instruction: "Run LIVE HELLO from A:SYSTEM and watch the LCD. Rebuild older TBG files from source with TAS. LIVE GREET creates a project called GREET. In LIVE, E opens the Editor, where you can change, insert, move and delete lines, and S saves the source. LIVE refuses a line TAS could not build the same way and says why; change that line with TED and rebuild with TAS. Keep a copy of work that matters: this LIVE is a trial. F1 in LIVE opens its help. A: holds SYSTEM, the volume for the first chapters. CD ? lists the volumes; CD NAME puts one on the drive you are on and CD A:NAME on A: (CD A:ASM or CD A:BASIC), and CD A:SYSTEM brings this one back. Every A: volume has the shell, SHELL.COM, which STARTUP.CMD starts and EXIT leaves, TAS, TED, CMDR, LIVE, MON3.SVC, VDP.SVC and GLCD.SVC. The 20 x 4 LCD is the console until STARTUP.CMD loads a display: VDP.SVC where there is a VDP, else GLCD.SVC where there is a GLCD; CON LCD, CON GLCD and CON VDP change it. B: (WORK) is your work disk: type B:, copy an example and its includes there (COPY A:SAMPLE.ASM B:, then COPY A:DIGTONE.INC B:) and build and run it there; programs come from A:. C: and D: are spare drives: CD C:NAME or CD D:NAME puts a volume on one. The CMDR, TED and TAS volumes hold the source of those three programs. Type CD C:CMDR, then C:, to go to one. A:TED CMDR.ASM edits a file, BUILD makes CMDR.COM on that volume, with its debug record CMDR.TBG, and CMDR runs it. A build takes one and a half to two and a quarter minutes. Start the editor there as A:TED: a TED built on the volume and started by its name can't build there, and F9 ends with build did not finish. The copy on A: stays as it was. A power cycle takes the volume off C:, with its files kept. This version needs a new starter card: it refuses cards made from starters 97 to 101, and older cards have no CMDR, TED or TAS volume. At A:SYSTEM>, TAS SAMPLE then SAMPLE builds and runs a first program, and TED SAMPLE.ASM reads it. On ASM, TAS DEMO then DEMO shows the hardware (TED DEMO.ASM to read it), and TAS LIFE then LIFE runs Life in assembly. MON3.SVC loads the MON-3 service, and a .MN3 program then runs from any drive by its name. TAS SNAKE9 SNAKE9.MN3 then SNAKE9 plays Snake9 on the 8x8 matrix, and TAS HELLO3 HELLO3.MN3 then HELLO3 shows the LCD and digits. On BASIC, BASE TIMES opens the editor. F5 runs the listing. F9 saves and builds it and returns to the editor at any source error. Ctrl-Q quits. BASEC TIMES then TIMES builds and runs it from the shell. BASE CAVERNS opens the adventure. Press F5 to play. Keep BASE.COM on the same drive while BASE is running. BASEC CAVERNS then CAVERNS builds and plays the adventure (TYPE CAVERNS.TXT for instructions), and BASEC BOUNCE then BOUNCE a game on the VDP (tap W/A/S/D or the arrow keys, Q to quit; where VDP.SVC is not loaded, type VDP.SVC first). Pending block writes get priority at OS calls and key waits. Acknowledged data stays in RAM for retry if its card write fails. Follow the program’s normal Save workflow and resolve write errors; browser saving is separate. Power off (Power cycle on the page) gives the card's own drives again.",
    profile: "tecos",
    drives: 4,
    volumes: [
      { geometry: "G2M", label: "SYSTEM", mount: "A" },
      { geometry: "G2M", label: "WORK", mount: "B" },
      ...THEMES.slice(1).map(({ label }) => ({ geometry: "G2M", label })),
      ...SOURCE_VOLUMES.map(({ label }) => ({ geometry: "G2M", label })),
    ],
    // One component for each file on each volume, placed by the volume's
    // label: the same bytes, under one URL, on every volume that holds them.
    components: [
      ...THEMES.flatMap(({ label, files: theme }) => [...CORE, ...theme].map((name) => {
        const f = files.find((file) => !file.volume && file.name === name);
        if (!f) throw new Error(`${label}: no card file ${name}`);
        return component(label, f);
      })),
      ...files.filter((f) => f.volume).map((f) => component(f.volume, f)),
    ],
  };
  const placed = new Set(recipe.components.map((c) => c.files[0].url));
  for (const f of files) if (!placed.has(ref(f))) throw new Error(`${f.name} is on no volume`);
  const buffers = new Map(files.map(f => [ref(f), f.bytes]));
  const starter = await buildRecipe(recipe, url => buffers.get(url));
  const figures = romServicesFigures(builds.find(({ profile }) => profile === "tecos").census);
  const manifest = Object.fromEntries(builds.map(({ profile, census: c }) =>
    [profile, { sha256: c.sha256, romUsed: c.rom.used, tpaBytes: c.ram.cards.starter.tpa }]));

  // Every assembly and recipe input has been checked before replacing files.
  rmSync(FILES, { recursive: true, force: true });
  mkdirSync(FILES, { recursive: true });
  for (const { dir, rom, mapBytes, censusBytes, sha256 } of builds) {
    writeFileSync(resolve(DIST, "tecos.rom"), rom);
    writeFileSync(resolve(DIST, "tecos.d8.json"), mapBytes);
    writeFileSync(resolve(DIST, "tecos.census.json"), censusBytes);
    traceRom({ backend: "tas", phase: "media", target: "tecos.rom", root: dir, sha256 });
  }
  for (const { label } of SOURCE_VOLUMES) mkdirSync(resolve(FILES, label));
  for (const [url, bytes] of buffers) writeFileSync(resolve(DIST, url), bytes);
  writeFileSync(resolve(DIST, "DEMO.COM"), demo);
  writeFileSync(resolve(DIST, "MON3.SVC"), mon3);
  writeFileSync(resolve(DIST, "abi.inc"), abi);
  writeFileSync(resolve(DIST, "FONT-NOTICES.txt"), fontNotices);
  writeFileSync(resolve(DIST, "starter.recipe.json"), JSON.stringify(recipe, null, 2) + "\n");
  saveImage(resolve(DIST, "starter.img"), starter);
  // The page runs this card: an older build's page recipe goes.
  rmSync(resolve(DIST, "page.recipe.json"), { force: true });
  writeFileSync(resolve(ROOT, "docs/memory-map.md"), builds.find(({ profile }) => profile === "tecos").mapDocument);
  writeFileSync(figures.path, figures.text);
  writeFileSync(resolve(DIST, "manifest.json"), JSON.stringify(manifest, null, 2) + "\n");
  console.log(`dist: ${builds.length} ROM profiles, ${files.length} card files, starter.img`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
