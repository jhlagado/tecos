// TAS source written from what a TBG holds: writeSource() takes the
// statements and comments that toSource() in tbg4.mjs gives, and the image.
import { disassemble, Field } from './z80.mjs';

// ---- Lines, comments and statements.

const nameChar = c => /[A-Za-z0-9_]/.test(c ?? '');

// ---- Expressions, as TAS has them.

const ESCAPE = { 0: 0, n: 10, r: 13, t: 9, "'": 39, '"': 34, '\\': 92 };

function readEscaped(text, at, close) {
  const out = [];
  let i = at;
  while (i < text.length && text[i] !== close) {
    if (text[i] === '\\') {
      const e = text[i + 1];
      if (e === 'x' || e === 'X') { out.push(parseInt(text.slice(i + 2, i + 4), 16)); i += 4; continue; }
      out.push(ESCAPE[e]);
      i += 2;
      continue;
    }
    out.push(text.charCodeAt(i));
    i++;
  }
  if (text[i] !== close) throw new SyntaxError(`unclosed ${close} in ${text}`);
  return { bytes: out, end: i + 1 };
}

function number(run) {
  const u = run.toUpperCase();
  if (u.endsWith('H')) return parseInt(u.slice(0, -1), 16);
  if (/^[01]+B$/.test(u)) return parseInt(u.slice(0, -1), 2);
  if (/^[0-9]+D?$/.test(u)) return parseInt(u, 10);
  throw new SyntaxError(`invalid number ${run}`);
}

function tokenize(text) {
  const out = [];
  let i = 0;
  const value = () => out.length && ['num', 'name', 'loc', ')', 'str'].includes(out[out.length - 1].t);
  while (i < text.length) {
    const c = text[i];
    if (c === ' ' || c === '\t') { i++; continue; }
    if (c === '$') {
      let j = i + 1;
      while (/[0-9A-Fa-f]/.test(text[j] ?? '')) j++;
      if (j > i + 1 && !nameChar(text[j])) { out.push({ t: 'num', v: parseInt(text.slice(i + 1, j), 16), raw: text.slice(i, j) }); i = j; continue; }
      out.push({ t: 'loc' }); i++; continue;
    }
    if (c === '%' && /[01]/.test(text[i + 1] ?? '') && !value()) {
      let j = i + 1;
      while (/[01]/.test(text[j] ?? '')) j++;
      out.push({ t: 'num', v: parseInt(text.slice(i + 1, j), 2), raw: text.slice(i, j) }); i = j; continue;
    }
    if (/[0-9]/.test(c)) {
      let j = i;
      while (nameChar(text[j])) j++;
      out.push({ t: 'num', v: number(text.slice(i, j)), raw: text.slice(i, j) }); i = j; continue;
    }
    if (/[A-Za-z_.]/.test(c)) {
      let j = i + 1;
      while (nameChar(text[j])) j++;
      if (text[j] === "'" && text.slice(i, j).toUpperCase() === 'AF') j++;
      out.push({ t: 'name', n: text.slice(i, j) }); i = j; continue;
    }
    if (c === "'") {
      const { bytes, end } = readEscaped(text, i + 1, "'");
      out.push({ t: 'num', v: bytes[0], raw: text.slice(i, end) }); i = end; continue;
    }
    if (c === '"') {
      const { bytes, end } = readEscaped(text, i + 1, '"');
      out.push({ t: 'str', bytes }); i = end; continue;
    }
    const two = text.slice(i, i + 2);
    if (['<<', '>>', '=='].includes(two)) { out.push({ t: two }); i += 2; continue; }
    if ('+-*/%&|^~()'.includes(c)) { out.push({ t: c }); i++; continue; }
    throw new SyntaxError(`unexpected ${c} in ${text}`);
  }
  return out;
}

const LEVELS = [['|'], ['^'], ['&'], ['<<', '>>'], ['+', '-'], ['*', '/', '%']];

export function parse(text) {
  const toks = tokenize(text);
  let at = 0;
  const peek = () => toks[at]?.t;
  const level = n => {
    if (n === LEVELS.length) return prefix();
    let a = level(n + 1);
    while (LEVELS[n].includes(peek())) { const op = toks[at++].t; a = { t: 'bin', op, a, b: level(n + 1) }; }
    return a;
  };
  const prefix = () => {
    if (['-', '~', '+'].includes(peek())) { const op = toks[at++].t; return { t: 'un', op, a: prefix() }; }
    const tok = toks[at++];
    if (!tok) throw new SyntaxError(`missing value in ${text}`);
    if (tok.t === '(') { const a = level(0); if (toks[at++]?.t !== ')') throw new SyntaxError(`missing ) in ${text}`); return { t: 'par', a }; }
    if (tok.t === 'name' && /^(LOW|HIGH)$/i.test(tok.n) && peek() === '(') {
      at++;
      const a = level(0);
      if (toks[at++]?.t !== ')') throw new SyntaxError(`missing ) in ${text}`);
      return { t: 'fn', f: tok.n.toUpperCase(), a };
    }
    if (tok.t === 'num') return { t: 'num', v: tok.v, raw: tok.raw };
    if (tok.t === 'name') return { t: 'name', n: tok.n };
    if (tok.t === 'loc') return { t: 'loc' };
    throw new SyntaxError(`unexpected ${tok.t} in ${text}`);
  };
  const ast = level(0);
  if (peek() === '==') { at++; return { t: 'bin', op: '==', a: ast, b: level(0) }; }
  if (at !== toks.length) throw new SyntaxError(`unexpected text in ${text}`);
  return ast;
}

// The value, or undefined while a name is undefined.
export function evaluate(ast, lookup, loc) {
  const ev = n => evaluate(n, lookup, loc);
  switch (ast.t) {
    case 'num': return ast.v;
    case 'loc': return loc;
    case 'name': return lookup(ast.n);
    case 'par': return ev(ast.a);
    case 'fn': { const v = ev(ast.a); return v === undefined ? v : ast.f === 'LOW' ? v & 255 : (v >> 8) & 255; }
    case 'un': { const v = ev(ast.a); if (v === undefined) return v; return ast.op === '-' ? -v : ast.op === '~' ? ~v : v; }
    case 'bin': {
      const a = ev(ast.a); const b = ev(ast.b);
      if (a === undefined || b === undefined) return undefined;
      switch (ast.op) {
        case '+': return a + b; case '-': return a - b; case '*': return a * b;
        case '/': return Math.trunc(a / b); case '%': return a % b;
        case '&': return a & b; case '|': return a | b; case '^': return a ^ b;
        case '<<': return a << b; case '>>': return a >> b; case '==': return a === b ? 1 : 0;
      }
    }
  }
  throw new Error(`bad node ${ast.t}`);
}

const namesIn = ast => (ast.t === 'name' ? [ast.n] : ['a', 'b'].flatMap(k => (ast[k] ? namesIn(ast[k]) : [])));
const constant = ast => namesIn(ast).length === 0 && !JSON.stringify(ast).includes('"loc"');

// How a number was written, in a byte: hex with $ or with H, decimal,
// binary with % or with B, or a character; its digits, up to 15; whether
// its letters are small; and a minus before it.
export function styleOf(raw) {
  const neg = raw.startsWith('-');
  const t = neg ? raw.slice(1) : raw;
  const lower = /[a-f]/.test(t.replace(/[hHbB]$/, '')) || /[hb]$/.test(t);
  let m;
  if ((m = t.match(/^\$([0-9A-Fa-f]+)$/))) return { k: '$', d: m[1].length, lower, neg };
  if ((m = t.match(/^([0-9][0-9A-Fa-f]*)[Hh]$/))) return { k: 'h', d: m[1].length, lower, neg };
  if ((m = t.match(/^%([01]+)$/))) return { k: '%', d: m[1].length, neg };
  if ((m = t.match(/^([01]+)[Bb]$/))) return { k: 'b', d: m[1].length, lower, neg };
  if ((m = t.match(/^([0-9]+)$/))) return { k: 'd', d: m[1].length, neg };
  if (t.startsWith("'")) return { k: "'", neg };
  throw new Error(`no style for ${raw}`);
}

// VALUE written as STYLE says.
export function render(value, st) {
  let v = st.neg ? -value : value;
  if (v < 0) v &= 0xffff;
  const pad = (text, d) => text.padStart(d, '0');
  const cased = text => (st.lower ? text.toLowerCase() : text.toUpperCase());
  let text;
  if (st.k === '$') text = `$${cased(pad(v.toString(16), st.d))}`;
  else if (st.k === 'h') text = cased(`${pad(v.toString(16), st.d)}h`);
  else if (st.k === '%') text = `%${pad(v.toString(2), st.d)}`;
  else if (st.k === 'b') text = cased(`${pad(v.toString(2), st.d)}b`);
  else if (st.k === 'd') text = pad(String(v), st.d);
  else text = charText(v);
  return st.neg ? `-${text}` : text;
}

const charText = v => {
  if (v === 39) return "'\\''";
  if (v === 92) return "'\\\\'";
  if (v >= 32 && v < 127) return `'${String.fromCharCode(v)}'`;
  const named = { 0: '0', 10: 'n', 13: 'r', 9: 't' }[v];
  return named ? `'\\${named}'` : `'\\x${v.toString(16).padStart(2, '0')}'`;
};

// How an operand's value is written: a number, with how it was written; a
// name; a name and a constant added; LOW or HIGH of one of those; an
// expression of numbers alone, kept as text; or any other expression.
export function formOf(ast) {
  const names = namesIn(ast);
  if (!names.length) {
    const raw = ast.t === 'num' ? ast.raw : ast.t === 'un' && ast.op === '-' && ast.a.t === 'num' ? `-${ast.a.raw}` : null;
    return raw === null ? { form: 'const' } : { form: 'number', style: styleOf(raw) };
  }
  if (names.length > 1) return { form: 'expr' };
  const linear = n => {
    if (n.t === 'name') return 0;
    if (n.t === 'par') return linear(n.a);
    if (n.t === 'bin' && (n.op === '+' || n.op === '-') && constant(n.b)) {
      const a = linear(n.a);
      return a === undefined ? undefined : a + (n.op === '+' ? 1 : -1) * evaluate(n.b, () => 0, 0);
    }
    if (n.t === 'bin' && n.op === '+' && constant(n.a)) {
      const b = linear(n.b);
      return b === undefined ? undefined : b + evaluate(n.a, () => 0, 0);
    }
    return undefined;
  };
  const top = ast.t === 'fn' ? ast.a : ast;
  const addend = linear(top);
  if (addend === undefined) return { form: 'expr' };
  if (ast.t === 'fn') return { form: ast.f === 'LOW' ? 'low' : 'high', name: names[0], addend };
  return { form: addend ? 'addend' : 'name', name: names[0], addend };
}

const HEX = /^[0-9A-F]+$/;

// ---- The source.

function stringText(bytes) {
  const named = { 0: '\\0', 9: '\\t', 10: '\\n', 13: '\\r', 34: '\\"', 92: '\\\\' };
  return `"${bytes.map(b => named[b] ?? (b >= 32 && b < 127 ? String.fromCharCode(b) : `\\x${b.toString(16).padStart(2, '0')}`)).join('')}"`;
}

const fieldText = f => {
  if (f.kept) return f.text;
  if (f.form === 'name') return f.name;
  const amount = a => (f.hex ? render(a, { k: '$', d: a > 255 ? 4 : 2, lower: f.lowerNumber }) : String(a));
  const plus = a => (a > 0 ? `${f.name}+${amount(a)}` : a < 0 ? `${f.name}-${amount(-a)}` : f.name);
  if (f.form === 'addend') return plus(f.addend);
  if (f.form === 'low' || f.form === 'high') return `${f.lower ? f.form : f.form.toUpperCase()}(${plus(f.addend)})`;
  if (f.form === 'number') return render(f.value, f.style);
  return f.text;
};
const operand = text => {
  const f = formOf(parse(text));
  return f.form === 'number' ? render(evaluate(parse(text), () => 0, 0), f.style) : text;
};

// CODE moved to the statement's columns.
function laidOut(code, s) {
  const m = s.equate ? code.match(/^(\S+) (\S+) (.*)$/) : code.match(/^(\s*\S+:)?\s*(\S+)(?: (.*))?$/);
  if (!m) return code;
  const head = s.equate ? m[1] : (m[1] ?? '');
  let out = head.padEnd(s.layout.op, ' ');
  if (out.length > s.layout.op || (head && out === head)) out = `${head} `;
  out += m[2];
  if (m[3] !== undefined) out = s.layout.arg !== null && s.layout.arg > out.length ? out.padEnd(s.layout.arg, ' ') + m[3] : `${out} ${m[3]}`;
  return out;
}

// A statement in the house style: instructions and directives two blanks
// in, one blank before the operands; a label alone on its line, but for
// data, where it shares the line with the directive at column 10 and the
// operands at 16. A label's own line goes to LABEL.
const HOUSE_DATA = new Set(['DB', 'DW', 'DS', 'CSTR', 'PSTR', 'ISTR']);
function houseCode(s, body, label) {
  if (!s.label) return `  ${body}`;
  const name = `${s.label.name}:`;
  if (!body) return name;
  const [word, ...rest] = body.split(' ');
  if (HOUSE_DATA.has(word.toUpperCase()) && rest.length && name.length < 10) return `${name.padEnd(10)}${word.padEnd(6)}${rest.join(' ')}`;
  label(name);
  return `  ${body}`;
}

// Each statement written from what the stream holds: its kind, length and
// definition, its named fields and its strings, the image's bytes for the
// rest, and the comments where they stood. As one file; with ARCHIVE set,
// comments mark where each file starts and ends, so that splitFiles() can
// give the files back, and TAS reads it as one file all the same.
export function writeSource(source, image, { archive = false, trace = null } = {}) {
  const lines = [];
  const out = { push: (text, by = null) => { lines.push(text); trace?.push(by); } };
  // A comment that goes on a trailing one stands under it.
  let under = 17;
  const comment = c => (c.verbatim !== undefined ? c.verbatim : c.blank ? '' : `${' '.repeat(c.under ? under : c.column)};${c.text}`);
  // In the house style a trailing comment's ; is at column 17, or 20, the
  // first two blanks or more after the code; on a declaration, an equate
  // or a label with data, at 24; else two blanks after.
  const houseAt = code => (/^\S+ +\S/.test(code) ? [24] : [17, 20, 24]).find(c => c >= code.length + 2) ?? code.length + 2;
  const pad = (code, c) => (!c ? code : source.house ? `${code.padEnd(under = houseAt(code))};${c.text}`
    : `${code}${' '.repeat(Math.max(c.gap ?? 1, c.column - code.length))};${c.text}`);
  let line = [];
  let whole = null;
  let head = null;
  const flush = s => {
    if (line.length) out.push(whole !== null ? `${whole}${s?.trailing ? `;${s.trailing.text}` : ''}` : pad(line.join(' \\ '), s?.trailing), head);
    line = [];
    whole = null;
  };
  if (archive) out.push(`;@ROOT ${source.root}`);
  const items = source.order;
  for (const [i, item] of items.entries()) {
    if (item.include) {
      flush();
      for (const c of item.before) out.push(comment(c), c);
      if (archive) out.push(`;@INCLUDE ${item.text}`);
      continue;
    }
    if (item.end) {
      flush();
      for (const c of item.tail) out.push(comment(c), c);
      if (archive) out.push(`;@END ${item.end}${item.newline ? '' : ' -'}${item.crlf ? ' CRLF' : ''}`);
      continue;
    }
    const s = item.statement;
    if (!s.chained) flush();
    for (const c of s.before) out.push(comment(c), c);
    if (!s.chained) { head = s; if (s.verbatim !== undefined) whole = s.verbatim; }
    const bytes = [...image.subarray(s.address - source.origin, s.address - source.origin + s.length)];
    let code;
    const dir = word => (source.lowerDirective ? word.toLowerCase() : word);
    if (s.equate && source.house) code = s.equate.name.length < 10 ? `${s.equate.name.padEnd(10)}EQU   ${operand(s.equate.text)}` : `${s.equate.name} EQU ${operand(s.equate.text)}`;
    else if (s.equate) code = `${s.equate.name} ${dir('EQU')} ${operand(s.equate.text)}`;
    else {
      let body = '';
      if (s.kind === 'code') {
        const names = new Map();
        s.exprs.forEach((f, k) => names.set(f.offset, `\x01${k}\x02`));
        body = disassemble(bytes, { address: s.address, names, tas: true });
        if (source.lowerCode) body = body.toLowerCase();
        body = body.replace(/\x01(\d+)\x02/g, (_, k) => fieldText(s.exprs[k])).replace(/\+([+-])/, '$1');
      } else if (s.kind === 'bytes' || s.kind === 'words') {
        const items = s.items.map(it => {
          if (it.string) return stringText(it.string);
          return fieldText(it);
        });
        body = `${dir(s.kind === 'bytes' ? 'DB' : 'DW')} ${items.join(',')}`;
      } else if (s.kind === 'string') {
        const t = s.mnemonic === 'CSTR' ? bytes.slice(0, -1) : s.mnemonic === 'PSTR' ? bytes.slice(1) : bytes.map((b, j) => (j === bytes.length - 1 ? b & 0x7f : b));
        body = `${dir(s.mnemonic)} ${stringText(t)}`;
      } else if (s.kind === 'gap') body = s.align ? `${dir('ALIGN')} ${operand(s.alignText)}` : `${dir('DS')} ${operand(s.countText)}${s.fillText !== undefined ? `,${operand(s.fillText)}` : ''}`;
      else if (s.kind === 'org') body = `${dir('ORG')} ${operand(s.valueText)}`;
      else if (s.kind === 'end') body = dir('END');
      if (source.house) code = houseCode(s, body, l => out.push(l, s));
      else code = s.label ? `${s.label.name}:${body ? ` ${body}` : ''}` : `  ${body}`;
    }
    if (!s.chained && s.layout) code = laidOut(code, s);
    line.push(s.chained ? code.trim() : code);
    const next = items[i + 1]?.statement;
    if (!next?.chained) flush(s);
  }
  return `${lines.join('\n')}\n`;
}

