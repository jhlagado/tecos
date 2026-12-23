// TED's loader on Tecos, in emulation: where a file ends, and where a
// bad byte is.
// Usage: node test/loados.mjs TED.COM...
// Build Tecos first, for build/tecos/tecos.rom. Each
// TED.COM given runs every case on a fresh card; one JSON line per case
// reports what the card and screen show. Exit 1 if a candidate breaks a
// case. An image whose file name contains "baseline" is recorded only.
// A file written as binary is padded with 00h to its last record's end,
// as the Tecos Viewer writes one; a text file ends in ^Z.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { RAMFILL, tedAddrs } from "./tedsym.mjs";

// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 400_000_000;
let LENGTH, TEXCAP; // the text's length and the room for edits, from the image's ted.sym
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

// A 12,593-byte LF text, as in the report, whose last record is part full.
function longText(eol) {
  const lines = [];
  for (let i = 0; lines.join(eol).length < 12_560; i++) lines.push(`line ${String(i).padStart(4, "0")} of the long text`);
  let body = lines.join(eol) + eol;
  if (eol === "\n") body = body.padEnd(12_593 - 1, "x") + "\n";
  return Buffer.from(body, "latin1");
}

let current = null;
const lastScreen = () => current?.screen().filter((l) => l.trim()) ?? [];

/** Writes BODY as NAME, raw (00h padding) or as text (^Z), and starts TED on it. */
function start(ted, name, body, { text = false } = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write(name, body, { text });
  const raw = Buffer.from(volume(image, "A").read(name));
  const m = boot(image, { tms: true, width: 80, matrix: true, ramFill: RAMFILL });
  current = m;
  const mark = m.output.length;
  m.typeMatrix(`ted ${name.toLowerCase()}\r`);
  const status = () => m.screen()[23];
  const error = () => /EDIT error [0-9A-F]{2}[^\r]*/.exec(m.text(mark))?.[0] ?? null;
  m.runUntilChecked(() => m.waitingForInput() && (error() || new RegExp(`TED +${name.replace(".", "\\.")}`).test(status())), LIMIT, "TED's first screen or its error");
  return { m, raw, error: error(), status: status()?.trim(), length: error() ? null : word(m, LENGTH), room: error() ? null : word(m, TEXCAP) };
}


const cases = [];

// 1. An LF file padded with 00h opens, the whole text in.
cases.push({
  id: "lf-nul",
  run(ted) {
    const body = longText("\n");
    const r = start(ted, "LONG.TXT", body);
    return { size: body.length, onCard: r.raw.length, lastByte: r.raw.at(-1), error: r.error, status: r.status, length: r.length, room: r.room };
  },
  expect: (x) => x.size === 12_593 && x.lastByte === 0 && !x.error && x.length === x.size,
});

// 2. A CRLF file padded with 00h opens.
cases.push({
  id: "crlf-nul",
  run(ted) {
    const body = longText("\r\n");
    const r = start(ted, "LONG.TXT", body);
    return { size: body.length, lastByte: r.raw.at(-1), error: r.error, status: r.status, length: r.length };
  },
  expect: (x) => x.size % 128 !== 0 && x.lastByte === 0 && !x.error && x.length === x.size,
});

// 3. A 00h in the text, records before the end, is error 03 at its line
// and column: line 3, column 5.
cases.push({
  id: "mid-nul",
  run(ted) {
    const lines = longText("\n").toString("latin1").split("\n");
    lines[2] = lines[2].slice(0, 4) + "\0" + lines[2].slice(5);
    const r = start(ted, "BAD.TXT", Buffer.from(lines.join("\n"), "latin1"));
    return { error: r.error };
  },
  expect: (x) => x.error === "EDIT error 03 L3 C5",
});

// 4. In the last record, 00h with text after it is still a bad byte.
cases.push({
  id: "last-nul-text",
  run(ted) {
    const r = start(ted, "BAD.TXT", Buffer.from("one\ntwo\nth\0ree\n", "latin1"));
    return { error: r.error };
  },
  expect: (x) => x.error === "EDIT error 03 L3 C3",
});

// 5. 00h to a record's end that is not the last record: the padding rule
// is for the last record only.
cases.push({
  id: "nul-record-then-more",
  run(ted) {
    const first = "a".repeat(99) + "\n";
    const body = Buffer.concat([Buffer.from(first, "latin1"), Buffer.alloc(128 - first.length), Buffer.from("more\n", "latin1")]);
    const r = start(ted, "BAD.TXT", body);
    return { error: r.error };
  },
  expect: (x) => x.error === "EDIT error 03 L2 C1",
});

// 6. A CRLF file with a 00h: the place counts lines by LF.
cases.push({
  id: "crlf-mid-nul",
  run(ted) {
    const r = start(ted, "BAD.TXT", Buffer.from("one\r\ntwo\r\n\0three\r\nfour\r\n", "latin1"));
    return { error: r.error };
  },
  expect: (x) => x.error === "EDIT error 03 L3 C1",
});

// 7. A file ending in ^Z, as text, is unchanged: LF and CRLF.
for (const [id, eol] of [["ctrlz-lf", "\n"], ["ctrlz-crlf", "\r\n"]]) {
  cases.push({
    id,
    run(ted) {
      const body = longText(eol);
      const r = start(ted, "LONG.TXT", body, { text: true });
      const want = body.toString("latin1").replace(/\r?\n/g, "\r\n").length;
      return { lastByte: r.raw.at(-1), error: r.error, length: r.length, want };
    },
    expect: (x) => x.lastByte === 0x1a && !x.error && x.length === x.want,
  });
}

// 8. Text, then ^Z, then 00h to the end: ^Z ends it as before.
cases.push({
  id: "ctrlz-then-nul",
  run(ted) {
    const r = start(ted, "SHORT.TXT", Buffer.from("one\r\ntwo\r\n\x1a", "latin1"));
    return { error: r.error, length: r.length };
  },
  expect: (x) => !x.error && x.length === 10,
});

// 9. The edges, each written as binary: a length is the text TED took,
// an error the place it gave.
const B = (t) => Buffer.from(t, "latin1");
const MAX = ("w".repeat(63) + "\n").repeat(1023) + "w".repeat(63); // 65,535 bytes
const edges = [
  ["boundary-then-nul-record", Buffer.concat([B("x".repeat(127) + "\n"), Buffer.alloc(128)]), { length: 128 }],
  ["exact-256-no-pad", B("y".repeat(127) + "\n" + "z".repeat(127) + "\n"), { length: 256 }],
  ["cr-at-record-end-then-nul-record", Buffer.concat([B("x".repeat(127) + "\r"), Buffer.alloc(128)]), { error: "EDIT error 03 L1 C129" }],
  ["nul-then-ctrlz", B("abc\n\0\x1a"), { error: "EDIT error 03 L2 C1" }],
  ["empty-file", Buffer.alloc(0), { length: 0 }],
  ["one-record-of-nul", Buffer.alloc(128), { length: 0 }],
  ["two-records-of-nul", Buffer.alloc(256), { error: "EDIT error 03 L1 C1" }],
  ["crlf-split-across-records", Buffer.concat([B("x".repeat(127) + "\r"), B("\nend\n")]), { length: 133 }],
  ["tab-counts-one-column", B("\t\tab\x01\n"), { error: "EDIT error 03 L1 C5" }],
  ["line-10001", Buffer.concat([B("\n".repeat(10000)), B("ab\x02\n")]), { error: "EDIT error 03 L10001 C3" }],
  // Past the arena: the text stays in the file and opens whole, up to 65,535
  // bytes; one more record is refused.
  ["past-the-arena-opens-whole", B(("w".repeat(63) + "\n").repeat(1000)), { length: 64000 }],
  ["past-64k-has-no-place", B(("w".repeat(63) + "\n").repeat(1026)), { error: "EDIT error 04" }],
  // The limit itself, and which refusal comes first near it: a bad byte at
  // 65,536 has its place, a good byte there is one too many, and a bad
  // byte after that one is not reached.
  ["exact-65535", B(MAX), { length: 65535 }],
  ["exact-65535-then-ctrlz", B(MAX + "\x1a"), { length: 65535 }],
  ["exact-65536", B(MAX + "w"), { error: "EDIT error 04" }],
  ["bad-at-65536-has-its-place", B(MAX + "\x01"), { error: "EDIT error 03 L1024 C64" }],
  ["bad-after-65536-is-not-reached", B(MAX + "w\x01"), { error: "EDIT error 04" }],
];
for (const [id, body, want] of edges) {
  cases.push({
    id,
    run(ted, path) {
      const r = start(ted, "T.TXT", body);
      return { bytes: body.length, error: r.error, length: r.length };
    },
    expect: (x) => {
      return "error" in want ? x.error === want.error : !x.error && x.length === want.length;
    },
  });
}

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  ({ LENGTH, TEXCAP } = tedAddrs(path));
  const kind = /baseline/i.test(basename(path)) ? "baseline" : "candidate";
  for (const c of cases) {
    let result;
    try {
      result = c.run(ted, path);
    } catch (error) {
      result = { error: String(error.message).split("\n")[0], screen: lastScreen() };
    }
    const ok = !result.screen && c.expect(result);
    if (kind === "candidate" && !ok) failed++;
    console.log(JSON.stringify({ image: basename(path), kind, case: c.id, ok, ...result }));
  }
}
process.exit(failed ? 1 : 0);
