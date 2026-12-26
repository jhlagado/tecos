// SHELL.COM's COPY, moved from the CCP: to a drive alone, never onto
// itself, and as COPY.COM in every other case. Each run boots with SHELL.COM
// holding the prompt, from a fresh card: SYSTEM on A:, WORK on B: as on the
// starter card, ARCHIVE on C:, read-only. The logged drive is written behind
// and the others coalesce. ^C warm boots, so every line reaches the card,
// before the card is read. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createContainer } from "../tools/lib/container.mjs";
import { boot, volume } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";

const pattern = (n, seed) => Uint8Array.from({ length: n }, (_, i) => (i * 7 + seed * 31 + (i >> 7)) & 0xff);

/** LINE's output: the lines after its own, without the next prompt. */
function run(m, line) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  const prompt = /\r\n\d*[A-P](:\S*)?>$/;
  m.runUntil(() => m.waitingForInput(), 4_000_000_000, line);
  if (!prompt.test(m.text(m.mark))) {
    m.type("\r"); // a BDOS error waits for a key before its warm boot
    m.runUntil(() => m.waitingForInput() && prompt.test(m.text(m.mark)), 400_000_000, `${line} after the error`);
  }
  const lines = m.text(m.mark).replace(/\r\n\d*[A-P](:\S*)?>$/, "").split(/\r*\n/);
  const at = lines.findIndex((l) => l.endsWith(line.replace(/\x03/g, "")));
  return lines.slice(at + 1).join("\n").trim();
}

/** On a fresh card: the SETUP lines, then LINE, then ^C. */

const read = (image, d, n, user = 0) => Buffer.from(volume(image, d).read(n, { user }));

test("SH11 on a write error COPY closes the destination: the records that fit are in it, their blocks in its entry (KE-179)", () => {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "DATA", mount: "C" },
  ]);
  const c = volume(image, "C");
  c.write("FILL.DAT", pattern(c.freeBytes() - 4096, 5));
  const room = c.freeBytes();
  volume(image, "A").write("BIG.DAT", pattern(room + 4096, 6));
  const m = boot(withTransient(image));
  assert.equal(run(m, "COPY BIG.DAT C:DST.DAT"), "WRITE ERROR");
  run(m, "\x03");
  assert.deepEqual(m.violations, []);
  assert.deepEqual(read(image, "C", "DST.DAT"), read(image, "A", "BIG.DAT").subarray(0, room), "the records written, closed");
  assert.equal(volume(image, "C").freeBytes(), 0, "every block in a directory entry");
});
