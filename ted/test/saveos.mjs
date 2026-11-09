// TED SAVE behaviour on TEC-OS, in emulation.
// Usage: TECOS=/path/to/tec-os node ted/test/saveos.mjs TED.COM...
// TECOS is a TEC-OS checkout with build/tecos/tecos.rom built. Each
// TED.COM given runs the same cases on a fresh card; one JSON line
// per case reports what the card and screen show. Exit 1 if any
// image breaks a case's expectation for its kind. The kind is
// "candidate" unless the path's file name contains "baseline".
// Development evidence only: no gate, pin or qualification.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const TECOS = process.env.TECOS;
if (!TECOS) throw new Error("set TECOS to a built TEC-OS checkout");
const { boot, standardCard, volume } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 400_000_000;
const NOTES = "hello\nsecond line\n";
const EDITED = "hello\nYsecond line\n";

const text = (image, name) => {
  const v = volume(image, "A");
  return v.find(name) ? Buffer.from(v.read(name, { text: true })).toString("latin1") : null;
};
const names = (image) => volume(image, "A").list().map((f) => f.name ?? f).sort();

// Start TED on NAME with BODY already on the card, optionally read-only.
let current = null;
const lastScreen = () => current?.screen().filter((l) => l.trim()) ?? [];

function start(ted, name, body, { readOnly = false } = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write(name, Buffer.from(body, "latin1"), { text: true, readOnly });
  const m = boot(image, { tms: true, width: 80, matrix: true });
  current = m;
  const first = body.split("\n")[0];
  m.typeMatrix(`ted ${name.toLowerCase()}\r`);
  m.runUntilChecked(() => m.waitingForInput() && m.screen()[0] === first, LIMIT, "TED's first screen");
  return { m, image };
}

const status = (m) => m.screen()[23];
const atPrompt = (m) => m.screen().some((l) => l.startsWith("A>"));

// Press ^S, then wait for either TED's input wait with a changed
// status row or the CCP prompt (the program ended).
function save(m, before) {
  m.typeMatrix("\x13");
  m.runUntilChecked(() => m.waitingForInput() && (atPrompt(m) || status(m) !== before), LIMIT, "the save ending");
}

const cases = [];

cases.push({
  id: "rw-save",
  run(ted) {
    const { m, image } = start(ted, "NOTES.TXT", NOTES);
    m.typeMatrix("\x04Y");
    m.runUntilChecked(() => m.waitingForInput() && m.screen()[1] === "Ysecond line", LIMIT, "the edit");
    const before = status(m);
    save(m, before);
    return { status: status(m).trim(), prompt: atPrompt(m), file: text(image, "NOTES.TXT"), names: names(image) };
  },
  expect: {
    candidate: (r) => !r.prompt && /Saved/.test(r.status) && r.file === EDITED && !r.names.some((n) => /\.(\$\$\$|BAK)$/.test(n)),
    baseline: (r) => !r.prompt && /Saved/.test(r.status) && r.file === EDITED,
  },
});

cases.push({
  id: "readonly-save",
  run(ted) {
    const { m, image } = start(ted, "NOTES.TXT", NOTES, { readOnly: true });
    m.typeMatrix("\x04Y");
    m.runUntilChecked(() => m.waitingForInput() && m.screen()[1] === "Ysecond line", LIMIT, "the edit");
    const before = status(m);
    const bdosErr = () => m.screen().some((l) => l.startsWith("Bdos Err"));
    m.typeMatrix("\x13");
    m.runUntilChecked(() => m.waitingForInput() && (atPrompt(m) || bdosErr() || status(m) !== before), LIMIT, "the save ending");
    const r = { status: status(m).trim(), bdosError: bdosErr() ? m.screen().find((l) => l.startsWith("Bdos Err")) : null };
    r.textKept = !atPrompt(m) && !r.bdosError && m.screen()[1] === "Ysecond line";
    if (r.bdosError) {
      // The BDOS waits for a key, then warm boots: TED and its buffer end.
      m.typeMatrix(" ");
      m.runUntilChecked(() => m.waitingForInput() && atPrompt(m), LIMIT, "the prompt after the BDOS error");
    }
    Object.assign(r, { prompt: atPrompt(m), file: text(image, "NOTES.TXT"), names: names(image), temporary: text(image, "NOTES.$$$") });
    return r;
  },
  expect: {
    candidate: (r) => !r.prompt && /Save failed 16/.test(r.status) && r.textKept && r.file === NOTES && !r.names.some((n) => /\.(\$\$\$|BAK)$/.test(n)),
    baseline: () => true,
    recordOnly: "baseline", // the pre-216eed0 ending is the defect
  },
});

// XR-11: saves whose gap straddles a 128-byte record. TED keeps the
// card's CR LF in its buffer. A first line of FILL bytes and then
// 10-byte lines put line K's start, where Z is inserted, at byte
// FILL+2+10(K-1). The span before the gap then ends at that offset
// plus one.
for (const [at, fill, k] of [[127, 15, 12], [128, 16, 12], [129, 17, 12], [200, 8, 20], [256, 14, 25]]) {
  cases.push({
    id: `gap-${at}`,
    run(ted) {
      const lines = ["F".repeat(fill), ...Array.from({ length: 29 }, (_, i) => `line ${String(i).padStart(3, "0")}`)];
      const body = lines.join("\n") + "\n";
      const { m, image } = start(ted, "GAP.TXT", body);
      m.typeMatrix("\x04".repeat(k) + "Z");
      m.runUntilChecked(() => m.waitingForInput() && m.screen().some((l) => l.startsWith("Zline")), LIMIT, "the edit");
      const before = status(m);
      save(m, before);
      const want = lines.map((l, i) => (i === k ? "Z" + l : l)).join("\n") + "\n";
      const insertAt = lines.slice(0, k).reduce((n, l) => n + l.length + 2, 0);
      return { status: status(m).trim(), prompt: atPrompt(m), exact: text(image, "GAP.TXT") === want, insertAt, crlfBytes: want.length + 30 };
    },
    expect: {
      candidate: (r) => !r.prompt && /Saved/.test(r.status) && r.exact && r.insertAt === at,
      baseline: (r) => !r.prompt && /Saved/.test(r.status) && r.exact && r.insertAt === at,
    },
  });
}

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  const kind = /baseline/i.test(basename(path)) ? "baseline" : "candidate";
  for (const c of cases) {
    let result;
    try {
      result = c.run(ted);
    } catch (error) {
      result = { error: String(error.message).split("\n")[0], screen: lastScreen() };
    }
    const ok = c.expect.recordOnly === kind || (!result.error && c.expect[kind](result));
    if (!ok) failed++;
    console.log(JSON.stringify({ image: basename(path), kind, case: c.id, ok, ...result }));
  }
}
process.exit(failed ? 1 : 0);
