// TED opened at a line, on Tecos, in emulation: each case's first screen
// against a reference TED's.
// Usage: node test/placeos.mjs REF.COM TED.COM...
// The first image is the reference. Cases: a line whose LF is the last
// byte of a record, a line after a CR that ends a record with its LF
// opening the next, CRLF lines, the last line of a file with no final LF,
// the empty line after a final LF, a line past the end, line 1, and a
// line far down a 64 KB file. One JSON line per image and case; exit 1 if
// a later image's screen differs from the reference's.

import { readFileSync } from "node:fs";
import { RAMFILL } from "./tedsym.mjs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const rec = (n, end) => "r".repeat(n - end.length) + end; // N bytes ending in END
// Lines 1..3 fill record 0 exactly, so line 4 starts at 128.
const lfAtRecordEnd = rec(40, "\n") + rec(40, "\n") + rec(48, "\n") + "fourth\nfifth\n";
// Record 0 ends in CR; its LF is the first byte of record 1.
const crAtRecordEnd = rec(64, "\n") + rec(64, "\r") + "\nthird line\r\nfourth\r\n";
const crlf = Array.from({ length: 60 }, (_, i) => `crlf line ${i + 1}\r\n`).join("");
const noFinal = "one\ntwo\nthree\nlast without end";
const finalLf = "one\ntwo\nthree\n";
const big = Array.from({ length: 1333 }, (_, i) => `line ${String(i).padStart(5, "0")} of a long file, words to fill it out\n`).join("");

const cases = [
  ["lf-at-record-end", lfAtRecordEnd, [4, 5]],
  ["cr-at-record-end", crAtRecordEnd, [2, 3, 4]],
  ["crlf", crlf, [30, 60]],
  ["no-final-lf-last-line", noFinal, [4]],
  ["empty-line-after-final-lf", finalLf, [4]],
  ["past-the-end", finalLf, [9, 65535]],
  ["line-1", big, [1]],
  ["far-down", big, [700, 1333]],
];

function first(ted, body, lineNo) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("T.TXT", Buffer.from(body, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true, ramFill: RAMFILL });
  m.runUntil(() => m.ready?.() !== false && m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  m.enqueueInput(`ted t.txt ${lineNo}\r`, "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && /TED +T\.TXT/.test(m.screen()[23])), LIMIT, `open at ${lineNo}`);
  return m.screen().map((l) => l.trimEnd()).join("\n");
}

const reference = new Map();
let bad = 0;
for (const [n, path] of process.argv.slice(2).entries()) {
  const ted = new Uint8Array(readFileSync(path));
  for (const [id, body, lines] of cases) {
    for (const lineNo of lines) {
      const key = `${id}@${lineNo}`;
      const r = { image: basename(path), case: key };
      try {
        const shot = first(ted, body, lineNo);
        r.status = shot.split("\n")[23].trim();
        if (n === 0) reference.set(key, shot);
        else {
          r.same = shot === reference.get(key);
          if (!r.same) bad++;
        }
      } catch (e) {
        r.error = String(e.message).split("\n")[0];
        if (n > 0) bad++;
      }
      console.log(JSON.stringify(r));
    }
  }
}
process.exit(bad ? 1 : 0);
