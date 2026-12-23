#!/usr/bin/env node
// Writes the coded text of tas/src/msg.asm from the plain text kept in
// its comments. Each message's text is in quotes in the comment above its
// DB line, wrapped at spaces over as many comment lines as it needs. Codes
// below 32 never occur in a message, so each stands for one of the 32
// strings in PARTS. A part can hold shorter parts. MsgDict holds the parts
// and Msgs the messages, bit 7 on the last byte of each. Every string is
// coded in the fewest bytes its parts allow.
//
// PARTS came from a search over every string the messages repeat. Any 32
// strings give correct messages, so it needs a new search only when the
// texts change enough to matter.
//
//   node tools/msgs.mjs          rewrites tas/src/msg.asm
//   node tools/msgs.mjs --check  exit 1 if it is not as written

import { readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const FILE = resolve(dirname(fileURLToPath(import.meta.url)), "../tas/src/msg.asm");

const PARTS = [
  "expected ", " instruction or ", "directive", "invalid ",
  " out of range", "defined", "not ", "expression",
  "private label ", " global label", " label", "symbol",
  "before ", "include", "e too long", " too deep",
  " failed", "out of ", " too ", "known",
  "read", "PUT.", "re", "te",
  "in", "an", "on", "al",
  "le", "or", "t ", "d ",
];

/** Where each message's text starts and ends: in the comments after
 * Msgs:, from a line that opens with a quote to the line that closes it. */
function spans(lines) {
  const out = [];
  for (let i = lines.indexOf("Msgs:") + 1; i < lines.length; i += 1) {
    if (!lines[i].startsWith('; "')) continue;
    let j = i;
    while (!lines[j].endsWith('"')) {
      j += 1;
      if (j >= lines.length || !lines[j].startsWith("; ")) throw new Error(`msg.asm: a message's quote at line ${i + 1} is not closed`);
    }
    out.push([i, j]);
    i = j;
  }
  return out;
}

/** The messages' text, in order. */
function texts(lines) {
  return spans(lines).map(([i, j]) => lines.slice(i, j + 1).map((l) => l.slice(2)).join(" ").slice(1, -1));
}

/** TEXT in the fewest codes, from the parts shorter than LIMIT. */
function code(text, limit = Infinity) {
  const best = [];
  best[text.length] = { cost: 0 };
  for (let i = text.length - 1; i >= 0; i -= 1) {
    best[i] = { cost: best[i + 1].cost + 1, v: text.charCodeAt(i), next: i + 1 };
    PARTS.forEach((part, v) => {
      const next = i + part.length;
      if (part.length < limit && text.startsWith(part, i) && best[next].cost + 1 < best[i].cost) best[i] = { cost: best[next].cost + 1, v, next };
    });
  }
  const out = [];
  for (let i = 0; i < text.length; i = best[i].next) out.push(best[i].v);
  return out;
}

const hex = (v) => "$" + v.toString(16).toUpperCase().padStart(2, "0");
const plain = (v) => v >= 32 && v < 127 && v !== 34 && v !== 92;

/** DB operands for BYTES: plain characters as strings, codes in hex, and
 * bit 7 on the last. */
function operands(bytes) {
  const parts = [];
  let run = "";
  const last = bytes.length - 1;
  bytes.forEach((v, i) => {
    if (i === last) {
      if (run) parts.push(`"${run}"`);
      run = "";
      parts.push(plain(v) && v !== 39 ? `'${String.fromCharCode(v)}'+$80` : `${hex(v)}+$80`);
    } else if (plain(v)) run += String.fromCharCode(v);
    else {
      if (run) parts.push(`"${run}"`);
      run = "";
      parts.push(hex(v));
    }
  });
  return "  DB " + parts.join(",");
}

/** Part line for code N, with its text beside it when that fits. */
function partLine(n) {
  const line = operands(code(PARTS[n], PARTS[n].length));
  const note = `; ${hex(n)}`;
  const word = `${note}: "${PARTS[n]}"`;
  const at = line.length <= 15 ? 17 : line.length <= 18 ? 20 : line.length + 2;
  if (at + word.length <= 40) return line.padEnd(at) + word;
  return [`; ${hex(n)}: "${PARTS[n]}"`, line].join("\n");
}

export function write(source) {
  const lines = source.split("\n");
  const seqs = texts(lines).map((t) => code(t));
  const ends = new Map(spans(lines).map(([, j], m) => [j, m]));
  const out = [];
  for (let i = 0; i < lines.length; i += 1) {
    out.push(lines[i]);
    if (lines[i] === "MsgDict:") {
      PARTS.forEach((_, n) => out.push(partLine(n)));
      while (i + 1 < lines.length && /^( {2}DB |; \$)/.test(lines[i + 1])) i += 1;
    } else if (ends.has(i)) {
      out.push("", operands(seqs[ends.get(i)]), "");
      while (i + 1 < lines.length && (lines[i + 1] === "" || lines[i + 1].startsWith("  DB "))) i += 1;
    }
  }
  return out.join("\n").replace(/\n+$/, "\n");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const source = readFileSync(FILE, "utf8");
  const done = write(source);
  if (process.argv.includes("--check")) {
    if (done !== source) { console.error("tas/src/msg.asm: its coded text is not its messages': run node tools/msgs.mjs"); process.exit(1); }
    console.log("msg.asm: coded as its messages");
  } else writeFileSync(FILE, done);
}
