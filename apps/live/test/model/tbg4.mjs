// TBG version 4: the program's source as records, beside its COM. TAS's
// docs/tbg4.md gives the format. readTbg4() reads a file and toSource()
// gives back what writeSource() needs to write the source again.
//
// The file is whole 128-byte records. Each section starts on a record and
// the header, in the last record, lists them. Words are little-endian; a
// place is a byte offset within its section, in three bytes. The layout
// is TAS's: it writes the statements as it reads, comments among them as
// records of their own when asked for, spools the privates, index and
// labels, and writes the globals from memory.
import { render } from './facts.mjs';
import { Field } from './z80.mjs';

export const RECORD = 128;
export const VERSION = 4;

export const Section = Object.freeze({ names: 1, labels: 2, privates: 3, statements: 4, index: 5 });

export const Kind = Object.freeze({
  code: 0, bytes: 1, words: 2, cstr: 3, pstr: 4, istr: 5, ds: 6, align: 7, org: 8, end: 9, equ: 10, label: 11,
  include: 12, fileEnd: 13, comment: 14, trailing: 15, blank: 16, line: 17, more: 18,
});
const KIND_NAME = Object.fromEntries(Object.entries(Kind).map(([k, v]) => [v, k]));

export const Form = Object.freeze({ number: 0, name: 1, addend: 2, low: 3, high: 4, const: 5, expr: 6, string: 7 });
const FORM_NAME = Object.fromEntries(Object.entries(Form).map(([k, v]) => [v, k]));

// The kind byte: the kind in bits 0-4 and two flags.
const KIND_MASK = 0x1f;
const DEFINES = 0x20;

// Name flags.
const N_LABEL = 0x01;
const N_DATA = 0x02;
const N_NEGATIVE = 0x04;

// A reference: a global's number, or with this bit a private's number in its
// scope; with SPELLED a byte of case follows, when it is spelt otherwise
// than the name was first.
const R_PRIVATE = 0x8000;
const R_SPELLED = 0x4000;

// Header flags.
const H_COMMENTS = 0x01;

// A full-line comment's column: the first, the operation's or the trailing
// comments'.
// In a field's form byte: the number added is written in hex.
const F_HEX = 0x80;
// No column given in the header.

const STYLE_KINDS = ['d', '$', '%', "'"];

// ---- Bytes.

class In {
  constructor(b, at = 0, end = b.length) { this.b = b; this.at = at; this.end = end; }
  get more() { return this.at < this.end; }
  byte() {
    if (this.at >= this.end) throw new Error('Truncated TBG record');
    return this.b[this.at++];
  }
  word() { return this.byte() | (this.byte() << 8); }
  place() { return this.word() | (this.byte() << 16); }
  count() { const n = this.byte(); return n < 255 ? n : this.word(); }
  text() {
    const n = this.count();
    if (this.at + n > this.end) throw new Error('Truncated TBG text');
    this.at += n;
    return String.fromCharCode(...this.b.subarray(this.at - n, this.at));
  }
}

const signed16 = v => (v & 0x8000 ? v - 0x10000 : v);

const spell = (name, mask) => [...name].map((c, i) => (mask & (1 << i) ? c.toLowerCase() : c)).join('');

// ---- Numbers as written.

// How a number is written, in a byte: its kind in bits 0-1, decimal, hex,
// binary or a character; a minus in bit 4; and in bit 5, for a number in no
// field, as in EQU, whether it was written wide: more than two hex digits or
// eight binary. Nothing else of how it was written is kept: hex and binary
// are given the digits of their field, or in none two or eight, four or
// sixteen when wide; the case of their letters is the program's; decimal
// has no zeros before.

// The value of a field, from the image as an operand of its kind: a minus
// written before it gives it back negative.
function fieldValue(image, at, field, address, st) {
  let v; let mask = 0xffff;
  if (field === Field.word) v = image[at] | (image[at + 1] << 8);
  else if (field === Field.relative) v = (address + 1 + (image[at] ^ 0x80) - 0x80) & 0xffff;
  else if (field === Field.displacement) return (image[at] ^ 0x80) - 0x80;
  else { v = image[at]; mask = 0xff; }
  return st?.neg && v ? v - (mask + 1) : v;
}

const valueOf16 = (v, st) => (st?.neg && v ? v - 0x10000 : v);

// The field's text, as writeSource() writes it.
function textOf(f) {
  const amount = a => (f.hex ? render(a, { k: '$', d: a > 255 ? 4 : 2, lower: f.lowerNumber }) : String(a));
  const plus = a => (a > 0 ? `${f.name}+${amount(a)}` : a < 0 ? `${f.name}-${amount(-a)}` : f.name);
  if (f.form === 'name') return f.name;
  if (f.form === 'addend') return plus(f.addend);
  if (f.form === 'low' || f.form === 'high') return `${f.lower ? f.form : f.form.toUpperCase()}(${plus(f.addend)})`;
  if (f.form === 'number') return render(f.value, f.style);
  return f.text;
}

const ESCAPES = { 0: 0, n: 10, r: 13, t: 9, "'": 39, '"': 34, '\\': 92 };

// A number token: how it is written, its digits and its value.
function numberOf(s) {
  if (s[0] === "'") {
    const escaped = s[1] === '\\';
    const value = !escaped ? s.charCodeAt(1) : s[2] === 'x' ? parseInt(s.slice(3, 5), 16) : ESCAPES[s[2]];
    return { k: "'", digits: '', suffix: '', escaped, value };
  }
  if (s[0] === '$') return { k: '$', digits: s.slice(1), suffix: '', value: parseInt(s.slice(1), 16) };
  if (s[0] === '%') return { k: '%', digits: s.slice(1), suffix: '', value: parseInt(s.slice(1), 2) };
  const last = s[s.length - 1];
  if (/[Hh]/.test(last)) return { k: 'h', digits: s.slice(0, -1), suffix: last, value: parseInt(s.slice(0, -1), 16) };
  if (/[Bb]/.test(last)) return { k: 'b', digits: s.slice(0, -1), suffix: last, value: parseInt(s.slice(0, -1), 2) };
  return { k: 'd', digits: s, suffix: '', value: parseInt(s, 10) };
}

// How a number token is written: its kind, as one of the four, and the
// minus.
function styleOf(s, neg) {
  const n = numberOf(s);
  const k = n.k === 'h' ? '$' : n.k === 'b' ? '%' : n.k;
  const wide = n.digits.length > (k === '$' ? 2 : k === '%' ? 8 : 99);
  return { style: { k, neg, wide }, value: n.value };
}

function getStyle(inp) {
  const b = inp.byte();
  return { k: STYLE_KINDS[b & 3], neg: Boolean(b & 16), wide: Boolean(b & 32) };
}

// The digits a number of kind K is given in a field of kind FIELD: a byte's
// or a displacement's two hex or eight binary, a word's four or sixteen;
// with no field, by its value.
const WIDTH = { '$': [2, 4], '%': [8, 16] };
const finishStyle = (st, value, field) => {
  const w = WIDTH[st.k];
  if (!w) { st.d = 0; return st; }
  let v = st.neg ? -value : value;
  if (v < 0) v &= 0xffff;
  const wide = field === Field.word || field === Field.relative || (!field && (st.wide || v > 255));
  st.d = w[wide ? 1 : 0];
  return st;
};

// The statements a label shares its line with: data.
const HOUSE_DATA = s => s.kind === 'bytes' || s.kind === 'words' || s.kind === 'string' || (s.kind === 'gap' && !s.align);

// ---- Reading.

export function readTbg4(file) {
  if (file.length < RECORD || file.length % RECORD) throw new Error('A TBG is whole records');
  const head = new In(file, file.length - RECORD);
  const mark = String.fromCharCode(head.byte(), head.byte(), head.byte(), head.byte());
  const version = head.byte();
  if (mark !== 'TDBG' || version !== VERSION) throw new Error('Not a version 4 TBG');
  const flags = head.byte();
  const origin = head.word();
  const end = head.word() || 0x10000;
  const sum = head.word();
  const n = head.byte();
  if (n > 14) throw new Error('Too many TBG sections');
  head.at += 3;
  const sections = new Map();
  for (let i = 0; i < n; i++) {
    const kind = head.byte(); head.byte();
    const first = head.word();
    const length = head.word() + head.word() * 65536;
    if (sections.has(kind) || first * RECORD + length > file.length - RECORD) throw new Error('Invalid TBG section');
    sections.set(kind, { first, length, at: first * RECORD });
  }
  let next = 0;
  for (const { at, length } of [...sections.values()].sort((a, b) => a.at - b.at)) {
    if (!length) continue;
    if (at < next) throw new Error('Overlapping TBG sections');
    next = at + length;
  }
  const section = (kind, stride = 1) => {
    const s = sections.get(kind);
    if (!s || s.length % stride) throw new Error('Invalid TBG section ' + kind);
    return file.subarray(s.at, s.at + s.length);
  };
  const nameList = (b, dot = '') => {
    const out = [];
    for (let at = 0; at + 16 <= b.length; at += 16) {
      const r = b.subarray(at, at + 16);
      const fl = r[10];
      out.push({
        name: dot + spell(String.fromCharCode(...r.subarray(0, 8)).replace(/\0+$/, ''), r[11]),
        value: r[8] | (r[9] << 8), label: Boolean(fl & N_LABEL), data: Boolean(fl & N_DATA), negative: Boolean(fl & N_NEGATIVE),
      });
    }
    return out;
  };
  const labels = [];
  const directory = new In(section(Section.labels, 4));
  while (directory.more) {
    const address = directory.word(), id = directory.word();
    labels.push({ address, number: id & 0x7fff, private: Boolean(id & R_PRIVATE) });
  }
  const index = [];
  const ib = section(Section.index, 16);
  for (let at = 0; at + 16 <= ib.length; at += 16) {
    const r = new In(ib, at);
    index.push({ address: r.word(), statement: r.place(), privateBase: r.word(), ordinal: r.word(), file: r.byte(), labelCount: r.word() });
  }
  const tbg = {
    origin, end, sum, sections, comments: Boolean(flags & H_COMMENTS),
    names: nameList(section(Section.names, 16)), privates: nameList(section(Section.privates, 16), '.'), labels, index,
    statementBytes: section(Section.statements),
  };
  checkDirectory(tbg);
  return tbg;
}

// A name record alone cannot disambiguate aliases at the same address.
// Compare the directory with each definition in statement order.
function checkDirectory({ origin, end, statementBytes, names, privates, labels, index }) {
  let address = origin, ordinal = 0;
  let base = 0, count = 0, checkpoint = 0;
  const seen = new Set();
  for (let at = 0; at < statementBytes.length;) {
    const entry = index[checkpoint];
    if (entry && entry.statement === at) {
      if (entry.labelCount !== count || entry.ordinal !== ordinal) throw new Error('Wrong checkpoint counts');
      checkpoint++;
    }
    const row = readStatement(statementBytes, at);
    at = row.next;
    if (Kind[row.kind] < 12) ordinal++;
    const start = address;
    address += row.length;
    if (row.privateBase !== undefined) base = row.privateBase;
    if (!row.defines || row.kind === 'equ') continue;
    const local = row.defined.private;
    const number = row.defined.number + (local ? base : 0);
    const name = (local ? privates : names)[number];
    const label = labels[count++];
    if (!name?.label || seen.has(name) || !label || label.number !== number ||
        label.private !== local || label.address !== name.value) throw new Error('Invalid label directory');
    // Labels before the initial ORG can have another origin.
    if ((start !== origin || row.length) && label.address !== (start & 65535)) throw new Error('Wrong label address');
    seen.add(name);
  }
  if (address !== end && !(address === 0 && end === 65536)) throw new Error('Wrong image length');
  if (checkpoint !== index.length || (ordinal && index[0]?.ordinal !== 0)) throw new Error('Invalid checkpoint position');
  if (count !== labels.length || count !== names.filter(n => n.label).length + privates.filter(n => n.label).length) {
    throw new Error('Wrong label count');
  }
}

// One record at AT in the statements section.
export function readStatement(b, at) {
  if (at < 0 || at >= b.length) throw new Error('Invalid statement position');
  let len = b[at]; let start = at + 1;
  if (len === 0) { len = b[at + 1] | (b[at + 2] << 8); start = at + 3; }
  if (at + len < start + 2 || at + len > b.length) throw new Error('Invalid statement length');
  const r = new In(b, start, at + len);
  const kb = r.byte();
  const s = { at, next: at + len, kind: KIND_NAME[kb & KIND_MASK], defines: Boolean(kb & DEFINES) };
  s.length = r.count();
  const readRef = () => {
    const w = r.word();
    const out = { number: w & 0x3fff, private: Boolean(w & R_PRIVATE) };
    if (w & R_SPELLED) out.mask = r.byte();
    return out;
  };
  if (s.defines) {
    s.defined = readRef();
    if (!s.defined.private && s.kind !== 'equ') s.privateBase = r.word();
  }
  s.fields = [];
  switch (s.kind) {
    case 'include': s.file = r.byte(); s.name = r.text(); s.path = r.text(); return s;
    case 'fileEnd': s.file = r.byte(); return s;
    case 'comment': s.place = r.byte() & 1; s.text = r.text(); return s;
    case 'blank': return s;
    case 'trailing': case 'line': case 'more': s.text = r.text(); return s;
    case undefined: return s; // a kind not known here: stepped over
    default:
  }
  while (r.more) {
    const f = { offset: r.byte() };
    const fb = r.byte();
    f.form = FORM_NAME[fb & 15];
    f.field = (fb >> 4) & 7;
    if (!f.form) break; // a form not known here: the rest of the record is skipped
    if (f.form === 'number') { f.style = getStyle(r); if (!f.field) f.raw16 = r.word(); }
    else if (f.form === 'const' || f.form === 'expr') f.text = r.text();
    else if (f.form === 'string') f.count = r.count();
    else { f.ref = readRef(); if (f.form !== 'name') { f.addend = signed16(r.word()); f.hex = Boolean(fb & F_HEX); } }
    s.fields.push(f);
  }
  return s;
}

// What writeSource() needs, from the file and the image alone.
export function toSource(tbg, image) {
  if (image.length !== tbg.end - tbg.origin || image.reduce((sum, b) => (sum + b) & 65535, 0) !== tbg.sum) {
    throw new Error('Image and TBG differ');
  }
  const order = [];
  const statements = [];
  const files = [];
  let privateBase = 0;
  let address = tbg.origin;
  let pending = [];
  let head = null; // the statement a trailing comment follows
  let last = null; // where a text that goes on goes
  const b = tbg.statementBytes;
  const nameOf = rf => {
    const name = (rf.private ? tbg.privates[privateBase + rf.number] : tbg.names[rf.number]).name;
    if (rf.mask === undefined) return name;
    return rf.private ? `.${spell(name.slice(1).toUpperCase(), rf.mask)}` : spell(name.toUpperCase(), rf.mask);
  };
  for (let at = 0; at < b.length;) {
    const r = readStatement(b, at);
    at = r.next;
    // A text goes on in the records after it.
    if (r.kind === 'more') { last.add(r.text); continue; }
    if (r.kind === 'comment') { const c = { column: 0, under: r.place === 1, text: r.text }; pending.push(c); last = { add: t => { c.text += t; } }; continue; }
    if (r.kind === 'blank') { pending.push({ blank: true }); continue; }
    if (r.kind === 'line') { const c = { verbatim: r.text }; pending.push(c); last = { add: t => { c.verbatim += t; } }; continue; }
    if (r.kind === 'trailing') {
      const c = { text: r.text };
      head.trailing = c;
      last = { add: t => { c.text += t; } };
      continue;
    }
    if (r.kind === 'include') {
      files[r.file] = r.name;
      const o = { include: r.name, text: `%INCLUDE "${r.path || r.name}"`, before: pending };
      if (r.file) order.push(o);
      pending = [];
      continue;
    }
    if (r.kind === 'fileEnd') {
      order.push({ end: files[r.file], tail: pending, newline: true, crlf: false });
      pending = [];
      continue;
    }
    if (r.kind === undefined) { address += r.length; continue; }
    if (r.privateBase !== undefined) privateBase = r.privateBase;
    const s = { chained: false, before: pending, trailing: null, address, length: r.length, layout: null };
    head = s;
    pending = [];
    const fieldOf = f => {
      const out = { offset: f.offset, form: f.form, text: f.text, field: f.field, lower: false };
      if (f.ref) { out.name = nameOf(f.ref); out.addend = f.addend ?? 0; out.hex = f.hex; out.lowerNumber = false; }
      if (f.form === 'number') {
        out.style = { ...f.style, lower: false };
        out.value = f.field ? fieldValue(image, address - tbg.origin + f.offset, f.field, address + f.offset, f.style) : valueOf16(f.raw16, f.style);
        finishStyle(out.style, out.value, f.field);
      }
      return out;
    };
    const defName = r.defines ? nameOf(r.defined) : null;
    const kind = r.kind;
    if (kind === 'equ') {
      const entry = r.defined.private ? tbg.privates[privateBase + r.defined.number] : tbg.names[r.defined.number];
      s.equate = { name: defName, private: r.defined.private, text: textOf(fieldOf(r.fields[0])), value: entry.value };
      s.kind = 'equate';
    } else {
      if (r.defines) s.label = { name: defName, private: r.defined.private };
      if (kind === 'code') { s.kind = 'code'; s.exprs = r.fields.map(fieldOf); }
      else if (kind === 'bytes' || kind === 'words') {
        s.kind = kind;
        s.mnemonic = kind === 'bytes' ? 'DB' : 'DW';
        s.items = r.fields.map(f => (f.form === 'string'
          ? { string: [...image.subarray(address - tbg.origin + f.offset, address - tbg.origin + f.offset + f.count)], offset: f.offset }
          : fieldOf(f)));
      } else if (kind === 'cstr' || kind === 'pstr' || kind === 'istr') { s.kind = 'string'; s.mnemonic = kind.toUpperCase(); }
      else if (kind === 'ds') {
        s.kind = 'gap'; s.mnemonic = 'DS';
        const t = r.fields.map(f => textOf(fieldOf(f)));
        s.countText = t[0]; s.fillText = t[1];
      } else if (kind === 'align') { s.kind = 'gap'; s.mnemonic = 'ALIGN'; s.align = true; s.alignText = textOf(fieldOf(r.fields[0])); }
      else if (kind === 'org') { s.kind = 'org'; s.mnemonic = 'ORG'; s.valueText = textOf(fieldOf(r.fields[0])); }
      else if (kind === 'end') { s.kind = 'end'; s.mnemonic = 'END'; }
      else s.kind = 'label';
    }
    statements.push(s);
    order.push({ statement: s });
    address += r.length;
  }
  const source = { root: files[0], origin: tbg.origin, order, statements, lowerCode: true, lowerDirective: false, house: true };
  return source;
}
