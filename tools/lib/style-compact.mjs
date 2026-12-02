import { LIMITS, parseLine } from './style.mjs';

const register = /^(?:af'?|bc|de|hl|sp|ix[hl]?|iy[hl]?|[abcdehlir]|nz|z|nc|po|pe|p|m)$/i;
const tokens = /"[^"]*"|'[^']*'|\b[A-Za-z_][\w]*'?(?![\w])/g;

/** Labels naming instructions, including consecutive aliases, not data. */
function codeLabels(parsed) {
  const found = new Set();
  for (let i = 0; i < parsed.length; i++) {
    if (parsed[i].kind !== 'label') continue;
    for (let j = i + 1; j < parsed.length; j++) {
      if (['blank', 'comment', 'label'].includes(parsed[j].kind)) continue;
      if (parsed[j].kind === 'code') found.add(i);
      break;
    }
  }
  return found;
}

/** Only the nearest margin header across one required blank belongs here. */
function headerLines(lines, at) {
  if (lines[at - 1] !== '') return 0;
  let count = 0;
  for (let i = at - 2; i >= 0 && lines[i].startsWith(';'); i--) count++;
  return count;
}

/**
 * The inline comment's column (Origo MD-19): 18, or 21 when the code runs
 * past column 15 and two spaces before 18 can't be had. Code past column 18
 * takes no inline comment.
 */
const inlineCol = (p) => (p.code.trimEnd().length <= 15 ? 18 : 21);

/** Check compact layout. Entry names come from the routine inventory. */
export function checkCompactSource(text, name, entries = [], exceptions = {}) {
  const lines = text.replace(/\r\n/g, '\n').replace(/\n$/, '').split('\n');
  const parsed = lines.map(parseLine);
  const labels = codeLabels(parsed);
  const faults = [];
  const fault = (rule, line, what) => faults.push({ rule, line, what });
  const expected = new Set(entries);
  const used = new Set();
  const wide = exceptions.lines ?? [];
  const longHeaders = { ...exceptions.headers };
  let codeLines = 0, commented = 0, run = 0, longestRun = 0;
  let routines = 0, headless = 0;
  let inlineNote = 0; // the column of the inline note a continuation may follow
  for (const [i, line] of lines.entries()) {
    const p = parsed[i];
    const n = i + 1;
    const isBlock = p.kind === 'comment' && p.commentCol === 1;
    const isContinuation = p.kind === 'comment' && (p.commentCol === 18 || p.commentCol === 21);
    const label = p.label?.replace(/:$/, '');
    if (line.length > 40 && !wide.includes(line)) fault('end', n, 'line exceeds 40 columns');
    if (wide.includes(line)) used.add(line);
    if (p.code.replace(/"[^"]*"|'[^']*'/g, '').includes('\t') || /^\t/.test(line)) fault('spaces', n, 'use spaces outside literals');
    // Names may be in any case (MD-16): camel case labels and Pascal case
    // constants are the style; the assembler takes names in any case.
    if (p.mnemonic?.toUpperCase() === '%INCLUDE' && !/^%include\b/i.test(p.code)) {
      fault('column', n, '%INCLUDE begins at column 1');
    }
    if (isContinuation && inlineNote !== p.commentCol) fault('continuation', n, 'continue an inline note at its column');
    if (p.kind === 'label') {
      if (labels.has(i) && i > 0 && lines[i - 1] !== '') fault('blank', n, 'put a blank line above every code label');
      if (expected.delete(label)) {
        routines++;
        const header = headerLines(lines, i);
        if (!header) {
          headless++;
          fault('header', n, `${label} has no header`);
        }
        if (header > 15 && header !== longHeaders[label]) fault('header-length', n, `${label} has ${header} header lines`);
        if (header === longHeaders[label]) delete longHeaders[label];
      }
    }
    if (isBlock) {
      if (i > 0 && !lines[i - 1].startsWith(';') && lines[i - 1] !== '') fault('block-before', n, 'put a blank line above a margin block');
      if (i + 1 < lines.length && !lines[i + 1].startsWith(';') && lines[i + 1] !== '') fault('block-after', n, 'put a blank line below a margin block');
    }
    if (p.kind === 'code') {
      codeLines++;
      if (p.label) fault('label-line', n, 'give a code label its own line');
      const prefix = p.operand ? `  ${p.mnemonic} ${p.operand}` : `  ${p.mnemonic}`;
      if (p.code.trimEnd() !== prefix) fault('spacing', n, 'put the instruction on its own line with two leading spaces and one operand separator');
      if (p.mnemonic !== p.mnemonic.toLowerCase()) fault('case', n, 'lowercase mnemonic');
      for (const token of p.operand?.match(tokens) ?? []) {
        if (register.test(token) && token !== token.toLowerCase()) fault('case', n, `lowercase ${token}`);
      }
      if (p.comment >= 0) { commented++; run = 0; }
      else { run++; longestRun = Math.max(longestRun, run); }
    }
    if (p.comment >= 0) {
      if (p.kind === 'comment') {
        if (!isBlock && !isContinuation) fault('column', n, 'comment begins at column 1 or 18');
      } else if (p.commentCol !== inlineCol(p) || p.code.length - p.code.trimEnd().length < 2) {
        fault('column', n, 'inline semicolon at column 18, or 21 for code past column 15, two spaces after code');
      }
      if (p.comment + 1 < line.length && line[p.comment + 1] !== ' ') fault('spacing', n, 'space after semicolon');
    }
    if (p.kind === 'comment') run = 0;
    inlineNote = isContinuation ? inlineNote : p.kind !== 'comment' && p.commentCol === inlineCol(p)
      && p.code.length - p.code.trimEnd().length >= 2 ? p.commentCol : 0;
  }
  for (const entry of expected) fault('inventory', 0, `missing routine label ${entry}`);
  for (const line of wide) if (!used.has(line)) fault('exception', 0, `unused line exception: ${line}`);
  for (const label of Object.keys(longHeaders)) fault('exception', 0, `unused header exception: ${label}`);
  const share = codeLines ? commented / codeLines : 1;
  if (share < LIMITS.share) fault('density', 0, `${Math.round(share * 100)} percent of instructions have notes`);
  if (longestRun > LIMITS.run) fault('run', 0, `${longestRun} code lines without a comment`);
  const bytes = Buffer.byteLength(text, 'latin1');
  if (bytes > LIMITS.bytes) fault('size', 0, `${bytes} bytes`);
  if (!/^[A-Z0-9_]{1,8}\.[A-Z]{3}$/i.test(name)) fault('name', 0, `${name} is not an 8.3 name`);
  return { name, lines: lines.length, codeLines, commented, share, routines, headless, longestRun, bytes, faults };
}

/**
 * Names (Origo MD-16), for a source marked as swept: code labels camel case,
 * lowercase first; data labels Pascal case, a capital first and not all
 * capitals; EQU names all capitals. A private label follows the rule of its
 * kind after the dot (MD-22): .loop and .nextRow for code, .Msg for data.
 */
export function checkNames(text) {
  const lines = text.replace(/\r\n/g, '\n').replace(/\n$/, '').split('\n');
  const parsed = lines.map(parseLine);
  const code = codeLabels(parsed);
  const faults = [];
  const fault = (line, what) => faults.push({ rule: 'names', line, what });
  for (const [i, p] of parsed.entries()) {
    const name = p.label?.replace(/:$/, '');
    if (!name) continue;
    const n = i + 1;
    if (name.startsWith('.')) {
      // A private label is named as a public one of its kind: code camel
      // case, lowercase first; data Pascal case.
      const bare = name.slice(1);
      if (p.kind === 'label' && code.has(i)) {
        if (!/^[a-z][A-Za-z0-9]*$/.test(bare)) fault(n, `${name}: a private code label is camel case, lowercase first`);
      } else if (!/^[A-Z]/.test(bare) || (bare.length > 1 && bare === bare.toUpperCase())) {
        fault(n, `${name}: a private data label is Pascal case`);
      }
    } else if (/^EQU$/i.test(p.mnemonic ?? '')) {
      if (name !== name.toUpperCase()) fault(n, `${name}: a constant is in capitals`);
    } else if (p.kind === 'label' && code.has(i)) {
      if (!/^[a-z]/.test(name)) fault(n, `${name}: a code label is camel case, lowercase first`);
    } else if (!/^[A-Z]/.test(name) || (name.length > 1 && name === name.toUpperCase())) {
      fault(n, `${name}: a data label is Pascal case`);
    }
  }
  return faults;
}
