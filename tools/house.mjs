#!/usr/bin/env node
// Checks Z80 sources against the house style of docs/tbg4.md, the layout
// TBG version 4 gives back: one way to write each line, so a source read
// back from its TBG is the source. Exit 1 on any fault.
//
//   node tools/house.mjs FILE ...
//
// As a module: check(text, name) gives the faults of one file.

import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { fileURLToPath } from "node:url";

export const MAXBYTES = 24576;
const WIDTH = 40;
const DATA = new Set("DB DW DS CSTR PSTR ISTR".split(" "));
const DIRECTIVES = new Set([...DATA, "ORG", "END", "ALIGN", "EQU"]);
const LOWER = /^[a-z]+$/;

/** A line's code and comment, split at the first ; outside quotes. */
export function split(line) {
  let quote = null;
  for (let i = 0; i < line.length; i += 1) {
    const c = line[i];
    if (quote) { if (c === "\\") i += 1; else if (c === quote) quote = null; }
    else if (c === '"' || (c === "'" && !/af'$/i.test(line.slice(Math.max(0, i - 2), i + 1)))) quote = c;
    else if (c === ";") return { code: line.slice(0, i), at: i };
  }
  return { code: line, at: -1 };
}

/** The column a trailing comment takes after CODE: 16 and 19 count from 0. */
export function commentColumn(code, declaration) {
  const n = code.length;
  if (declaration) return n <= 22 ? 24 : n + 2;
  if (n <= 15) return 17;
  if (n <= 18) return 20;
  return n + 2;
}

/** The blanks of an operand list outside its quotes, less those the style keeps. */
function blanksIn(text) {
  let quote = null, out = "";
  for (let i = 0; i < text.length; i += 1) {
    const c = text[i];
    if (quote) { if (c === "\\") i += 1; else if (c === quote) quote = null; continue; }
    if (c === '"' || (c === "'" && !/af'$/i.test(text.slice(Math.max(0, i - 2), i + 1)))) { quote = c; continue; }
    out += c;
  }
  // Kept: around % and between two words, as in "LOW (x)" or "x % y".
  return / /.test(out.replace(/ % /g, "%").replace(/[A-Za-z0-9_$)] (?=[A-Za-z0-9_$(])/g, "#"));
}

/** The faults of one file's text. */
export function check(text, name = "source") {
  const faults = [];
  const fault = (n, what) => faults.push(`${name}:${n}: ${what}`);
  if (Buffer.byteLength(text, "latin1") > MAXBYTES) fault(0, `more than ${MAXBYTES} bytes`);
  if (/\r/.test(text)) fault(0, "a carriage return: lines end in LF");
  if (text && !text.endsWith("\n")) fault(0, "the last line has no line feed");
  const lines = text.split("\n");
  if (lines.at(-1) === "") lines.pop();
  let under = null;
  lines.forEach((line, i) => {
    const n = i + 1;
    if (/[\x00-\x1f\x7f]/.test(line)) fault(n, "a tab or control byte");
    if (/ $/.test(line)) fault(n, "a blank at the end");
    if (line === "") { if (lines[i - 1] === "") fault(n, "two blank lines"); under = null; return; }
    const { code, at } = split(line);
    const body = code.trimEnd();
    if (at >= 0 && line.length > WIDTH && !body) fault(n, `a comment past column ${WIDTH}`);
    if (at >= 0 && line[at + 1] !== undefined && line[at + 1] !== " ") fault(n, "no blank after ;");
    if (!body) {
      if (at !== 0 && at !== under) fault(n, "a comment line starts at column 1 or under the ; it goes on");
      if (at !== 0) return;
      under = null;
      return;
    }
    if (/^%/.test(line)) {
      const word = /^%([A-Za-z]+)/.exec(line)?.[1] ?? "";
      if (word !== word.toUpperCase()) fault(n, "a % word not in capitals");
      under = null;
      return;
    }
    if (/^ *%/.test(line)) fault(n, "a % line not at column 1");
    let declaration = false;
    const equ = /^(\S+) +EQU +(.*)$/i.exec(body);
    const data = /^(\S+) +(\S+)( +(.*))?$/.exec(body);
    if (/^[^ ;]/.test(body)) {
      if (equ) {
        declaration = true;
        if (!/^\S+ +EQU   \S/.test(body) || body.indexOf("EQU") !== Math.max(10, equ[1].length + 1)) fault(n, "an equate is NAME, EQU at column 11, its value at column 17");
        if (blanksIn(equ[2])) fault(n, "a blank in an operand");
      } else if (/^[^ ]+:$/.test(body)) {
        // A label alone.
      } else if (data && DATA.has(data[2].toUpperCase())) {
        declaration = true;
        if (data[2] !== data[2].toUpperCase()) fault(n, "a directive not in capitals");
        if (body.indexOf(data[2], data[1].length) !== Math.max(10, data[1].length + 1)) fault(n, "a data label's directive at column 11");
        if (data[4] !== undefined && body.length - data[4].length !== Math.max(16, body.indexOf(data[2], data[1].length) + data[2].length + 1)) fault(n, "a data label's operands at column 17");
        if (data[4] && blanksIn(data[4])) fault(n, "a blank in an operand");
      } else fault(n, "a label goes alone with its colon, or beside data");
    } else {
      const m = /^  (\S+)( (.*))?$/.exec(body);
      if (!m) fault(n, "two blanks before the word, one after");
      else {
        const [, word, , operands] = m;
        const up = word.toUpperCase();
        if (DIRECTIVES.has(up) ? word !== up : !LOWER.test(word)) fault(n, DIRECTIVES.has(up) ? "a directive not in capitals" : "an instruction not in small letters");
        if (operands !== undefined && blanksIn(operands)) fault(n, "a blank in an operand");
      }
    }
    if (at >= 0) {
      const want = commentColumn(body, declaration);
      if (at !== want) fault(n, `the ; at column ${at + 1}, not ${want + 1}`);
      under = at;
    } else under = null;
  });
  return faults;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const files = process.argv.slice(2);
  if (!files.length) { console.error("usage: node tools/house.mjs FILE ..."); process.exit(64); }
  const faults = files.flatMap((f) => check(readFileSync(f, "latin1"), basename(f)));
  for (const f of faults) console.error(f);
  if (faults.length) process.exit(1);
  console.log(`${files.length} files in the house style`);
}
