#!/usr/bin/env node
// Checks Z80 sources against docs/source-style.md: tabs for alignment, the
// columns, comments ending by column 80, operands of at most 15 characters, a
// header above every routine, the density of comments, the run of uncommented
// lines and the file's size. Exit 1 on any fault.
//
//   node tools/source-check.mjs FILE ...

import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { fileURLToPath } from "node:url";

export const MAXBYTES = 24576;
const COL_MNEMONIC = 8, COL_OPERAND = 16, COL_COMMENT = 32, WIDTH = 80, OPERAND = 15, RUN = 4, DENSITY = 0.4;

/** The display column after text, with stops every 8. */
const advance = (col, text) => {
  for (const c of text) col = c === "\t" ? (col + 8) & ~7 : col + 1;
  return col;
};

/** Splits a line into code and comment at the first ; outside quotes. */
function split(line) {
  let quote = null;
  for (let i = 0; i < line.length; i += 1) {
    const c = line[i];
    if (quote) { if (c === "\\") i += 1; else if (c === quote) quote = null; }
    else if (c === '"' || (c === "'" && !/^AF'/i.test(line.slice(Math.max(0, i - 2), i + 1)))) quote = c;
    else if (c === ";") return [line.slice(0, i), line.slice(i)];
  }
  return [line, ""];
}

/** The faults of one file's text. */
export function check(text, name = "source") {
  const faults = [];
  const fault = (n, what) => faults.push(`${name}:${n}: ${what}`);
  const bytes = Buffer.byteLength(text, "latin1");
  if (bytes > MAXBYTES) fault(0, `${bytes} bytes, more than ${MAXBYTES}`);
  const lines = text.split(/\r?\n/);
  if (lines.at(-1) === "") lines.pop();
  let code = 0, carried = 0, run = 0, above = false, block = false;
  lines.forEach((line, i) => {
    const n = i + 1;
    if (advance(0, line) > WIDTH) fault(n, "past column 80");
    if (/\S[ ]{2,}\S/.test(split(line)[0]) && !/["']/.test(split(line)[0])) fault(n, "a run of spaces");
    if (/\s$/.test(line)) fault(n, "trailing space");
    const [body, comment] = split(line);
    if (!body.trim()) {
      if (comment) {
        const col = advance(0, body);
        if (col !== 0 && col !== COL_COMMENT) fault(n, "a comment line starts at column 1 or 33");
        if (/ /.test(body)) fault(n, "spaces before a comment");
        above = true; block = true;
      } else { above = false; block = false; }
      return;
    }
    if (/^%/.test(body)) { above = false; block = false; return; }
    const m = /^(\S*)(\s*)(\S*)(\s*)(.*?)(\s*)$/.exec(body);
    const [, label, gap1, word, gap2, operand] = m;
    const isLabel = label !== "";
    if (/ /.test(gap1) || / /.test(gap2)) fault(n, "spaces for alignment");
    if (isLabel && !word) {
      // A label on its own line: a routine if code follows, checked below.
      if (!label.startsWith(".") && !block) { const next = lines.slice(i + 1).find((l) => split(l)[0].trim()); if (next && !/^\s+(DB|DW|DS)\b/i.test(next)) fault(n, "a routine has no header"); }
      above = false; block = false;
      return;
    }
    const data = /^(DB|DW|DS|CSTR|PSTR|ISTR)$/i.test(word);
    const equ = /^EQU$/i.test(word);
    if (advance(0, label + gap1) !== COL_MNEMONIC) fault(n, "the mnemonic is not at column 9");
    if (operand && advance(COL_MNEMONIC, word + gap2) !== COL_OPERAND) fault(n, "the operand is not at column 17");
    const text = /^DB$/i.test(word) && /["']/.test(operand);
    if (operand.length > OPERAND && !text) fault(n, `an operand of ${operand.length} characters`);
    if (comment) {
      if (advance(0, body) !== COL_COMMENT) fault(n, "the comment is not at column 33");
      if (/ /.test(body.slice(body.trimEnd().length))) fault(n, "spaces before the comment");
    }
    if (isLabel && !label.startsWith(".") && !data && !equ && !block) fault(n, "a routine has no header");
    code += 1;
    const has = comment !== "" || above;
    if (has) { carried += 1; run = 0; } else { run += 1; if (run > RUN) fault(n, "more than four lines with no comment"); }
    above = false; block = false;
  });
  if (code && carried / code < DENSITY) fault(0, `${Math.round((100 * carried) / code)} percent of code lines commented, under 40`);
  return { faults, code, carried, bytes };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  let bad = 0, total = 0;
  const files = process.argv.slice(2);
  for (const f of files) {
    const r = check(readFileSync(f, "latin1"), basename(f));
    total += r.bytes;
    for (const x of r.faults) { console.log(x); bad += 1; }
  }
  console.log(`${files.length} files, ${total} bytes, ${bad} faults`);
  process.exit(bad ? 1 : 0);
}
