#!/usr/bin/env node
// Gate H2's oracles, on every debug file TAS wrote in H1.
//
// Bytes: rebuild the program from desktop Atom's image and the debug file,
// assemble the text with desktop Atom, and compare the image.
// Text: for every operand of every instruction and data item, compare the
// rebuilt text with the source's, from desktop Atom's listing: a symbol, or
// a symbol plus a constant, by name and addend exactly; a plain literal by
// value, and it must not print as a name; any other expression by value.
//
//   node tools/oracles.mjs [program ...]    writes evidence/t2/oracles.json

import { readFileSync, readdirSync, writeFileSync, existsSync, mkdirSync } from "node:fs";
import { join, resolve } from "node:path";
import { ROOT } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";
import { parseDbg } from "./dbg.mjs";
import { rebuild } from "./rebuild.mjs";

const DBG = resolve(ROOT, "evidence/t1/dbg");
const OUT = resolve(ROOT, "evidence/t2");
mkdirSync(OUT, { recursive: true });
const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "corpus/manifest.json"), "utf8"));
const only = process.argv.slice(2);
export { MANIFEST };

function files(p) {
  if (p.name.startsWith("suite/")) return { [p.entry]: readFileSync(resolve(ROOT, "corpus/suite", p.entry)) };
  const dir = resolve(ROOT, "corpus", p.name);
  return Object.fromEntries(readdirSync(dir).map((n) => [n, readFileSync(join(dir, n))]));
}

/** An image from desktop Atom's COM, or from its HEX with the bytes present. */
function imageOf(p, outputs) {
  if (outputs["OUT.COM"]) return { origin: 0x100, bytes: outputs["OUT.COM"] };
  const mem = new Uint8Array(0x10000);
  const has = new Uint8Array(0x10000);
  let lo = 0xffff;
  let hi = 0;
  for (const line of outputs["OUT.HEX"].toString("latin1").split(/\r?\n/)) {
    if (!line.startsWith(":") || line.slice(7, 9) !== "00") continue;
    const b = Buffer.from(line.slice(1), "hex");
    const a = (b[1] << 8) | b[2];
    for (let i = 0; i < b[0]; i += 1) {
      mem[a + i] = b[4 + i];
      has[a + i] = 1;
      lo = Math.min(lo, a + i);
      hi = Math.max(hi, a + i + 1);
    }
  }
  return { origin: lo, bytes: mem.subarray(lo, hi), present: (a) => has[a] === 1, mem, has };
}

/** Listing statements by address: { address, bytes, source } for lines that emit. */
function listing(text) {
  const out = [];
  for (const line of text.split(/\r?\n/)) {
    if (line === "Symbols:") break;
    const m = /^([0-9A-F]{4})  (.{23})\s+(\S+\.(?:asm|ASM)):(\d+)\s?(.*)$/.exec(line);
    if (!m) continue;
    if (/reserved/.test(m[2])) continue;
    out.push({ address: parseInt(m[1], 16), bytes: m[2].trim(), file: m[3], line: +m[4], source: m[5] });
  }
  return out;
}

const REG = new Set("A B C D E H L I R AF AF' BC DE HL SP IX IY IXH IXL IYH IYL NZ Z NC PO PE P M".split(" "));

/** Split a statement into label, mnemonic and operands; null for none. */
function statement(src) {
  let s = "";
  let q = null;
  for (const ch of src) {
    if (q) { s += ch; if (ch === q) q = null; continue; }
    if (ch === ";") break;
    if (ch === '"' || ch === "'") {
      // An apostrophe after AF is part of AF'.
      if (ch === "'" && /AF$/i.test(s)) { s += ch; continue; }
      q = ch;
    }
    s += ch;
  }
  s = s.trim();
  const lab = /^(\.?[A-Za-z_][A-Za-z0-9_]*):\s*/.exec(s);
  if (lab) s = s.slice(lab[0].length);
  const m = /^([A-Za-z]+)\s*(.*)$/.exec(s);
  if (!m) return null;
  const ops = [];
  let depth = 0;
  let cur = "";
  q = null;
  for (const ch of m[2]) {
    if (q) { cur += ch; if (ch === q) q = null; continue; }
    if (ch === '"' || (ch === "'" && !/AF$/i.test(cur.trim()))) { q = ch; cur += ch; continue; }
    if (ch === "(") depth += 1;
    if (ch === ")") depth -= 1;
    if (ch === "," && depth === 0) { ops.push(cur.trim()); cur = ""; continue; }
    cur += ch;
  }
  if (cur.trim()) ops.push(cur.trim());
  return { mnemonic: m[1].toUpperCase(), operands: ops };
}

/** Value of a literal: $hex, hexH, %binary, decimal, 'c'. null if not one. */
function literal(t) {
  t = t.trim();
  let m;
  if ((m = /^\$([0-9A-F]+)$/i.exec(t))) return parseInt(m[1], 16);
  if ((m = /^([0-9][0-9A-F]*)H$/i.exec(t))) return parseInt(m[1], 16);
  if ((m = /^%([01]+)$/.exec(t))) return parseInt(m[1], 2);
  if ((m = /^([0-9]+)$/.exec(t))) return parseInt(m[1], 10);
  if ((m = /^'(.)'$/.exec(t))) return m[1].charCodeAt(0);
  if ((m = /^-(.+)$/.exec(t)) && literal(m[1]) !== null) return -literal(m[1]);
  return null;
}

/** An operand's shape: inside parentheses or (IX+...), names and addend. */
function shape(t) {
  let body = t.replace(/\s+/g, "");
  if (REG.has(body.toUpperCase()) || /^\((HL|BC|DE|SP|C|IX|IY)\)$/i.test(body) || /^[0-7]$/.test(body) && false) return { kind: "register" };
  let m;
  if ((m = /^\((I[XY])([+-].*)?\)$/i.exec(body))) body = m[2] ? (m[2].startsWith("+") ? m[2].slice(1) : m[2]) : "0";
  else if ((m = /^\((.*)\)$/.exec(body))) body = m[1];
  // Names, with the numeric and character literals taken out first.
  const bare = body.replace(/'.'/g, "#").replace(/\$[0-9A-F]+/gi, "#").replace(/%[01]+/g, "#").replace(/\b[0-9][0-9A-F]*H\b/gi, "#").replace(/\b[0-9]+\b/g, "#");
  const realNames = (bare.match(/\.?[A-Za-z_][A-Za-z0-9_]*/g) ?? []).filter((n) => !REG.has(n.toUpperCase()) && !/^(LOW|HIGH)$/i.test(n));
  const simple = /^(\.?[A-Za-z_][A-Za-z0-9_]*)(([+-])(.+))?$/.exec(body);
  if (simple && realNames.length === 1 && !REG.has(simple[1].toUpperCase())) {
    const add = simple[2] ? literal(simple[4]) : 0;
    if (add !== null) return { kind: "symbol", name: simple[1].toUpperCase(), addend: simple[3] === "-" ? -add : add };
  }
  if (realNames.length === 0) {
    const v = literal(body);
    if (v !== null) return { kind: "literal", value: v };
    return { kind: "expression" };
  }
  return { kind: "expression" };
}

/** Compare one source operand with its rebuilt text; null when they agree. */
function compareOperand(src, reb, op) {
  const s = shape(src);
  const r = shape(reb);
  if (s.kind === "symbol") {
    if (r.kind !== "symbol") return `${src} printed as ${reb}`;
    if (r.name !== s.name || r.addend !== s.addend) return `${src} printed as ${reb}`;
    return null;
  }
  if (s.kind === "literal") {
    if (r.kind === "symbol") return `literal ${src} printed as ${reb}`;
    if (op && Number.isNaN(op.value)) {
      const mask = op.kind === "imm16" ? 0xffff : 0xff;
      return r.kind === "literal" && ((r.value ^ s.value) & mask) === 0 ? null : `${src} printed as ${reb}`;
    }
    if (op && op.kind) {
      const mask = op.kind === "imm16" || op.kind === "addr" || op.kind === "rel" ? 0xffff : 0xff;
      if (op.kind === "disp") return (op.value === s.value || ((op.value - s.value) & 0xff) === 0) ? null : `${src} printed as ${reb}`;
      if (((s.value ^ op.value) & mask) !== 0 && op.kind !== "rst") return `${src} printed as ${reb}`;
    }
    return null;
  }
  return null; // An expression: shown by value, and the bytes say the value is right.
}

const ALU1 = new Set(["SUB", "AND", "XOR", "OR", "CP"]);

export function textOracle(lst, lines) {
  const rebuiltAt = new Map();
  const itemAt = new Map();
  for (const l of lines) {
    if (l.kind === "code") rebuiltAt.set(l.address, l);
    if ((l.kind === "bytes" || l.kind === "words") && l.operands) for (const o of l.operands) if (o.address !== undefined) itemAt.set(o.address, o);
  }
  const res = { operands: 0, symbol: 0, literal: 0, expression: 0, register: 0, failures: [] };
  for (const st of lst) {
    const s = statement(st.source);
    if (!s) continue;
    if (["DS", "ORG", "EQU", "ALIGN", "CSTR", "PSTR", "ISTR", "INCBIN"].includes(s.mnemonic)) continue;
    if (s.mnemonic === "DB" || s.mnemonic === "DW") {
      let a = st.address;
      const width = s.mnemonic === "DW" ? 2 : 1;
      for (const item of s.operands) {
        if (/^".*"$/.test(item)) {
          a += JSON.parse(item.replace(/\\x([0-9A-Fa-f]{2})/g, "\\u00$1").replace(/\\'/g, "'")).length;
          continue;
        }
        const r = itemAt.get(a);
        res.operands += 1;
        const k = shape(item).kind;
        res[k] += 1;
        if (r) {
          const f = compareOperand(item, r.text, { kind: width === 2 ? "imm16" : "imm8", value: Number.NaN });
          if (f) res.failures.push({ address: a, source: st.source.trim(), problem: f });
        } else if (k === "symbol") res.failures.push({ address: a, source: st.source.trim(), problem: `${item}: no rebuilt item` });
        a += width;
      }
      continue;
    }
    const r = rebuiltAt.get(st.address);
    if (!r) {
      res.failures.push({ address: st.address, source: st.source.trim(), problem: "no rebuilt instruction here" });
      continue;
    }
    let src = s.operands;
    let reb = r.operands;
    if (src.length === reb.length + 1 && ALU1.has(r.mnemonic) && /^A$/i.test(src[0])) src = src.slice(1);
    if (reb.length === src.length + 1 && /^A$/i.test(reb[0].text)) reb = reb.slice(1);
    if (src.length !== reb.length) continue; // a pseudo-instruction such as LD HL,DE
    src.forEach((t, i) => {
      res.operands += 1;
      const k = shape(t).kind;
      res[k] += 1;
      const f = compareOperand(t, reb[i].text, reb[i].op);
      if (f) res.failures.push({ address: st.address, source: st.source.trim(), problem: f });
    });
  }
  return res;
}

/** Atom reads parts of at most 65,535 bytes: split long text at line ends. */
function split(text) {
  if (text.length < 60000) return { "REBUILT.ASM": Buffer.from(text) };
  const files = {};
  const root = [];
  let rest = text;
  for (let k = 0; rest.length; k += 1) {
    let cut = rest.length < 60000 ? rest.length : rest.lastIndexOf("\n", 60000) + 1;
    files[`R${k}.ASM`] = Buffer.from(rest.slice(0, cut));
    root.push(`%INCLUDE "R${k}.ASM"`);
    rest = rest.slice(cut);
  }
  files["REBUILT.ASM"] = Buffer.from(root.join("\n") + "\n");
  return files;
}

/**
 * Both oracles on one corpus program. dbgBytes is its debug file; image,
 * when given, replaces desktop Atom's image as the one the reassembly must
 * equal.
 */
export function runProgram(p, dbgBytes, { image: imageOverride } = {}) {
  const dbg = parseDbg(dbgBytes);
  const src = files(p);
  const kind = p.outputs.COM ? "COM" : "HEX";
  const desk = desktopAtom(src, p.entry, ["OUT.LST", `OUT.${kind}`], { target: p.target, defines: p.defines });
  const image = imageOf(p, desk.outputs);
  const { text, lines, stats } = rebuild(image, dbg, { mode: "reassemble" });
  const against = imageOverride ?? image;
  const again = desktopAtom(split(text), "REBUILT.ASM", [`R.${kind}`]);
  let bytes = { same: false, why: again.ok ? "" : again.stderr.trim().split("\n")[0] };
  if (again.ok) {
    if (kind === "COM") {
      const a = again.outputs["R.COM"];
      const b = against.bytes;
      let at = -1;
      for (let i = 0; i < Math.max(a.length, b.length); i += 1) if (a[i] !== b[i]) { at = i; break; }
      bytes = at < 0 ? { same: true } : { same: false, why: `first difference at ${(0x100 + at).toString(16)}: ${a.length} bytes against ${b.length}` };
    } else {
      const r = imageOf(p, { "OUT.HEX": again.outputs["R.HEX"] });
      let at = -1;
      for (let a = 0; a < 0x10000; a += 1) if (against.has[a] !== r.has[a] || (against.has[a] && against.mem[a] !== r.mem[a])) { at = a; break; }
      bytes = at < 0 ? { same: true } : { same: false, why: `first difference at ${at.toString(16)}` };
    }
  }
  const t = textOracle(listing(desk.outputs["OUT.LST"].toString("latin1")), lines);
  return { bytes, text: t, rebuilt: text, stats, image };
}

if (process.argv[1] && process.argv[1].endsWith("oracles.mjs")) {
const rows = [];
let failing = 0;
for (const p of MANIFEST.programs) {
  if (only.length && !only.includes(p.name)) continue;
  const key = p.name.replace("/", "-");
  const path = resolve(DBG, `${key}.DBG`);
  if (!existsSync(path)) continue;
  const { bytes, text: t, rebuilt: text, stats } = runProgram(p, readFileSync(path));
  const ok = bytes.same && t.failures.length === 0;
  if (!ok) failing += 1;
  writeFileSync(resolve(OUT, `${key}.rebuilt.asm`), text);
  rows.push({ program: p.name, bytes, text: { operands: t.operands, symbolic: t.symbol, registers: t.register, literal: t.literal, expression: t.expression, failures: t.failures.length, first: t.failures.slice(0, 12) }, stats });
  console.log(`${ok ? "ok  " : "FAIL"} ${p.name}: bytes ${bytes.same ? "same" : "DIFFER " + bytes.why}; text ${t.operands} operands (${t.symbol} symbolic, ${t.register} registers, ${t.literal} literal, ${t.expression} expressions), ${t.failures.length} failing${t.failures.length ? "\n     " + t.failures.slice(0, 5).map((f) => `${f.address.toString(16)} ${f.source}: ${f.problem}`).join("\n     ") : ""}`);
}
const file = resolve(OUT, only.length ? `oracles-${only.join("-").replace(/\//g, "_")}.json` : "oracles.json");
writeFileSync(file, JSON.stringify({ what: "the byte and text oracles on every corpus debug file", rows, failing }, null, 1) + "\n");
console.log(`${rows.length} programs, ${failing} failing`);
process.exit(failing ? 1 : 0);
}
