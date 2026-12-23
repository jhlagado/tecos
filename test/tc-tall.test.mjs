// The tall panel's gate. On a card with 60 files on B:, the LCD, the GLCD
// and the VDP at 32, 40 and 80 columns run the same keys. After each key the
// whole display equals the panel computed from Commander's state: the panel
// the display's height in whole bands of four rows, the volumes or a note on
// the bottom row, nothing past column 19. The VDP at 40 and 80 columns shows
// both panels, each with its own volume. A question and the
// picker show their four rows at the top, Help all of its panel's rows, and
// the panel returns whole when they close, so the partial redraw leaves no stale row. Cycles from a
// key to the next key wait meet the gate's limits on the GLCD and the VDP,
// and on the LCD stay within 1 % of main 4a2ed92's own, built and run here.
// Both stacks stay within their areas.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { platform, root, tecos } from "../tools/platform.mjs";
import { KEY, TC, columns, edSym, enter, inEditor, launch, measure, pane, panel, panelRows, press, rows, tcCard, tcSym, textFile, waiting } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");
const { assembleProgram } = await tecos("tools/lib/assemble.mjs");

const REF = "4a2ed92";
const CLOCK = 4_000_000;

// Main's CMDR.COM, assembled from its sources as tools/build.mjs does.
async function buildAt(commit) {
  const dir = mkdtempSync(resolve(tmpdir(), "cmdr-ref-"));
  try {
    execFileSync("sh", ["-c", `git -C "${root}" archive ${commit} src | tar -x -C "${dir}"`]);
    execFileSync("cp", [resolve(platform, "src/abi.inc"), resolve(dir, "src/abi.inc")]);
    return await assembleProgram(resolve(dir, "src/tc.asm"));
  } finally {
    rmSync(dir, { force: true, recursive: true });
  }
}
const ref = await buildAt(REF);

const name = (i) => `F${String(i).padStart(2, "0")}.TXT`;
const files = Object.fromEntries(Array.from({ length: 60 }, (_, i) => [name(i), textFile(`file ${i}\n`)]));
const card = (tc) => tcCard([
  { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
  { geometry: "G8M", label: "WORK", mount: "B", files },
], tc);

const CONSOLES = [
  ["LCD", {}, (m) => rows(m), 4],
  ["GLCD", { display: "glcd" }, (m) => m.glcdScreen(21, 8), 8],
  ...[32, 40, 80].map((w) => [`VDP ${w}`, { tms: true, width: w }, (m) => m.screen(w, 24), 24]),
];

// The gate's limits, in cycles: Down inside a band, into the next band, a
// Down that scrolls, Page Down, Tab, and Space inside a band.
const LIMIT = {
  GLCD: { Down: 132_000, "Down band": 200_000, "Down scroll": 340_000, PgDn: 340_000, Tab: 700_000, Space: 132_000 },
  VDP: { Down: 82_000, "Down band": 160_000, "Down scroll": 420_000, PgDn: 420_000, Tab: 420_000, Space: 82_000 },
};
const KEYS = ["Down", "Down band", "Down scroll", "PgDn", "Tab", "Space"];

// The keys the figures are timed on, from the first screen: Tab to B:,
// Space twice, Down within the first band, Down into the next on a tall
// panel, Down to the page's last row, Down that scrolls, Page Down, then Tab
// and Tab back. AFTER runs after each key with its label.
function timed(m, page, until, after = () => {}) {
  const fig = {};
  const key = (label, k, mod) => {
    press(m, k, mod, until);
    after(label);
  };
  const time = (label, k, mod) => {
    fig[label] = measure(m, () => press(m, k, mod, until)).cycles;
    after(label);
  };
  key("Tab to B:", KEY.TAB);
  time("Space", KEY.SPACE);
  key("Space again", KEY.SPACE);
  time("Down", KEY.DOWN);
  if (page > 4) time("Down band", KEY.DOWN);
  for (let c = page > 4 ? 4 : 3; c < page - 1; c += 1) key(`Down to row ${c + 1}`, KEY.DOWN);
  time("Down scroll", KEY.DOWN);
  time("PgDn", KEY.DOWN, KEY.CTRL);
  key("Tab to A:", KEY.TAB);
  time("Tab", KEY.TAB);
  return fig;
}

// Main's figures on the LCD, its own symbols telling when it waits.
const refWait = (m) => {
  const s = ref.symbols;
  return (m.pc === s.CONIN || m.pc === s.EDCONIN) && m.read(m.sym("KBLAST")) === 0xff;
};
let lcdRef;
const lcdReference = () => {
  if (lcdRef) return lcdRef;
  const m = boot(card(ref.bytes), { matrix: true });
  enter(m);
  m.runUntil(() => refWait(m), 400_000_000, "main's first key wait");
  lcdRef = timed(m, 4, refWait);
  return lcdRef;
};

const table = [];

for (const [what, opts, screen, lines] of CONSOLES) {
  test(`${what}: every screen is the whole panel, and the keys meet the gate's figures`, () => {
    const m = boot(card(), { matrix: true, ...opts });
    let sp = tcSym("STKTOP"), edSp = edSym("STACK");
    const step = m.step.bind(m);
    const lo = tcSym("IMAGEEND"), olo = edSym("STKLO") - 32, ohi = edSym("STACK");
    m.step = () => {
      const s = m.cpu.cpu.sp;
      if (s >= olo && s <= ohi) edSp = Math.min(edSp, s);
      else if (s >= lo && s < sp) sp = s;
      return step();
    };
    launch(m);
    const height = m.read(tcSym("HEIGHT"));
    assert.equal(height, what === "LCD" ? 4 : lines, "the panel's rows");
    const page = height === 4 ? 4 : height - 2;
    assert.equal(m.read(tcSym("PAGE")), page, "the page");

    // The display equals the panel; with OVER, rows 0 to 3 are not the
    // panel's (a question or the picker) and only the rest is, with the
    // right panel's part of them where two panels show.
    const shot = () => screen(m).map((l) => l.trimEnd());
    const at0 = columns(m)[0], two = columns(m).length === 2;
    assert.equal(two, /VDP [48]0/.test(what), "two panels at 40 and 80 columns");
    const mine = () => pane(m, shot(), 1).slice(height === 4 ? 0 : 1), left = () => pane(m, shot(), 0);
    const check = (label, over = false) => {
      const want = panelRows(m);
      const got = shot();
      for (let r = over ? 4 : 0; r < lines; r += 1) {
        assert.equal(got[r], want[r] ?? "", `${label}: row ${r} ${JSON.stringify(got)}`);
      }
      const clear = (l) => l.slice(0, at0).padEnd(at0) + l.slice(at0 + 20);
      if (over && two) for (let r = 0; r < 4; r += 1) assert.equal(clear(got[r]), clear(want[r]), `${label}: beside row ${r}`);
    };
    const at = (label, top, cursor) => {
      assert.deepEqual(panel(m, 1), { cursor, top }, `${label}: B:'s cursor and top`);
    };
    const key = (label, k, mod) => {
      press(m, k, mod, waiting);
      check(label);
    };
    check("start on A:");

    const fig = timed(m, page, waiting, (label) => check(label));
    at("after the timed keys", 1 + page, 2 * page);
    const s = mine(), gut = height === 4 ? 1 : 2; // the cells before a name
    assert.match(s[0], new RegExp(`^ {${gut}}${name(1 + page)}`), "the first file row after Tab back");
    // On the LCD the volumes cover the fourth row after Tab.
    const last = height === 4 ? 2 : page - 1;
    assert.match(s[last], new RegExp(`^[ >] {${gut - 1}}${name(1 + page + last)}`), "the last file row after Tab back");
    if (height > 4) assert.match(shot()[0], /^ +A:SYSTEM *>B:WORK \(2\)$/, "the volumes on the top row");

    // Page Up and the edges of the list.
    key("PgUp", KEY.UP, KEY.CTRL);
    at("PgUp", 1, page);
    key("Home", KEY.LEFT, KEY.CTRL);
    at("Home", 0, 0);
    key("End", KEY.RIGHT, KEY.CTRL);
    at("End", 60 - page, 59);
    assert.match(mine()[page - 1], height === 4 ? /^>F59\.TXT/ : /^> F59\.TXT/, "the last file on the last file row");
    key("Home again", KEY.LEFT, KEY.CTRL);

    // A Shift range from row 2 across the first band's edge, and back one.
    key("Down", KEY.DOWN);
    key("Down", KEY.DOWN);
    for (let i = 0; i < 3; i += 1) key(`Shift+Down ${i}`, KEY.DOWN, KEY.SHIFT);
    const t = height === 4 ? 2 : 0;
    at("the range", t, 5);
    assert.match(mine()[5 - t], height === 4 ? /^\*F05\.TXT/ : /^>\*F05\.TXT/, "the cursor on a marked file");
    assert.match(mine()[2 - t], height === 4 ? /^\+F02\.TXT/ : /^ \*F02\.TXT/, "the range's first");
    key("Shift+Up", KEY.UP, KEY.SHIFT);
    key("Space on F04", KEY.SPACE);
    key("Escape", KEY.ESC);

    // The cursor in the second band, then a question, the picker and Help
    // over the panel, each closed to the whole panel and a Down after it.
    for (let c = 5; c < Math.min(page, 6); c += 1) key(`Down to ${c + 1}`, KEY.DOWN);
    press(m, KEY.DEL[0], KEY.DEL[1], waiting);
    check("the delete question", true);
    assert.match(left()[0], /^Delete/, "the question");
    press(m, "n", undefined, waiting);
    check("the question answered no");
    key("Down after the question", KEY.DOWN);
    press(m, KEY.DRIVE[0], KEY.DRIVE[1], waiting);
    check("the picker", true);
    press(m, KEY.DOWN, undefined, waiting);
    check("the picker's Down", true);
    key("the picker left", KEY.ESC);
    key("Up after the picker", KEY.UP);
    press(m, KEY.ONE, KEY.FN, waiting); // its rows: tc-help
    press(m, KEY.DOWN, undefined, waiting);
    key("Help left", KEY.ESC);
    key("Down after Help", KEY.DOWN);

    // The editor and the viewer with nothing else on the screen but their
    // message, and the whole panel back after each.
    for (const [label, k] of [["F4", KEY.EDIT], ["F3", KEY.VIEW]]) {
      press(m, k[0], k[1], waiting);
      assert.ok(inEditor(m), `${label}: the editor`);
      assert.match(shot()[0], /^file \d+/, `${label}: the text`);
      // The editor's message is still on row 3 of its four.
      if (height > 4) assert.ok(shot().every((l, r) => l === "" || r === 0 || r === (label === "F4" ? 3 : height - 1)), `${label}: nothing below it`);
      key(`${label} left`, KEY.ESC);
    }

    m.step = step;
    assert.ok(sp >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - sp} of 64 bytes`);
    assert.ok(edSp >= edSym("STKLO"), `the editor's stack: ${edSym("STACK") - edSp} of 96 bytes`);
    const text = (m.read(6) | (m.read(7) << 8)) - tcSym("WSEND");
    if (what === "GLCD") assert.ok(text >= 16_000, `${text} bytes of text on the GLCD`);

    if (what === "LCD") {
      const want = lcdReference();
      for (const k of Object.keys(want)) {
        assert.ok(Math.abs(fig[k] - want[k]) <= want[k] / 100, `the LCD's ${k}: ${fig[k]} against ${REF}'s ${want[k]}`);
      }
    } else {
      const limit = LIMIT[what.slice(0, 4).trim()];
      for (const k of KEYS) assert.ok(fig[k] <= limit[k], `${what}'s ${k}: ${fig[k]} cycles, at most ${limit[k]}`);
    }
    table.push([what, height, fig, text, tcSym("STKTOP") - sp, edSym("STACK") - edSp]);
  });
}

// CMD-3: a picker that lists no volume, its descriptor table unread, still
// leaves the panel paging by its own rows.
for (const [what, opts] of CONSOLES.slice(1, 3)) {
  test(`${what}: the picker with no volume listed restores the panel's page`, () => {
    const m = boot(card(), { matrix: true, ...opts });
    launch(m);
    const page = m.read(tcSym("HEIGHT")) - 2;
    press(m, KEY.TAB, undefined, waiting);
    const sd = m.sd, handle = sd.handleCommand.bind(sd);
    sd.handleCommand = (c) => {
      if (c.cmd !== 17 || c.arg !== 0) return handle(c);
      sd.pendingResponse = [0x40];
      sd.delayBytes = 1;
    };
    press(m, KEY.DRIVE[0], KEY.DRIVE[1], waiting);
    sd.handleCommand = handle;
    assert.equal(m.read(tcSym("SHOWN")) !== 0, true, "a note shown");
    assert.equal(m.read(tcSym("PAGE")), page, "the panel's page");
    press(m, KEY.DOWN, KEY.CTRL, waiting);
    assert.deepEqual(panel(m, 1), { cursor: page, top: page }, "Page Down by the panel's rows");
  });
}

test("CMDR.COM within the gate's size, and the figures", () => {
  const bytes = TC.bytes.length;
  assert.ok(bytes <= 12_276, `CMDR.COM ${bytes} bytes`);
  const cell = (c) => (c === undefined ? "-" : `${c} ${(c / CLOCK * 1000).toFixed(1)}ms`);
  const out = [`CMDR.COM ${bytes} bytes, workspace to ${TC.symbols.WSEND.toString(16)}h`, ["console", "rows", ...KEYS, "text", "stacks"].join(" | ")];
  for (const [what, h, fig, text, sp, ed] of table) out.push([what, h, ...KEYS.map((k) => cell(fig[k])), text, `${sp} ${ed}`].join(" | "));
  if (lcdRef) out.push([`LCD ${REF}`, 4, ...KEYS.map((k) => cell(lcdRef[k]))].join(" | "));
  console.log(out.join("\n"));
});
