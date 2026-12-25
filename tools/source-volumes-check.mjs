#!/usr/bin/env node
// The source volumes on the card media builds, checked by building on it
// (Origo P3 KG-SRC1). A board with the VDP and the matrix keyboard mounts each
// volume by name, runs BUILD with the card's own TAS and compares the result
// with the program on A:, over whole records. Run npm run media first.
//
//   node tools/source-volumes-check.mjs [ITEM ...] [--before IMAGE] [--workbench DIR]
//
// ITEM is one of the gate's nine items. 8 alone, the default, is the release
// check: each volume's program rebuilt and compared. Item 5 needs --before, a
// starter card built from a commit before the volumes. Items 7 and 9 need
// --workbench, a Workbench whose tec-os holds this build. Each result is one line of JSON; exit 1 if any
// failed. Items 1 to 5 and 8 are split into parts, each a process of its own
// of about 140 MB, three at a time. ITEM:PART, as 8:TED, runs one part here;
// 9:tecos and 9:workbench are the halves of item 9.

import { spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { parseArgs } from "node:util";
import { assemble } from "../apps/tas/tools/tas.mjs";
import { prepareCard } from "../host/card.mjs";
import { ROOT, boot, fnDigit, volume } from "../test/lib/fixtures.mjs";
import { parseContainer } from "./lib/container.mjs";
import { SOURCE_VOLUMES } from "./lib/source-volumes.mjs";

const { values, positionals } = parseArgs({ allowPositionals: true, options: { before: { type: "string" }, workbench: { type: "string" } } });
const VIEWER = { tms: true, matrix: true, glcd: false, width: 40 };
const LABELS = SOURCE_VOLUMES.map((v) => v.label);
const entryOf = (label) => `${SOURCE_VOLUMES.find((v) => v.label === label).entry}.ASM`;
const starter = new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img")));
const fresh = () => starter.slice();
const sha = (b) => createHash("sha256").update(b).digest("hex");
const same = (a, b) => Buffer.from(a).equals(Buffer.from(b));
const latin1 = (b) => Buffer.from(b).toString("latin1");
const textOf = (card, label, name) => latin1(volume(card, label).read(name)).split("\x1a", 1)[0];
/** LABEL's program on its own volume, if there is one, and the one on A:. */
const program = (card, label) => volume(card, label).find(`${label}.COM`) && volume(card, label).read(`${label}.COM`);
const onA = (card, label) => volume(card, "A").read(`${label}.COM`);

let failed = 0;
function report(item, what, ok, more = {}) {
  if (!ok) failed += 1;
  console.log(JSON.stringify({ item, what, ok, ...more }));
}

/** CARD running, with keys typed on the matrix keyboard and its screen read. */
function board(card) {
  const m = boot(card, VIEWER);
  const rows = () => m.screen().filter((l) => l.trim());
  const keys = (input, what, done, cycles = 2_000_000_000) => {
    m.enqueueInput(input, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), cycles, what);
  };
  // LINE typed at the prompt, run to the next one, PROMPT: the seconds it took.
  const line = (text, prompt, cycles = 12_000_000_000) => {
    const from = m.cycles;
    keys(`${text}\r`, text, () => m.ready() && rows().at(-1)?.trimEnd() === prompt, cycles);
    return Math.round((m.cycles - from) / 4e6);
  };
  return { m, rows, keys, line, shows: (t) => rows().some((l) => l.includes(t)) };
}

// Fifty seconds of machine time for CD or a drive change, which take one or two.
const MOVE = 200_000_000;

/** A board with LABEL's volume mounted by name on DRIVE, and at its prompt. */
function mounted(card, label, drive = "C") {
  const b = board(card);
  b.prompt = `${drive}:${label}>`;
  b.line(`cd ${drive}:${label}`, "A:SYSTEM>", MOVE);
  b.line(`${drive}:`, b.prompt, MOVE);
  b.top = b.m.read(6) + 256 * b.m.read(7);
  b.build = () => b.line("build", b.prompt);
  return b;
}

/** Whether LABEL's program on its own volume is A:'s, over whole records, and the hash of the shipped length of it. */
function matches(card, label) {
  const got = program(card, label);
  const shipped = readFileSync(resolve(ROOT, "dist/files", `${label}.COM`));
  return {
    ok: !!got && same(got, onA(card, label)), records: got && got.length / 128, bytes: shipped.length,
    sha256: got && sha(got.subarray(0, shipped.length)), shipped: sha(shipped),
  };
}

/** BUILD on LABEL's volume of CARD on DRIVE, compared with A:'s program. */
function rebuild(item, card, label, drive, what) {
  const b = mounted(card, label, drive);
  const seconds = b.build();
  const { ok, ...figures } = matches(card, label);
  report(item, what, ok && b.m.violations.length === 0, { seconds, bdos: b.top.toString(16), free: volume(card, label).freeBytes(), ...figures, ...(ok ? {} : { screen: b.rows().slice(-6) }) });
}

// One line of each utility that its user can see, and two changes to it.
const CHANGES = {
  CMDR: { file: "TCHELP.ASM", old: `  DB "F1 Help    F2 Renam",'e'+80h`, lines: [`  DB "F1 Keys    F2 Renam",'e'+80h`, `  DB "F1 List    F2 Renam",'e'+80h`], shown: ["F1 Keys", "F1 List"] },
  TED: { file: "DATA.ASM", old: `  DB "^S Save  ^Q Quit",0`, lines: [`  DB "^S Keep  ^Q Quit",0`, `  DB "^S Hold  ^Q Quit",0`], shown: ["^S Keep", "^S Hold"] },
  TAS: { file: "OUT.ASM", old: `TXTOK:    ISTR  " written\\r\\n"`, lines: [`TXTOK:    ISTR  " is made\\r\\n"`, `TXTOK:    ISTR  " is done\\r\\n"`], shown: ["HI.COM is made", "HI.COM is done"] },
};

/** In A:TED, line OLD of FILE replaced by NEXT, saved and left: true if the file is the old one with that line changed. */
function edit(b, card, label, file, old, next) {
  const before = textOf(card, label, file);
  const lines = before.split("\r\n");
  const n = lines.indexOf(old) + 1;
  if (!n) throw new Error(`${label}:${file} has no line ${old}`);
  lines[n - 1] = next;
  const after = lines.join("\r\n");
  const status = (at) => () => b.m.screen()[23].includes(at);
  b.keys(`a:ted ${file.toLowerCase()} ${n}\r`, "TED", status(`L${n} C1`));
  b.keys(`${next}\r`, "the new line", status(`L${n + 1} C`));
  b.keys("\x19", "the old line deleted", () => true); // ^Y
  b.keys("\x13", "the save", () => { try { return textOf(card, label, file) === after; } catch { return false; } }); // ^S
  b.line("\x11", b.prompt); // ^Q
  return textOf(card, label, file) === after;
}

/** What the shipped TAS makes on the host of the sources now on LABEL's volume. */
async function hostBuild(card, label) {
  const dir = mkdtempSync(resolve(tmpdir(), "source-volume-"));
  try {
    for (const { name } of volume(card, label).list()) {
      if (/\.(ASM|INC)$/.test(name)) writeFileSync(resolve(dir, name.toLowerCase()), textOf(card, label, name).replace(/\r\n/g, "\n"), "latin1");
    }
    return (await assemble({ dir, root: entryOf(label).toLowerCase(), out: `${label}.COM` })).bytes;
  } finally {
    rmSync(dir, { force: true, recursive: true });
  }
}

/** LABEL's own program run from its volume: true if it shows TEXT. */
function runs(b, label, text) {
  let seen = false;
  if (label === "TAS") {
    b.line("tas hi", b.prompt);
    return b.shows(text);
  }
  const quit = label === "CMDR" ? () => fnDigit(b.m, 0) : () => b.m.enqueueInput("\x11", "matrix");
  if (label === "CMDR") b.keys("cmdr\r", "Commander", () => b.shows("A:SYSTEM") && !b.rows().at(-1).endsWith(">"));
  else b.keys("ted build.cmd\r", "TED", () => /L1 C1\b/.test(b.m.screen()[23]));
  fnDigit(b.m, 1);
  b.keys("", "the help", () => (seen = b.shows(text)));
  b.keys("\x1b", "the help closed", () => !b.shows(text));
  quit();
  b.keys("", "the prompt", () => b.m.ready() && b.rows().at(-1).trimEnd() === b.prompt);
  return seen;
}

/** LABEL's CHANGES[I] made in A:TED, built and run, and the build checked on the host. */
async function round(item, b, card, label, i) {
  const { file, old, lines, shown } = CHANGES[label];
  const edited = edit(b, card, label, file, i ? lines[i - 1] : old, lines[i]);
  const seconds = b.build();
  const got = program(card, label);
  const want = await hostBuild(card, label);
  const built = !!got && got.length - want.length < 128 && same(got.subarray(0, want.length), want);
  const ran = built && runs(b, label, shown[i]);
  const kept = LABELS.every((l) => same(onA(card, l), onA(starter, l)));
  report(item, `${label} edit ${i + 1}`, edited && built && !same(got, onA(starter, label)) && ran && kept, { edited, seconds, asHost: built, shows: ran && shown[i], aUnchanged: kept });
}

const items = {
  1(part) {
    const [label, drive] = part.split("-");
    rebuild(1, fresh(), label, drive, `${label} on ${drive}:`);
  },
  async 2(label) {
    const card = fresh();
    if (label === "TAS") volume(card, label).write("HI.ASM", Buffer.from("  ORG 100h\r\n  ret\r\n\x1a", "latin1"));
    const b = mounted(card, label);
    for (const i of [0, 1]) await round(2, b, card, label, i);
  },
  3() {
    // A TAS.COM that returns at once. Named without A: it is the one that runs, and builds nothing.
    const broken = () => {
      const card = fresh();
      volume(card, "TAS").write("TAS.COM", Uint8Array.of(0xc9));
      return card;
    };
    rebuild(3, broken(), "TAS", "C", "BUILD beside a broken TAS.COM");
    const card = broken();
    mounted(card, "TAS").line("tas tas tas.com", "C:TAS>");
    report(3, "TAS TAS TAS.COM beside it builds nothing", program(card, "TAS").length === 128);
  },
  4(part) {
    const card = fresh();
    if (part === "changed") {
      const { file, old, lines } = CHANGES.TED;
      volume(card, "TED").write(file, Buffer.from(`${textOf(card, "TED", file).replace(old, lines[0])}\x1a`, "latin1"));
      mounted(card, "TED").build();
      const { ok, ...figures } = matches(card, "TED");
      report(4, "TED with a message changed builds a different file", !ok && program(card, "TED")?.length === onA(card, "TED").length, figures);
      return;
    }
    const old = Uint8Array.from({ length: 1024 }, (_, i) => (i * 7) & 0xff);
    const v = volume(card, part);
    v.write(`${part}.COM`, old);
    v.write(entryOf(part), Buffer.from(`  frob a\r\n${textOf(card, part, entryOf(part))}\x1a`, "latin1"));
    const b = mounted(card, part);
    b.build();
    const error = b.rows().filter((l) => l.startsWith(`${entryOf(part)}:1:`));
    report(4, `${part} with an unknown instruction on line 1`, same(program(card, part), old) && error.length > 0, { error });
  },
  async 5() {
    const before = new Uint8Array(readFileSync(values.before));
    const labels = (card) => parseContainer(card).volumes.map((v) => v.label).join(" ");
    const was = labels(before);
    if (was.split(" ").some((l) => LABELS.includes(l))) throw new Error("--before has a source volume: name an earlier card");
    const aged = (card) => (volume(card, "A").write("TED.COM", Buffer.from("an earlier program\r\n")), card);
    const updated = (card) => same(onA(card, "TED"), onA(starter, "TED"));
    const old = aged(before.slice());
    const got = prepareCard(old, "tms", 40, starter);
    report(5, "a card from before the volumes", got.changed && !got.problem && !got.note && updated(old) && labels(old) === was, { before: sha(before), volumes: labels(old) });

    const card = fresh();
    await round(5, mounted(card, "TED"), card, "TED", 0);
    const kept = latin1(volume(card, "TED").data);
    const after = prepareCard(aged(card), "tms", 40, starter);
    report(5, "a card with TED edited and rebuilt", after.changed && !after.problem && !after.note && updated(card) && latin1(volume(card, "TED").data) === kept, { volumes: labels(card), tedVolumeSame: latin1(volume(card, "TED").data) === kept });
  },
  6() {
    run(6, ROOT, "node", "--test", "test/starter-volumes.test.mjs");
  },
  7() {
    run(7, workbench(), "node", "--test", "test/starter-slow-browser.test.mjs");
  },
  8(label) {
    rebuild(8, fresh(), label, "C", `${label} rebuilt by the card's TAS`);
  },
  9(part) {
    const tests = (names, at) => run(9, ROOT, "node", "--test", `--test-concurrency=${at}`, ...names.map((n) => `test/${n}.test.mjs`));
    if (part !== "workbench") {
      tests(READ, 2);
      tests(WRITE, 1);
    }
    if (part !== "tecos") run(9, workbench(), "npm", "run", "test:strict");
  },
};

// The Tecos tests that read the starter card, its recipe or the card tools,
// and those that build dist/ again, which have it to themselves.
const READ = ["apps-build", "baza-vectors", "capture", "caverns", "caverns-rewrite", "caverns-scenario", "cmdr", "cmdr-info", "cmdr-text", "compact-display", "compact-font", "host-boundaries", "ks40", "lcd-console", "life-asm", "media-source", "shell", "ted", "transient"];
const WRITE = ["coalesce", "host-tools", "starter", "starter-volumes", "tas"];

function workbench() {
  if (!values.workbench) throw new Error("items 7 and 9 need --workbench DIR");
  return resolve(values.workbench);
}

/** A test command in DIR, with STRICT so that a skipped test fails. */
function run(item, dir, command, ...args) {
  const r = spawnSync(command, args, { cwd: dir, stdio: "inherit", env: { ...process.env, STRICT: "1" } });
  report(item, [command, ...args].join(" "), r.status === 0);
}

const PARTS = { 1: LABELS.flatMap((l) => [`${l}-C`, `${l}-D`]), 2: LABELS, 3: ["TAS"], 4: [...LABELS, "changed"], 5: ["refresh"], 8: LABELS };
const HALVES = { 9: ["tecos", "workbench"] }; // Run here, one after the other, when 9 is asked for.

/** ITEM:PART in a process of its own: its results, printed when it ends. */
function apart(part) {
  return new Promise((done) => {
    const child = spawn(process.execPath, [import.meta.filename, part, ...(values.before ? ["--before", resolve(values.before)] : [])], { stdio: ["ignore", "pipe", "inherit"] });
    let out = "";
    child.stdout.on("data", (b) => (out += b));
    child.on("close", (code) => {
      const results = out.split("\n").filter((l) => l.startsWith('{"item"'));
      for (const l of results) console.log(l);
      if (code !== 0 || !results.length) failed += 1;
      done();
    });
  });
}

const asked = positionals.length ? positionals : ["8"];
for (const a of asked) {
  const [item, ...part] = a.split(":");
  if (!Object.hasOwn(items, item)) throw new Error(`no item ${a}`);
  if (part.length && !(PARTS[item] ?? HALVES[item] ?? []).includes(part.join(":"))) throw new Error(`item ${item} has no part ${part.join(":")}`);
  if (item === "5" && !values.before) throw new Error("item 5 needs --before IMAGE, a starter card from before the source volumes");
}
const whole = asked.filter((a) => !a.includes(":"));
const waiting = whole.flatMap((item) => (PARTS[item] ?? []).map((part) => `${item}:${part}`));
await Promise.all(Array.from({ length: 3 }, async () => {
  while (waiting.length) await apart(waiting.shift());
}));
for (const a of [...asked.filter((x) => x.includes(":")), ...whole.filter((item) => !PARTS[item])]) {
  const [item, part] = a.split(":");
  try {
    await items[item](part);
  } catch (e) {
    report(Number(item), part ?? "stopped", false, { error: e.message.slice(0, 600) });
  }
}
process.exitCode = failed ? 1 : 0;
