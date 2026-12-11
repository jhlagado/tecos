#!/usr/bin/env node
// Writes the coded text of tas/src/msg.asm from the plain text kept in
// its comments. Each message's text is in quotes in the comment above its
// DB line, wrapped at spaces over as many comment lines as it needs. Codes below 32 never occur in a message, so each stands
// for a pair of codes, either of which may be another pair: the pair seen
// most often is taken first, while one is seen three times or more, up to
// 32. MsgPair holds the pairs and Msgs the messages, bit 7 on the last
// byte of each.
//
//   node tools/msgs.mjs          rewrites tas/src/msg.asm
//   node tools/msgs.mjs --check  exit 1 if it is not as written

import { readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const FILE = resolve(dirname(fileURLToPath(import.meta.url)), "../tas/src/msg.asm");
const MAXPAIRS = 32;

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

/** The pairs and each message's codes. */
function code(messages) {
  let seqs = messages.map((m) => [...m].map((c) => c.charCodeAt(0)));
  const pairs = [];
  while (pairs.length < MAXPAIRS) {
    const count = new Map();
    for (const s of seqs) {
      for (let i = 0; i + 1 < s.length; i += 1) {
        const k = s[i] * 4096 + s[i + 1];
        count.set(k, (count.get(k) || 0) + 1);
        if (s[i] === s[i + 1] && s[i + 2] === s[i]) i += 1;
      }
    }
    let best = null;
    let seen = 0;
    for (const [k, c] of count) if (c > seen) { seen = c; best = k; }
    if (seen < 3) break;
    const a = Math.floor(best / 4096);
    const b = best % 4096;
    const t = 1000 + pairs.length;
    pairs.push([a, b]);
    seqs = seqs.map((s) => {
      const o = [];
      for (let i = 0; i < s.length; i += 1) {
        if (i + 1 < s.length && s[i] === a && s[i + 1] === b) { o.push(t); i += 1; } else o.push(s[i]);
      }
      return o;
    });
  }
  const byte = (v) => (v >= 1000 ? v - 1000 : v);
  return { pairs: pairs.map(([a, b]) => [byte(a), byte(b)]), seqs: seqs.map((s) => s.map(byte)) };
}

const hex = (v) => "$" + v.toString(16).toUpperCase().padStart(2, "0");
const plain = (v) => v >= 32 && v < 127 && v !== 34 && v !== 92;

/** DB operands for BYTES: plain characters as strings, codes in hex, and
 * bit 7 on the last when END. */
function operands(bytes, end) {
  const parts = [];
  let run = "";
  const last = bytes.length - 1;
  bytes.forEach((v, i) => {
    if (end && i === last) {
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
  if (run) parts.push(`"${run}"`);
  return "  DB " + parts.join(",");
}

/** The pair a code stands for, spelt out. */
function spell(pairs, v) {
  return v < 32 ? spell(pairs, pairs[v][0]) + spell(pairs, pairs[v][1]) : String.fromCharCode(v);
}

/** Pair line for code N: its two codes, and what it stands for when that fits. */
function pairLine(pairs, n) {
  const line = operands(pairs[n], false);
  let note = `; ${hex(n)}`;
  const word = `${note}: "${spell(pairs, n)}"`;
  if (17 + word.length <= 40) note = word;
  return line.padEnd(17) + note;
}

export function write(source) {
  const lines = source.split("\n");
  const { pairs, seqs } = code(texts(lines));
  const ends = new Map(spans(lines).map(([, j], m) => [j, m]));
  const out = [];
  for (let i = 0; i < lines.length; i += 1) {
    out.push(lines[i]);
    if (lines[i] === "MsgPair:") {
      pairs.forEach((_, n) => out.push(pairLine(pairs, n)));
      while (i + 1 < lines.length && lines[i + 1].startsWith("  DB ")) i += 1;
    } else if (ends.has(i)) {
      out.push("", operands(seqs[ends.get(i)], true), "");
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
