// Prospective compact text checker. SOURCE ONLY; independent review/run required.
// CLI: node tools/fmtcheck.mjs tools/fmtdata/source.dat
import {lstatSync, readFileSync, realpathSync} from 'node:fs';
import {dirname, isAbsolute, posix, resolve, sep} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';

const OPS = new Set(('adc add and bit call ccf cp cpd cpdr cpi cpir cpl daa dec di djnz ei ex exx halt im in inc ind indr ini inir jp jr ld ldd lddr ldi ldir neg nop or otdr otir out outd outi pop push res ret reti retn rl rla rlc rlca rld rr rra rrc rrca rrd rst sbc scf set sla sll sra srl sub xor').split(' '));
const DIRECTIVES = new Set('org equ db dw ds defb defw defs defm cstr pstr istr incbin end align'.split(' '));
const REGS = new Set("a f b c d e h l af af' bc de hl sp ix iy ixh ixl iyh iyl i r nz z nc po pe p m".split(' '));
const ID = '[A-Za-z_.$?@][A-Za-z0-9_.$?@]*';
const SHORT = /^[a-z0-9_]{1,8}\.[a-z0-9_]{1,3}$/;
const RULES = new Set(['width', 'inline-column', 'prose-boundary', 'long-equ']);
const DATA = new Set('equ db dw ds defb defw defs defm cstr pstr istr'.split(' '));
const lineHash = text => createHash('sha256').update(Buffer.from(text + '\n', 'latin1')).digest('hex');
export const MAXBYTES = 24576;

// Latin1 gives physical byte columns. Literal semicolons remain literal tokens.
export function scan(line) {
  const tokens = [];
  let i = 0;
  while (i < line.length) {
    if (line[i] === ' ') { i++; continue; }
    if (line[i] === ';') return {tokens, body: line.slice(0, i), comment: i};
    const start = i;
    if (line[i] === '"' || line[i] === "'") {
      const quote = line[i++]; let closed = false;
      while (i < line.length) {
        if (line[i] === '\\') { i += 2; continue; }
        if (line[i++] === quote) {
          if (line[i] === quote) { i++; continue; }
          closed = true; break;
        }
      }
      if (!closed) return {tokens, body: line, comment: -1, error: 'unterminated literal'};
      tokens.push({text: line.slice(start, i), kind: 'literal', start, end: i});
    } else if (/[A-Za-z_.$?@]/.test(line[i])) {
      i++;
      while (i < line.length && /[A-Za-z0-9_.$?@]/.test(line[i])) i++;
      if (line.slice(start, i).toLowerCase() === 'af' && line[i] === "'") i++;
      tokens.push({text: line.slice(start, i), kind: 'word', start, end: i});
    } else if (/[0-9]/.test(line[i])) {
      i++; while (i < line.length && /[A-Za-z0-9]/.test(line[i])) i++;
      tokens.push({text: line.slice(start, i), kind: 'number', start, end: i});
    } else { i++; tokens.push({text: line.slice(start, i), kind: 'punct', start, end: i}); }
  }
  return {tokens, body: line, comment: -1};
}

// entries [{path,namespace,kind,bytes:Buffer}]; no target/module import or writing.
export function checkBundle(entries, exceptions = [], protectedRows = []) {
  const faults = [], used = new Set(), byPath = new Map(), names = new Map();
  const fail = (path, line, rule, detail) => {
    if (faults.length >= 4096) throw Error('diagnostic overflow INCOMPLETE');
    faults.push({path, line, rule, detail});
  };
  if (!Array.isArray(entries) || entries.length < 1 || entries.length > 256) throw Error('finite explicit payload manifest required');
  if (!Array.isArray(exceptions) || exceptions.length > 4096) throw Error('finite exact exceptions required');
  if (!Array.isArray(protectedRows) || protectedRows.length > 8192) throw Error('finite protected-row catalog required');
  const protectedMap = new Map(), protectedUsed = new Set();
  protectedRows.forEach((x, n) => {
    if (!x || typeof x.path !== 'string' || !Number.isInteger(x.line) || x.line < 1 || typeof x.text !== 'string' || x.sha256 !== lineHash(x.text) || typeof x.reason !== 'string' || !x.reason.trim()) throw Error('malformed exact protected row');
    const key = `${x.path}:${x.line}`;
    if (protectedMap.has(key)) throw Error('duplicate protected row'); protectedMap.set(key, {x, n});
  });
  const overrides = new Map();
  exceptions.forEach((x, n) => {
    if (!x || !RULES.has(x.rule) || !Number.isInteger(x.line) || x.line < 1 || typeof x.text !== 'string' || typeof x.reason !== 'string' || !x.reason.trim() || x.sha256 !== lineHash(x.text)) throw Error('malformed named exception');
    const key = `${x.path}:${x.line}:${x.rule}`;
    if (overrides.has(key)) throw Error('duplicate exception'); overrides.set(key, {x, n});
  });
  const exempt = (path, n, rule, text) => {
    const found = overrides.get(`${path}:${n}:${rule}`);
    if (!found || found.x.text !== text) return false;
    used.add(found.n); return true;
  };
  const parsed = new Map(), declarations = new Set();
  for (const e of entries) {
    if (!e || typeof e.path !== 'string' || e.path.startsWith('/') || e.path.includes('\\') || e.path.split('/').some(p => !p || p === '.' || p === '..') || typeof e.namespace !== 'string' || !/^[a-z0-9_]{1,8}$/.test(e.namespace) || !Buffer.isBuffer(e.bytes) || !['source', 'binary'].includes(e.kind)) throw Error('invalid explicit payload entry');
    if (byPath.has(e.path)) { fail(e.path, 0, 'duplicate-path', 'duplicate manifest path'); continue; }
    byPath.set(e.path, e);
    if (e.sha256 !== undefined && createHash('sha256').update(e.bytes).digest('hex') !== e.sha256) fail(e.path, 0, 'source-identity', 'payload bytes differ from exact manifest identity');
    if (!SHORT.test(posix.basename(e.path))) fail(e.path, 0, 'filename', 'lowercase8.3 payload basename required');
    const folded = `${e.namespace}:${posix.basename(e.path).toLowerCase()}`;
    if (names.has(folded)) fail(e.path, 0, 'casefold-collision', names.get(folded)); else names.set(folded, e.path);
    if (e.kind === 'binary') { if (e.bytes.length > 16 * 1024 * 1024) fail(e.path, 0, 'binary-bound', 'binary payload exceeds static16MiB read envelope'); continue; }
    if (e.bytes.length > MAXBYTES) fail(e.path, 0, 'file-size', 'assembly/include exceeds24576bytes');
    let text = e.bytes.toString('latin1');
    // CP/M's optional terminal SUB is retained, never counted as source code.
    if (text.endsWith('\x1a')) text = text.slice(0, -1);
    const lines = text.split(/\r?\n/); if (lines.at(-1) === '') lines.pop();
    const rows = lines.map(scan); parsed.set(e.path, {lines, rows});
    for (const row of rows) {
      const t = row.tokens;
      if (t[0]?.kind === 'word' && (t[1]?.text === ':' || DATA.has(t[1]?.text.toLowerCase()) || (t.length === 1 && !OPS.has(t[0].text.toLowerCase()) && !DIRECTIVES.has(t[0].text.toLowerCase())))) declarations.add(t[0].text.toLowerCase());
    }
  }
  for (const e of entries) {
    if (!parsed.has(e.path)) continue;
    const {lines, rows} = parsed.get(e.path);
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i], n = i + 1, row = rows[i];
      const issue = (rule, detail) => { if (!exempt(e.path, n, rule, line)) fail(e.path, n, rule, detail); };
      if (line.includes('\t')) fail(e.path, n, 'tab', 'TAB byte forbidden');
      if (/[ \t]$/.test(line)) fail(e.path, n, 'trailing-space', 'trailing whitespace');
      if (/[\x00-\x08\x0b-\x1f\x7f]/.test(line)) fail(e.path, n, 'control-byte', 'unexpected control byte');
      if (line.length > 40) issue('width', 'physical line past column40');
      if (row.error) { fail(e.path, n, 'literal', row.error); continue; }
      const saved = protectedMap.get(`${e.path}:${n}`);
      const exactProtected = saved && saved.x.text === line;
      if (exactProtected) protectedUsed.add(saved.n);
      const t = row.tokens;
      if (line.startsWith(';@') && !exactProtected) fail(e.path, n, 'protected-row', 'annotation needs exact reviewed row identity');
      if (!t.length) {
        if (row.comment < 0) continue;
        if (row.comment !== 0 && row.comment !== 17 && row.comment !== 20) issue('inline-column', 'comment starts at column1, 18 or 21 (MD-19)');
        if (row.comment === 17 || row.comment === 20) {
          // A continuation keeps the column of the inline comment above it.
          const prior = rows[i - 1], lead = ' '.repeat(row.comment) + ';';
          if (!prior || prior.comment !== row.comment || (!prior.tokens.length && !lines[i - 1].startsWith(lead))) fail(e.path, n, 'continuation', 'continuation needs the attached inline comment above at its column');
        } else {
          const margin = k => k >= 0 && k < lines.length && lines[k].startsWith(';');
          if (!margin(i - 1) && i > 0 && lines[i - 1] !== '') issue('prose-boundary', 'margin prose block needs blank above');
          if (!margin(i + 1) && i + 1 < lines.length && lines[i + 1] !== '') issue('prose-boundary', 'margin prose block needs blank below');
        }
        continue;
      }
      // MD-19: column 18 when the code ends by column 15, column 21 when it
      // ends by 18, and none past 18.
      const codeEnd = row.body.trimEnd().length, want = codeEnd <= 15 ? 17 : codeEnd <= 18 ? 20 : -1;
      if (row.comment >= 0 && row.comment !== want) issue('inline-column', want < 0 ? 'code past column 18 takes no inline comment; use preceding prose' : `inline semicolon must be column${want + 1} (MD-19); use preceding prose if code cannot fit`);
      if (row.comment >= 0 && row.body.length - row.body.trimEnd().length < 2) fail(e.path, n, 'inline-gap', 'at least two spaces between code and inline semicolon');
      if (row.comment >= 0 && line.length > row.comment + 1 && line[row.comment + 1] !== ' ') fail(e.path, n, 'comment-gap', 'space after inline semicolon');
      let op = 0;
      const colon = t[1]?.text === ':';
      const declaration = colon || (t[0].kind === 'word' && DATA.has(t[1]?.text.toLowerCase()));
      if (declaration) op = colon ? 2 : 1;
      if (op === t.length || (t.length === 1 && t[0].kind === 'word' && !OPS.has(t[0].text.toLowerCase()) && !DIRECTIVES.has(t[0].text.toLowerCase()))) {
        if (t[0].start !== 0) fail(e.path, n, 'label-column', 'label at column1');
        if (i > 0 && lines[i - 1] !== '') fail(e.path, n, 'label-blank', 'blank line above separate label');
        continue;
      }
      if (t[op]?.text === '%') op++;
      const keyword = t[op]?.text.toLowerCase();
      if (keyword === 'include' || keyword === 'incbin') {
        const operand = t.slice(op + 1);
        const targetLiteral = operand[0]?.kind === 'literal';
        // INCLUDE has one field. INCBIN additionally admits one nonempty
        // count field after a comma. Expression validity is the assembler's
        // separate check, not a claim of this filename/link validator.
        const fieldsValid = keyword === 'include' ? operand.length === 1
          : operand.length === 1 || (operand[1]?.text === ',' && operand.length >= 3
            && !operand.slice(2).some(token => token.text === ','));
        if (!targetLiteral || !fieldsValid) fail(e.path, n, 'include', keyword === 'include'
          ? 'INCLUDE requires one quoted target' : 'INCBIN requires quoted target and optional single nonempty count field');
        if (targetLiteral) {
          const target = operand[0].text.slice(1, -1);
          if (target.includes('\\') || target.startsWith('/') || !SHORT.test(posix.basename(target))) fail(e.path, n, 'include-name', 'exact lowercase8.3 include basename');
          const joined = posix.normalize(posix.join(posix.dirname(e.path), target));
          if (joined.startsWith('../') || !byPath.has(joined)) fail(e.path, n, 'include-missing', 'target absent from exact manifest: ' + joined);
          else if ((keyword === 'include') !== (byPath.get(joined).kind === 'source')) fail(e.path, n, 'include-kind', 'source INCLUDE/binary INCBIN kind mismatch');
        }
      }
      if (declaration && DATA.has(keyword)) {
        const fieldEnd = colon ? t[1].end : t[0].end;
        const longEqu = keyword === 'equ' && fieldEnd > 9 && exempt(e.path, n, 'long-equ', line);
        if (t[0].start !== 0) fail(e.path, n, 'declaration-label', 'declaration name starts at column1');
        if (!longEqu && fieldEnd > 9) fail(e.path, n, 'declaration-label', 'long data label must stand alone; long EQU needs exact named exception');
        if (!longEqu && (t[op].start !== 10 || !t[op + 1] || t[op + 1].start !== 16)) fail(e.path, n, 'declaration-columns', 'directive column11 and operand column17');
        if (t[op].text !== keyword.toUpperCase()) fail(e.path, n, 'directive-case', 'same-line declaration directive remains uppercase');
        if (row.comment >= 0) fail(e.path, n, 'declaration-comment', 'same-line declaration notes belong in margin blocks');
      }
      if (DIRECTIVES.has(keyword) && !exactProtected) fail(e.path, n, 'protected-row', 'directive/data declaration needs exact reviewed row identity');
      if (OPS.has(keyword)) {
        if (declaration) fail(e.path, n, 'label-body', 'CPU code label must be on its own line');
        if (t[op].start !== 2 || line.slice(0, 2) !== '  ') fail(e.path, n, 'indent', 'exactly two spaces before CPU opcode');
        if (t[op].text !== keyword) fail(e.path, n, 'opcode-case', 'lowercase CPU opcode');
        const operands = t.slice(op + 1);
        if (operands.length && line.slice(t[op].end, operands[0].start) !== ' ') fail(e.path, n, 'mnemonic-gap', 'one opcode/operand separator');
        for (const token of operands) if (token.kind === 'word' && REGS.has(token.text.toLowerCase())) {
          if (declarations.has(token.text.toLowerCase())) fail(e.path, n, 'ambiguous-role', 'register-like declared identifier; native role evidence required');
          else if (token.text !== token.text.toLowerCase()) fail(e.path, n, 'register-case', 'lowercase CPU register/condition');
        }
      } else if (!DIRECTIVES.has(keyword) && !['include', 'if', 'else', 'endif', 'define', 'line'].includes(keyword)) fail(e.path, n, 'grammar', 'unknown lexical statement role, no guessed pass');
    }
  }
  protectedRows.forEach((x, n) => { if (!protectedUsed.has(n)) fail(x.path, x.line, 'protected-row-changed', 'missing or changed exact catalog row'); });
  exceptions.forEach((x, n) => { if (!used.has(n)) fail(x.path, x.line, 'unused-exception', 'stale/mismatched/unneeded exact exception: ' + x.rule); });
  return {staticOnly: true, files: entries.length, faults, exceptionsUsed: used.size,
    scope: 'Text/names/exact protected rows/declared include links only; no assembly, native/symbol/token/prose preservation or gate acceptance'};
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    if (process.argv.length !== 3) throw Error('one manifest.dat required');
    const mp = resolve(process.argv[2]), ms = lstatSync(mp); if (!ms.isFile() || ms.isSymbolicLink() || ms.size > 1048576) throw Error('regular manifest<=1MiB');
    const m = JSON.parse(readFileSync(mp, 'utf8')); if (typeof m.root !== 'string') throw Error('explicit payload root relative to manifest');
    const root = realpathSync(resolve(dirname(mp), m.root)); if (!Array.isArray(m.files) || m.files.length > 256) throw Error('finite manifest');
    const entries = m.files.map(x => {
      if (typeof x.path !== 'string' || x.path.includes('\\') || x.path.split('/').some(p => !p || p === '.' || p === '..') || isAbsolute(x.path)) throw Error('contained explicit payload path');
      const path = resolve(root, x.path), st = lstatSync(path);
      if (!path.startsWith(root + sep) || realpathSync(path) !== path || !st.isFile() || st.isSymbolicLink() || st.size > (x.kind === 'binary' ? 16777216 : MAXBYTES + 1)) throw Error('resolved bounded regular payload');
      return {...x, kind: x.kind ?? 'source', bytes: readFileSync(path)};
    });
    const result = checkBundle(entries, m.exceptions ?? [], m.protectedRows ?? []); console.log(JSON.stringify(result)); process.exitCode = result.faults.length ? 1 : 0;
  } catch (error) { console.error(String(error?.message ?? error)); process.exitCode = 2; }
}
