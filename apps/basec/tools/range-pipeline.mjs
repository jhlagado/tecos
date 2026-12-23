// Range analysis for compound integer expressions, on the host.
//
// An expression goes through four stages, each usable on its own:
//   parse     infix to a reverse Polish recording, with the native
//             parser's priorities: unary minus 125, * and / 123, \ 122,
//             + and - 119, relations 100, NOT 90, AND 80, OR 70 and
//             XOR 60, left associative.
//   analyze   a compile-time stack of two-byte descriptors, one per
//             recorded operation. A descriptor summarises a range:
//             required width, possible sign, whole number, power of two.
//             Literal values stay in the recording.
//   rewrite   keyhole rules on the recording, repeated until none apply.
//   lower     Z80 code chosen from the facts of the rewritten recording.
// reference() gives the result or error the current BAZC returns, which
// every admitted expression must match for every input.
//
// The current BAZC keeps words while an operation's result fits and
// otherwise works in f32, so + - * never fail before a store. \ converts
// each operand to a word, ILLEGAL QUANTITY outside -32768..32767, and
// truncates toward zero. A % store raises ILLEGAL QUANTITY outside the
// same range. Past 2^24 an f32 intermediate could round, so the analysis
// refuses ranges that reach it. A relation compares exactly and gives -1
// or 0. NOT, AND, OR and XOR floor each operand to a word, ILLEGAL
// QUANTITY outside it, and combine the bits.

export const WORD_MIN = -32768;
export const WORD_MAX = 32767;
export const F32_EXACT = 2 ** 24;

const WIDTH = 0x3f;
const MAY_BE_NEGATIVE = 0x40;
const WHOLE_NUMBER = 0x80;
const POWER_OF_TWO = 0x100;
// I16MUL's product of two words: a word, or the routine traps. BAZC marks
// it 2 in the descriptor's high byte.
const RUNTIME_PRODUCT = 0x200;

// ---------------------------------------------------------------------------
// Descriptors

function bitLength(n) {
  let bits = 0;
  for (; n > 0; n = Math.floor(n / 2)) bits++;
  return bits;
}

export function describe(lo, hi, powerOfTwo = false) {
  const signed = lo < 0;
  const width = signed ? bitLength(Math.max(-lo - 1, hi)) + 1 : Math.max(1, bitLength(hi));
  return width | WHOLE_NUMBER | (signed ? MAY_BE_NEGATIVE : 0) | (powerOfTwo ? POWER_OF_TWO : 0);
}

export const widthOf = d => d & WIDTH;
export const signedOf = d => (d & MAY_BE_NEGATIVE) !== 0;
export const powerOfTwoOf = d => (d & POWER_OF_TWO) !== 0;

export function bounds(d) {
  const w = widthOf(d);
  return signedOf(d) ? [-(2 ** (w - 1)), 2 ** (w - 1) - 1] : [0, 2 ** w - 1];
}

export const fitsWord = d => widthOf(d) <= (signedOf(d) ? 16 : 15);
export const unsignedByte = d => !signedOf(d) && widthOf(d) <= 8;
export const signedByte = d => widthOf(d) <= (signedOf(d) ? 8 : 7);
export const inWord = v => v >= WORD_MIN && v <= WORD_MAX;
const isPowerOfTwo = n => Number.isInteger(n) && n > 0 && Number.isInteger(Math.log2(n));
const zero = v => (v === 0 ? 0 : v);

export function formatDescriptor(d) {
  const [lo, hi] = bounds(d);
  return (signedOf(d) ? 's' : 'u') + widthOf(d) + (powerOfTwoOf(d) ? 'p' : '') + ' ' + lo + '..' + hi;
}

// ---------------------------------------------------------------------------
// Recording

const PRIORITY = {neg: 125, mul: 123, div: 123, idiv: 122, mod: 121, add: 119, sub: 119, rel: 100, not: 90, and: 80, or: 70, xor: 60};
// A relation's mask: 1 greater, 2 equal, 4 less, as the native parser's.
const RELATIONS = {'<': 4, '>': 1, '=': 2, '<=': 6, '=<': 6, '>=': 3, '=>': 3, '<>': 5, '><': 5};
export const RELATION_NAMES = {1: '>', 2: '=', 3: '>=', 4: '<', 5: '<>', 6: '<='};
const BINARY = {'+': 'add', '-': 'sub', '*': 'mul', '/': 'div', '\\': 'idiv'};

// Return {rpn} or {reason} for an unsupported token or bad syntax. Values
// are {op:'load',name,kind} and {op:'const',value}; operators are
// {op:'neg'|'add'|'sub'|'mul'|'div'|'idiv'|'not'|'and'|'or'|'xor'} and
// {op:'rel',mask}.
export function parse(text) {
  const rpn = [], pending = [];
  let at = 0, valueDue = true;
  const reduce = () => {
    const op = pending.pop();
    if (op === '(' || op.startsWith('elem:')) throw new Error('unmatched (');
    rpn.push(op.startsWith('rel') ? {op: 'rel', mask: Number(op.slice(3))} : {op});
  };
  try {
    for (;;) {
      while (text[at] === ' ') at++;
      const rest = text.slice(at);
      if (valueDue) {
        if (rest[0] === '(') { pending.push('('); at++; continue; }
        if (rest[0] === '-') { pending.push('neg'); at++; continue; }
        if (rest[0] === '+') { at++; continue; }
        if (/^NOT\b/i.test(rest)) { pending.push('not'); at += 3; continue; }
        let m = /^\d+/.exec(rest);
        if (m) {
          const value = Number(m[0]);
          if (value > WORD_MAX) return {reason: 'literal ' + value + ' is not a word'};
          rpn.push({op: 'const', value});
          at += m[0].length; valueDue = false; continue;
        }
        m = /^([A-Za-z][A-Za-z0-9]*)([%$]?)(\(?)/.exec(rest);
        if (!m) return {reason: 'unexpected ' + (rest[0] ?? 'end')};
        // An integer element opens like a bracket that closes into an
        // elem step; its subscript is the operand.
        if (m[3] && m[2] === '%') { pending.push('elem:' + (m[1] + m[2]).toUpperCase()); at += m[0].length; continue; }
        if (m[3]) return {reason: 'array ' + m[1] + m[2]};
        if (m[2] === '$') return {reason: 'string ' + m[1] + '$'};
        rpn.push({op: 'load', name: (m[1] + m[2]).toUpperCase(), kind: m[2] === '%' ? 'int' : 'f32'});
        at += m[1].length + m[2].length; valueDue = false; continue;
      }
      if (at >= text.length) break;
      if (rest[0] === ')') {
        const open = o => o === '(' || o.startsWith('elem:');
        while (pending.length && !open(pending.at(-1))) reduce();
        if (!pending.length) return {reason: 'unmatched )'};
        const o = pending.pop();
        if (o !== '(') rpn.push({op: 'elem', name: o.slice(5)});
        at++; continue;
      }
      if (rest[0] === ',') return {reason: 'more than one subscript'};
      const m = /^(MOD|AND|OR|XOR|<=|>=|<>|=<|=>|><|[-+*/\\<>=])/i.exec(rest);
      if (!m) return {reason: 'unexpected ' + rest[0]};
      const word = m[0].toUpperCase();
      const op = word === 'MOD' ? 'mod' : ['AND', 'OR', 'XOR'].includes(word) ? word.toLowerCase()
        : RELATIONS[word] ? 'rel' + RELATIONS[word] : BINARY[m[0]];
      const priority = o => PRIORITY[o.startsWith('rel') ? 'rel' : o];
      while (pending.length && pending.at(-1) !== '(' && !pending.at(-1).startsWith('elem:') && priority(pending.at(-1)) >= priority(op)) reduce();
      pending.push(op);
      at += m[0].length; valueDue = true;
    }
    if (valueDue) return {reason: 'value expected'};
    while (pending.length) reduce();
  } catch (e) {
    return {reason: e.message};
  }
  return {rpn};
}

export const formatRpn = rpn => rpn.map(r => r.op === 'const' ? String(r.value) : r.op === 'load' ? r.name : r.op === 'rel' ? RELATION_NAMES[r.mask] : r.op === 'elem' ? r.name + '()' : r.op).join(' ');

// ---------------------------------------------------------------------------
// Reference: the current BAZC for one assignment to an integer.

// Return {value}, {error:'IQ'|'DIV0'} or {error:null, inexact:true} when an
// f32 intermediate could round. trace receives each operation's value.
// For an IF's condition the value is not stored, so not narrowed: value is
// -1 when it is true, else 0.
// A value past f32's exact integers may round, which changes the result
// only where arithmetic or a comparison takes it; a narrowing of it is
// ILLEGAL QUANTITY however it rounds. With facts, a product BAZC gives to
// I16MUL traps there when it leaves a word, as the narrowing would.
export function reference(rpn, env, trace, {condition = false, facts} = {}) {
  const stack = [];
  let inexact = false;
  const big = v => Math.abs(v) > F32_EXACT;
  const put = v => {
    v = zero(v);
    stack.push(v);
    if (trace) trace.push(v);
  };
  for (const [at, r] of rpn.entries()) {
    if (r.op === 'load') put(env[r.name]);
    else if (r.op === 'const') put(r.value);
    else if (r.op === 'neg') { const a = stack.pop(); if (big(a)) inexact = true; put(-a); }
    else if (r.op === 'elem') {
      // The subscript floors to a word, ILLEGAL QUANTITY outside it or
      // when negative; past the array's bound is BAD SUBSCRIPT. env holds
      // an array as NAME() = [values], its bound the last index.
      const i = stack.pop(), values = env[r.name + '()'];
      if (!inWord(i) || i < 0) return {error: 'IQ', inexact};
      if (!values || i >= values.length) return {error: 'BS', inexact};
      put(values[i]);
    } else if (r.op === 'not') {
      const a = stack.pop();
      if (!inWord(a)) return {error: 'IQ', inexact};
      put(~a);
    } else if (r.op === 'rel') {
      const b = stack.pop(), a = stack.pop();
      if (big(a) || big(b)) inexact = true;
      put((a > b && r.mask & 1) || (a === b && r.mask & 2) || (a < b && r.mask & 4) ? -1 : 0);
    } else if (['and', 'or', 'xor'].includes(r.op)) {
      const b = stack.pop(), a = stack.pop();
      if (!inWord(b) || !inWord(a)) return {error: 'IQ', inexact};
      put(r.op === 'and' ? a & b : r.op === 'or' ? a | b : a ^ b);
    } else {
      const b = stack.pop(), a = stack.pop();
      if (['add', 'sub', 'mul', 'fdiv'].includes(r.op) && (big(a) || big(b))) inexact = true;
      if (r.op === 'add') put(a + b);
      else if (r.op === 'sub') put(a - b);
      else if (r.op === 'mul' && facts && facts[at] & RUNTIME_PRODUCT && !inWord(a * b)) return {error: 'IQ', inexact};
      else if (r.op === 'mul') put(a * b);
      else if (r.op === 'idiv') {
        if (!inWord(a) || !inWord(b)) return {error: 'IQ', inexact};
        if (b === 0) return {error: 'DIV0', inexact};
        const q = Math.trunc(a / b);
        if (!inWord(q)) return {error: 'IQ', inexact};
        put(q);
      } else if (r.op === 'mod') {
        // The remainder of \, with the dividend's sign.
        if (!inWord(a) || !inWord(b)) return {error: 'IQ', inexact};
        if (b === 0) return {error: 'DIV0', inexact};
        put(a % b);
      } else if (r.op === 'fdiv') {
        // / of words stored in an integer: the f32 quotient, rounded down
        // by the store, which for words is the exact quotient's floor.
        if (b === 0) return {error: 'DIV0', inexact};
        const q = Math.floor(a / b);
        if (!inWord(q)) return {error: 'IQ', inexact};
        put(q);
      } else throw new Error('no reference for ' + r.op);
    }
  }
  const v = stack.pop();
  if (condition) return {value: v ? -1 : 0, inexact};
  if (!inWord(v)) return {error: 'IQ', inexact};
  return {value: v, inexact};
}

// ---------------------------------------------------------------------------
// Analysis

// The part of a range inside a word, which a narrowing keeps.
const wordPart = ([l, h]) => [Math.max(l, WORD_MIN), Math.min(h, WORD_MAX)];

// Return {facts} with one descriptor per operation, or {reason}.
export function analyze(rpn) {
  const facts = [], stack = [];
  // An entry's value is known for a literal, recovered from the recording,
  // and for its negation, which the parser records as a separate step.
  const literal = e => e.value !== undefined;
  const range = e => literal(e) ? [e.value, e.value] : bounds(e.desc);
  for (let at = 0; at < rpn.length; at++) {
    const r = rpn[at];
    let lo, hi, powerOfTwo = false, value, runtimeProduct = false;
    if (r.op === 'load') {
      if (r.kind !== 'int') return {reason: 'f32 operand ' + r.name};
      [lo, hi] = [WORD_MIN, WORD_MAX];
    } else if (r.op === 'const') {
      lo = hi = value = r.value;
      powerOfTwo = isPowerOfTwo(Math.abs(r.value));
    } else if (r.op === 'neg') {
      const a = stack.pop(), [l, h] = range(a);
      [lo, hi] = [-h, -l];
      if (literal(a)) value = zero(-a.value);
      powerOfTwo = powerOfTwoOf(a.desc);
    } else if (r.op === 'elem') {
      // Its subscript is narrowed to a word; the element is any word.
      const [l, h] = wordPart(range(stack.pop()));
      if (l > h) return {reason: 'a subscript never a word'};
      [lo, hi] = [WORD_MIN, WORD_MAX];
    } else if (r.op === 'not') {
      // Its operand is narrowed to a word first; NOT x is -x - 1.
      const [l, h] = wordPart(range(stack.pop()));
      if (l > h) return {reason: 'NOT of a value never a word'};
      [lo, hi] = [-h - 1, -l - 1];
    } else if (r.op === 'rel') {
      stack.pop(); stack.pop();
      [lo, hi] = [-1, 0];
    } else if (['and', 'or', 'xor'].includes(r.op)) {
      const [bl, bh] = wordPart(range(stack.pop())), [al, ah] = wordPart(range(stack.pop()));
      if (al > ah || bl > bh) return {reason: r.op + ' of a value never a word'};
      const truth = al >= -1 && ah <= 0 && bl >= -1 && bh <= 0;
      if (truth) [lo, hi] = [-1, 0];
      else if (r.op === 'and' && (al >= 0 || bl >= 0)) [lo, hi] = [0, al >= 0 && bl >= 0 ? Math.min(ah, bh) : al >= 0 ? ah : bh];
      else if (r.op !== 'and' && al >= 0 && bl >= 0) [lo, hi] = [0, 2 ** bitLength(Math.max(ah, bh)) - 1];
      else [lo, hi] = [WORD_MIN, WORD_MAX];
    } else {
      const b = stack.pop(), a = stack.pop();
      const [al, ah] = range(a), [bl, bh] = range(b);
      if (r.op === 'add') [lo, hi] = [al + bl, ah + bh];
      else if (r.op === 'sub') [lo, hi] = [al - bh, ah - bl];
      else if (r.op === 'mul' && !literal(b)) {
        // A product of two values is I16MUL's, from two words: a word, or
        // it traps. lower refuses it unless it is narrowed.
        if (!fitsWord(a.desc) || !fitsWord(b.desc)) return {reason: 'a product of values past a word'};
        [lo, hi] = [WORD_MIN, WORD_MAX];
        runtimeProduct = true;
      } else if (r.op === 'mul') {
        const corners = [al * bl, al * bh, ah * bl, ah * bh];
        [lo, hi] = [Math.min(...corners), Math.max(...corners)];
        powerOfTwo = powerOfTwoOf(a.desc) && powerOfTwoOf(b.desc);
      } else if (r.op === 'idiv' || r.op === 'mod' || r.op === 'fdiv') {
        // Both operands narrow to words, or for / rounded down, I16DIV's,
        // must be words. A quotient is at most the dividend's size; a
        // remainder has the dividend's sign and is smaller than the
        // divisor.
        if (r.op === 'fdiv' && (!fitsWord(a.desc) || !fitsWord(b.desc))) return {reason: 'a quotient of values past a word'};
        const [l, h] = wordPart([al, ah]), [dl, dh] = wordPart([bl, bh]);
        if (l > h || dl > dh) return {reason: 'an operand never a word'};
        const ma = Math.max(Math.abs(l), Math.abs(h)), mb = Math.max(Math.abs(dl), Math.abs(dh));
        if (mb === 0) return {reason: 'division by zero'};
        if (r.op === 'mod') {
          const m = Math.min(ma, mb - 1);
          [lo, hi] = [l < 0 ? -m : 0, h > 0 ? m : 0];
        } else if (literal(b) && r.op === 'idiv') {
          const q = [Math.trunc(l / b.value), Math.trunc(h / b.value)];
          [lo, hi] = wordPart([Math.min(...q), Math.max(...q)]);
        } else [lo, hi] = wordPart([-ma, ma]);
      } else if (r.op === 'div') return {reason: 'fractional division'};
      else return {reason: 'operator ' + r.op};
    }
    [lo, hi] = [zero(lo), zero(hi)];
    const desc = describe(lo, hi, powerOfTwo) | (runtimeProduct ? RUNTIME_PRODUCT : 0);
    if (widthOf(desc) > 24) return {reason: 'range needs more than 24 bits'};
    facts.push(desc);
    stack.push({desc, at, value});
  }
  if (stack.length !== 1) return {reason: 'not one value'};
  return {facts};
}

// ---------------------------------------------------------------------------
// Rewriting

const C = value => ({op: 'const', value: zero(value)});
const isConst = r => r?.op === 'const';

// Constants fold only to a word, as a recorded literal holds one, and \
// only by a positive power of two, which BAZC folds with shifts.
function foldPair(op, a, b) {
  let v = null;
  if (op === 'add') v = a + b;
  else if (op === 'sub') v = a - b;
  else if (op === 'mul') v = a * b;
  else if (op === 'idiv' && isPowerOfTwo(b)) v = Math.trunc(a / b);
  return v !== null && inWord(v) ? zero(v) : null;
}

// The start of the subtree that ends at each operation.
function subtreeStarts(rpn) {
  const starts = [], stack = [];
  rpn.forEach((r, at) => {
    if (r.op === 'load' || r.op === 'const') stack.push(at);
    else if (['neg', 'not', 'elem'].includes(r.op)) stack.push(stack.pop());
    else { stack.pop(); stack.push(stack.pop()); }
    starts.push(stack.at(-1));
  });
  return starts;
}

// Each rule replaces a window of the recording. A constant directly before
// a binary operator is that operator's right operand, so "C op" acts as one
// unary operation on whatever precedes it. Rules never cross \, which
// narrows and truncates, so results and errors stay those of the source.
const RULES = [
  ['fold negated constant', w => isConst(w[0]) && w[1]?.op === 'neg' && inWord(-w[0].value) && [2, [C(-w[0].value)]]],
  ['cancel double negation', w => w[0]?.op === 'neg' && w[1]?.op === 'neg' && [2, []]],
  ['NOT of a relation', w => w[0]?.op === 'rel' && w[1]?.op === 'not' && [2, [{op: 'rel', mask: 7 - w[0].mask}]]],
  ['fold constants', w => {
    if (!isConst(w[0]) || !isConst(w[1]) || !w[2]) return false;
    const v = foldPair(w[2].op, w[0].value, w[1].value);
    return v !== null && [3, [C(v)]];
  }],
  ['drop + 0', w => isConst(w[0]) && w[0].value === 0 && (w[1]?.op === 'add' || w[1]?.op === 'sub') && [2, []]],
  ['drop * 1', w => isConst(w[0]) && w[0].value === 1 && w[1]?.op === 'mul' && [2, []]],
  ['* -1 is negation', w => isConst(w[0]) && w[0].value === -1 && w[1]?.op === 'mul' && [2, [{op: 'neg'}]]],
  ['- C is + -C', w => isConst(w[0]) && w[1]?.op === 'sub' && inWord(-w[0].value) && [2, [C(-w[0].value), {op: 'add'}]]],
  ['merge additions', w => isConst(w[0]) && w[1]?.op === 'add' && isConst(w[2]) && w[3]?.op === 'add' &&
    inWord(w[0].value + w[2].value) && [4, [C(w[0].value + w[2].value), {op: 'add'}]]],
  ['merge multiplications', w => isConst(w[0]) && w[1]?.op === 'mul' && isConst(w[2]) && w[3]?.op === 'mul' &&
    inWord(w[0].value * w[2].value) && [4, [C(w[0].value * w[2].value), {op: 'mul'}]]],
  ['merge divisions', w => isConst(w[0]) && w[1]?.op === 'idiv' && isConst(w[2]) && w[3]?.op === 'idiv' &&
    w[0].value > 0 && w[2].value > 0 && inWord(w[0].value * w[2].value) && [4, [C(w[0].value * w[2].value), {op: 'idiv'}]]],
];

// Return {rpn, log}. A constant or load left operand of + or * moves to the
// right, which only reorders a value with no effects.
export function rewrite(source) {
  let rpn = source.map(r => ({...r}));
  const log = [];
  for (let changed = true; changed;) {
    changed = false;
    for (let at = 0; at < rpn.length && !changed; at++) {
      for (const [name, rule] of RULES) {
        const hit = rule(rpn.slice(at, at + 4));
        if (!hit) continue;
        const before = formatRpn(rpn);
        rpn = [...rpn.slice(0, at), ...hit[1], ...rpn.slice(at + hit[0])];
        log.push(name + ': ' + before + '  =>  ' + formatRpn(rpn));
        changed = true;
        break;
      }
    }
    if (changed) continue;
    const starts = subtreeStarts(rpn);
    for (let at = 0; at < rpn.length && !changed; at++) {
      const r = rpn[at];
      if (!['add', 'mul', 'and', 'or', 'xor'].includes(r.op)) continue;
      const rightStart = starts[at - 1], left = rightStart - 1;
      // A leaf on the left moves: a constant past anything but a constant,
      // a load past a computed value, which then needs no PUSH and POP.
      if (starts[left] === left && (isConst(rpn[left]) ? !isConst(rpn[at - 1]) : rightStart !== at - 1)) {
        const before = formatRpn(rpn), what = isConst(rpn[left]) ? 'constant' : 'load';
        rpn = [...rpn.slice(0, left), ...rpn.slice(rightStart, at), rpn[left], r, ...rpn.slice(at + 1)];
        log.push(what + ' to the right: ' + before + '  =>  ' + formatRpn(rpn));
        changed = true;
      }
    }
  }
  return {rpn, log};
}

// ---------------------------------------------------------------------------
// Lowering

function tree(rpn, facts) {
  const stack = [];
  rpn.forEach((r, at) => {
    const node = {...r, at, desc: facts[at], kids: []};
    if (['neg', 'not', 'elem'].includes(r.op)) node.kids = [stack.pop()];
    else if (r.op !== 'load' && r.op !== 'const') {
      const b = stack.pop(), a = stack.pop();
      node.kids = [a, b];
    }
    stack.push(node);
  });
  return stack[0];
}

const fits = n => n.op === 'const' ? inWord(n.value) : fitsWord(n.desc);
const visit = (n, f) => { n.kids.forEach(k => visit(k, f)); f(n); };

const chainStep = n => n.op === 'neg' || (['add', 'sub', 'mul'].includes(n.op) && n.kids[1].op === 'const');

// The + C, * C and negation steps from n down to the first value that fits,
// as a*x + b of that base, or null when anything else comes first.
function affineChain(n) {
  const steps = [];
  let base = n;
  while (chainStep(base)) {
    steps.push(base);
    base = base.kids[0];
    if (fits(base)) break;
  }
  if (!steps.length || !fits(base)) return null;
  let a = 1, b = 0;
  for (const step of steps.reverse()) {
    if (step.op === 'neg') [a, b] = [-a, -b];
    else {
      const c = step.kids[1].value;
      if (step.op === 'add') b += c;
      else if (step.op === 'sub') b -= c;
      else [a, b] = [a * c, b * c];
    }
  }
  if (a === 0) return null;
  return {base, a, b, length: steps.length};
}

// One operation that sees its own overflow: ADC or SBC with P/V, the
// negation of -32768, or a window on H before * 2^k.
function stepCheckable(n) {
  if (n.op === 'neg') return true;
  if (n.kids[1].op !== 'const') return n.op === 'add' || n.op === 'sub';
  const c = n.kids[1].value;
  if (n.op === 'add' || n.op === 'sub') return inWord(c) && inWord(-c);
  const m = Math.abs(c);
  return n.op === 'mul' && isPowerOfTwo(m) && m <= 128;
}

// A wide region computes its root exactly in 24 bits, C:HL, and checks it
// once: H's sign extended must equal C. Modulo 2^24 + - * and negation are
// exact for a root inside 24 signed bits, whatever the steps between. Under
// the root, a step that does not fit a word works in C:HL; a value that
// fits is made in HL and widened, except a load or literal right operand,
// which the step takes itself. Return null or why it cannot.
function admitWide(n) {
  const [lo, hi] = bounds(n.desc);
  if (lo < -(2 ** 23) || hi >= 2 ** 23) return 'past 24 signed bits';
  const mark = m => {
    m.wide = true;
    if (m.op === 'mul' && !(isPowerOfTwo(Math.abs(m.kids[1].value)) && Math.abs(m.kids[1].value) <= 16384)) return 'a wide product by ' + m.kids[1].value;
    if (!['add', 'sub', 'mul', 'neg'].includes(m.op)) return 'a wide ' + m.op;
    for (const [i, k] of m.kids.entries()) {
      if (i === 1 && (k.op === 'load' || k.op === 'const')) continue;
      if (fits(k)) k.widen = true;
      else { const why = mark(k); if (why) return why; }
    }
    return null;
  };
  return mark(n);
}

// Return {lines, checks} or {reason}. The code leaves the value in HL with
// the narrowing check that the % store needs. A failed check jumps to
// RANGEERR, BAZC's ILLEGAL QUANTITY hook. Variables are V_name. guard
// allows the interval guard, host only, and wide the 24-bit region. With
// condition, the value is an IF's: it is not narrowed, must fit a word,
// and the code ends by jumping to FALSE when it is zero.
export function lower(rpn, facts, {guard = true, wide = true, condition = false} = {}) {
  const root = tree(rpn, facts);
  root.narrowed = !condition;
  visit(root, n => {
    if (n.op === 'idiv' || n.op === 'mod') n.kids.forEach(k => { k.narrowed = true; });
    if (['not', 'and', 'or', 'xor', 'elem'].includes(n.op)) n.kids.forEach(k => { k.narrowed = true; });
  });
  if (condition && !fits(root)) return {reason: 'a condition past a word'};
  let unnarrowed = false;
  visit(root, n => { if (n.desc & RUNTIME_PRODUCT && !n.narrowed) unnarrowed = true; });
  if (unnarrowed) return {reason: 'a product of two values not narrowed'};

  // A narrowed value that may not fit gets one check. Above an exact base
  // value x, a chain of + C, * C and negation is a*x + b, monotone in x, so
  // it fits exactly when x is in an interval known now. When that covers
  // every possible x there is no check. Otherwise a one-step chain checks
  // its own operation, which is cheaper, and a longer one guards x once.
  // With no chain, a step from operands that fit checks itself. Else the
  // value is computed wide and checked at its end.
  let reason = null, checks = 0;
  visit(root, n => {
    if (reason || !n.narrowed || fits(n)) return;
    if (n.op === 'const') { reason = 'constant ' + n.value + ' outside a word'; return; }
    const chain = guard && affineChain(n);
    if (chain) {
      const {base, a, b} = chain;
      const [bl, bh] = base.op === 'const' ? [base.value, base.value] : bounds(base.desc).map(v => Math.min(Math.max(v, WORD_MIN), WORD_MAX));
      let [L, H] = a > 0 ? [Math.ceil((WORD_MIN - b) / a), Math.floor((WORD_MAX - b) / a)]
        : [Math.ceil((WORD_MAX - b) / a), Math.floor((WORD_MIN - b) / a)];
      [L, H] = [Math.max(L, bl), Math.min(H, bh)];
      if (L > H) { reason = 'the store always fails'; return; }
      if (L === bl && H === bh) return;
      checks++;
      if (chain.length === 1 && stepCheckable(n)) n.check = true;
      else n.guard = {...chain, L, H};
      return;
    }
    if (n.kids.every(fits) && stepCheckable(n)) { n.check = true; checks++; return; }
    if (!wide) { reason = 'overflow is not provable: ' + n.op + ' of a value past a word'; return; }
    const why = admitWide(n);
    if (why) { reason = 'overflow is not provable: ' + why; return; }
    n.wroot = true;
    checks++;
  });
  if (reason) return {reason};

  const lines = [];
  let label = 0;
  const emit = (...xs) => lines.push(...xs);
  const name = n => 'V_' + n.name.replace(/[%$]/, '');
  const negate = () => emit('xor a', 'sub l', 'ld l,a', 'sbc a,a', 'sub h', 'ld h,a');

  // a*x + b, modulo 2^16, after guarding x into L..H. The guard leaves
  // x - (H + 1) in HL, which the constant term absorbs.
  function guarded({base, a, b, L, H}) {
    gen(base);
    const span = H - L + 1;
    emit('ld de,' + (-L & 0xffff), 'add hl,de', 'ld de,' + (-span & 0xffff), 'add hl,de', 'jp c,RANGEERR');
    multiplyBy(a);
    addTo(b + a * (H + 1));
  }

  function multiplyBy(c) {
    if (c < 0) negate();
    const m = Math.abs(c);
    if (isPowerOfTwo(m)) {
      const k = Math.log2(m);
      if (k >= 8) emit('ld h,l', 'ld l,0', ...Array(k - 8).fill('add hl,hl'));
      else emit(...Array(k).fill('add hl,hl'));
      return;
    }
    emit('ld d,h', 'ld e,l');
    for (const bit of m.toString(2).slice(1)) emit('add hl,hl', ...(bit === '1' ? ['add hl,de'] : []));
  }

  function addTo(c) {
    const m = c & 0xffff;
    if (m === 0) return;
    if ((m & 0xff) === 0) return emit('ld a,h', 'add a,' + (m >> 8), 'ld h,a');
    const s = zero(((m + 0x8000) & 0xffff) - 0x8000);
    if (Math.abs(s) <= 3) return emit(...Array(Math.abs(s)).fill(s > 0 ? 'inc hl' : 'dec hl'));
    emit('ld de,' + m, 'add hl,de');
  }

  // A value that is -1 or 0: a relation's, or a combination of them.
  const truth = n => { const [lo, hi] = n.op === 'const' ? [n.value, n.value] : bounds(n.desc); return lo >= -1 && hi <= 0; };

  // A relation between words. HL is the left one and DE the right, or
  // the other way round for > and <=, which are < and >= swapped. An
  // order turns both sign bits so SBC's carry orders them signed; = and
  // <> need Z alone. to is 'jump', a jump to FALSE when it is false, or
  // 'a', its truth in A as 0 or FFh.
  function relation(n, a, b, to) {
    if (!fits(a) || !fits(b)) throw Object.assign(new Error(), {reason: 'a relation of a value past a word'});
    const m = n.mask, swap = m === 1 || m === 6;
    gen(a);
    if (b.op === 'const' && m !== 2 && m !== 5) {
      // An order with a literal: its sign bit turned at compile time.
      emit('ld de,' + ((b.value ^ 0x8000) & 0xffff));
      if (swap) emit('ex de,hl', 'ld a,d', 'xor 128', 'ld d,a');
      else emit('ld a,h', 'xor 128', 'ld h,a');
      emit('or a', 'sbc hl,de');
      const less = m === 4 || m === 1;
      if (to === 'jump') return emit((less ? 'jp nc' : 'jp c') + ',FALSE');
      return emit('sbc a,a', ...(less ? [] : ['cpl']));
    }
    if (b.op === 'const') emit('ld de,' + (b.value & 0xffff));
    else if (b.op === 'load') emit('ld de,(' + name(b) + ')');
    else { emit('push hl'); gen(b); emit('pop de'); if (!swap) emit('ex de,hl'); }
    if (m === 2 || m === 5) {
      emit('or a', 'sbc hl,de');
      if (to === 'jump') return emit((m === 2 ? 'jp nz' : 'jp z') + ',FALSE');
      return emit('ld a,h', 'or l', 'sub 1', 'sbc a,a', ...(m === 5 ? ['cpl'] : []));
    }
    if (swap && (b.op === 'const' || b.op === 'load')) emit('ex de,hl');
    emit('ld a,h', 'xor 128', 'ld h,a', 'ld a,d', 'xor 128', 'ld d,a', 'or a', 'sbc hl,de');
    const less = m === 4 || m === 1;
    if (to === 'jump') return emit((less ? 'jp nc' : 'jp c') + ',FALSE');
    emit('sbc a,a', ...(less ? [] : ['cpl']));
  }

  const TRUTH_OPS = ['rel', 'not', 'and', 'or', 'xor'];
  // A step that can fail: a check, or an element, whose subscript AR_ONE
  // checks.
  const checked = n => n.check || n.guard || n.wroot || n.op === 'elem' || n.kids.some(checked);

  // The truth value n, -1 or 0, as 00h or FFh in A. Two are combined
  // through the stack, PUSH AF then POP DE, so D holds the left.
  function truthA(n) {
    const [a, b] = n.kids;
    if (n.op === 'rel') return relation(n, a, b, 'a');
    if (n.op === 'not') { truthA(a); return emit('cpl'); }
    if (TRUTH_OPS.includes(n.op)) {
      truthA(a);
      emit('push af');
      if (b.op === 'const') emit(b.value ? 'ld a,255' : 'xor a');
      else truthA(b);
      return emit('pop de', n.op + ' d');
    }
    gen(n); emit('ld a,l');
  }

  // An IF's condition: code that jumps to FALSE when n is zero. Its own
  // relation jumps on the flags, and AND of truth values tests each in
  // turn, when skipping the right one cannot skip an error.
  function cond(n) {
    const [a, b] = n.kids;
    if (n.op === 'rel') return relation(n, a, b, 'jump');
    if (n.op === 'and' && [a, b].every(k => TRUTH_OPS.includes(k.op) && truth(k)) && !checked(b)) { cond(a); return cond(b); }
    if (TRUTH_OPS.includes(n.op) && truth(n)) {
      // AND, OR, XOR and SBC A,A leave Z for A already.
      truthA(n);
      if (!/^(and d|or d|xor d|sbc a,a)$/.test(lines.at(-1))) emit('or a');
      return emit('jp z,FALSE');
    }
    gen(n);
    emit(...(truth(n) ? ['ld a,l', 'or a'] : ['ld a,h', 'or l']), 'jp z,FALSE');
  }

  // AND, OR or XOR of two words, byte by byte.
  function logic(n, a, b) {
    const op = n.op;
    gen(a);
    if (b.op === 'const') {
      const v = b.value & 0xffff;
      return emit('ld a,h', op + ' ' + (v >> 8), 'ld h,a', 'ld a,l', op + ' ' + (v & 255), 'ld l,a');
    }
    if (b.op === 'load') emit('ld de,(' + name(b) + ')');
    else { emit('push hl'); gen(b); emit('pop de'); }
    emit('ld a,h', op + ' d', 'ld h,a', 'ld a,l', op + ' e', 'ld l,a');
  }

  // Each value, then widened into C when a wide step takes it.
  function gen(n) {
    if (n.wide) genWide(n);
    else genWord(n);
    if (n.widen) emit('ld a,h', 'rla', 'sbc a,a', 'ld c,a');
    if (n.wroot) emit('ld a,h', 'rla', 'sbc a,a', 'cp c', 'jp nz,RANGEERR');
  }

  const negate24 = () => emit('xor a', 'sub l', 'ld l,a', 'ld a,0', 'sbc a,h', 'ld h,a', 'ld a,0', 'sbc a,c', 'ld c,a');

  // One step in C:HL. The right operand of + or - goes to A:DE: a literal
  // directly, a load with its sign extended, a computed value from C:HL
  // with the left one popped back.
  function genWide(n) {
    const [a, b] = n.kids;
    gen(a);
    if (n.op === 'neg') return negate24();
    if (n.op === 'mul') {
      let k = Math.log2(Math.abs(b.value));
      if (k >= 8) { emit('ld c,h', 'ld h,l', 'ld l,0'); k -= 8; }
      for (; k > 0; k--) emit('add hl,hl', 'rl c');
      if (b.value < 0) negate24();
      return;
    }
    if (b.op === 'const') emit('ld de,' + (b.value & 0xffff), 'ld a,' + ((b.value >> 16) & 0xff));
    else if (b.op === 'load') emit('ld de,(' + name(b) + ')', 'ld a,d', 'rla', 'sbc a,a');
    else { emit('push hl', 'push bc'); gen(b); emit('ex de,hl', 'ld a,c', 'pop bc', 'pop hl'); }
    if (n.op === 'add') emit('add hl,de', 'adc a,c', 'ld c,a');
    else emit('and a', 'sbc hl,de', 'ld e,a', 'ld a,c', 'sbc a,e', 'ld c,a');
  }

  function genWord(n) {
    const [a, b] = n.kids;
    if (n.guard) return guarded(n.guard);
    switch (n.op) {
      case 'load': emit('ld hl,(' + name(n) + ')'); return;
      case 'const': emit('ld hl,' + (n.value & 0xffff)); return;
      case 'neg':
        gen(a); negate();
        // Only -32768 negates to 8000h, and it is past a word.
        if (n.check) emit('ld a,h', 'xor 128', 'or l', 'jp z,RANGEERR');
        return;
      case 'add': case 'sub':
        if (b.op === 'const') return addConstant(n, a, n.op === 'add' ? b.value : -b.value);
        gen(a);
        if (b.op === 'load') emit('ld de,(' + name(b) + ')');
        else { emit('push hl'); gen(b); emit('pop de', ...(n.op === 'sub' ? ['ex de,hl'] : [])); }
        if (n.op === 'add') emit(...(n.check ? ['or a', 'adc hl,de', 'jp pe,RANGEERR'] : ['add hl,de']));
        else emit('or a', 'sbc hl,de', ...(n.check ? ['jp pe,RANGEERR'] : []));
        return;
      case 'mul':
        if (n.desc & RUNTIME_PRODUCT) {
          // HL * DE by I16MUL, which traps a product past a word.
          gen(a);
          if (b.op === 'load') emit('ld de,(' + name(b) + ')');
          else { emit('push hl'); gen(b); emit('pop de'); }
          return emit('call I16MUL');
        }
        return multiply(n, a, b.value);
      case 'idiv': return b.op === 'const' && isPowerOfTwo(b.value) ? divide(n, a, b.value) : runtime(n, a, b, 'I16IDV');
      case 'fdiv': return b.op === 'const' && isPowerOfTwo(b.value) ? divide(n, a, b.value, true) : runtime(n, a, b, 'I16DIV');
      case 'mod': return b.op === 'const' && isPowerOfTwo(b.value) ? modPower(n, a, b.value) : runtime(n, a, b, 'I16MOD');
      case 'elem':
        // The subscript to DE and the array's cell to HL; AR_ONE checks the
        // subscript and returns the element's address.
        if (a.op === 'const') emit('ld de,' + (a.value & 0xffff));
        else if (a.op === 'load') emit('ld de,(' + name(a) + ')');
        else { gen(a); emit('ex de,hl'); }
        return emit('ld hl,A_' + n.name.replace('%', ''), 'call AR_ONE', 'ld a,(hl)', 'inc hl', 'ld h,(hl)', 'ld l,a');
      case 'rel': case 'not': case 'and': case 'or': case 'xor':
        if (truth(n)) { truthA(n); return emit('ld l,a', 'ld h,a'); }
        if (n.op === 'not') { gen(a); return emit('ld a,h', 'cpl', 'ld h,a', 'ld a,l', 'cpl', 'ld l,a'); }
        return logic(n, a, b);
    }
    throw new Error('cannot lower ' + n.op);
  }

  function addConstant(n, a, c) {
    gen(a);
    if (n.check) return emit('ld de,' + (c & 0xffff), 'or a', 'adc hl,de', 'jp pe,RANGEERR');
    const m = c & 0xffff;
    if (m === 0) return;
    if (unsignedByte(a.desc) && unsignedByte(n.desc)) {
      // Both fit L, with H zero, so no carry reaches H.
      if (Math.abs(c) <= 2) return emit(...Array(Math.abs(c)).fill(c > 0 ? 'inc l' : 'dec l'));
      return emit('ld a,l', c > 0 ? 'add a,' + c : 'sub ' + -c, 'ld l,a');
    }
    addTo(c);
  }

  function multiply(n, a, c) {
    gen(a);
    if (c === 0) return emit('ld hl,0');
    if (!n.check) return multiplyBy(c);
    // y * 2^k fits a word when y is in -2^(15-k)..2^(15-k)-1, which is
    // H + 2^(7-k) below 2^(8-k). After a negation y = -x, and -32768,
    // whose negation stays 8000h, falls outside the window.
    if (c < 0) negate();
    const k = Math.log2(Math.abs(c));
    emit('ld a,h', 'add a,' + (1 << (7 - k)), 'cp ' + (1 << (8 - k)), 'jp nc,RANGEERR');
    multiplyBy(1 << k);
  }

  // HL \ DE or HL MOD DE by the runtime's I16IDV or I16MOD, which trap
  // a quotient of 32768 as ILLEGAL QUANTITY themselves. A divisor that is
  // not a literal is tested for zero first: DIVZERO is the DIVISION BY
  // ZERO hook.
  function runtime(n, a, b, routine) {
    gen(a);
    if (b.op === 'const') emit('ld de,' + (b.value & 0xffff));
    else if (b.op === 'load') emit('ld de,(' + name(b) + ')');
    else { emit('push hl'); gen(b); emit('pop de', 'ex de,hl'); }
    if (b.op !== 'const') emit('ld a,d', 'or e', 'jp z,DIVZERO');
    emit('call ' + routine);
  }

  // MOD by 2^k: the bits under 2^k with the dividend's sign. A dividend
  // never negative is masked; else, when it is negative and those bits
  // are not zero, the bits above are set.
  function modPower(n, a, c) {
    gen(a);
    const m = c - 1, ml = m & 0xff, mh = m >> 8, done = 'RM' + ++label;
    if (m === 0) return emit('ld hl,0');
    if (!signedOf(a.desc)) {
      if (mh) return emit('ld a,h', 'and ' + mh, 'ld h,a');
      return emit(...(ml === 0xff ? [] : ['ld a,l', 'and ' + ml, 'ld l,a']), 'ld h,0');
    }
    if (mh) return emit('ld a,h', 'and ' + mh, 'bit 7,h', 'ld h,a', 'jr z,' + done, 'or l', 'jr z,' + done, 'ld a,h', 'or ' + (~mh & 0xff), 'ld h,a', done + ':');
    if (ml === 0xff) return emit('bit 7,h', 'ld h,0', 'jr z,' + done, 'ld a,l', 'or a', 'jr z,' + done, 'dec h', done + ':');
    emit('ld a,l', 'and ' + ml, 'ld l,a', 'bit 7,h', 'ld h,0', 'jr z,' + done, 'or a', 'jr z,' + done, 'or ' + (~ml & 0xff), 'ld l,a', 'dec h', done + ':');
  }

  // \ by 2^k, or with floor, / stored in an integer, which needs no bias.
  function divide(n, a, c, floor = false) {
    if (!isPowerOfTwo(c)) throw Object.assign(new Error(), {reason: 'divisor ' + c + ' is not a power of two'});
    const k = Math.log2(c);
    gen(a);
    if (k === 0) return;
    if (!signedOf(a.desc)) {
      // A dividend that is never negative needs no bias: shift in zeros.
      if (unsignedByte(a.desc)) return emit(...(k >= 8 ? ['ld l,0'] : Array(k).fill('srl l')));
      if (k >= 8) return emit('ld l,h', 'ld h,0', ...Array(k - 8).fill('srl l'));
      return emit(...Array(k).fill(['srl h', 'rr l']).flat());
    }
    // A shift rounds down; \ truncates toward zero, so a negative
    // dividend first gains 2^k - 1.
    const bias = c - 1, skip = 'RB' + ++label;
    if (!floor) emit('bit 7,h', 'jr z,' + skip, ...(bias <= 3 ? Array(bias).fill('inc hl') : ['ld de,' + bias, 'add hl,de']), skip + ':');
    if (k >= 8) return emit('ld l,h', 'ld a,h', 'rla', 'sbc a,a', 'ld h,a', ...Array(k - 8).fill('sra l'));
    // A byte-sized dividend keeps H its sign through every shift of L.
    if (signedByte(a.desc)) return emit(...Array(k).fill('sra l'));
    emit(...Array(k).fill(['sra h', 'rr l']).flat());
  }

  try {
    if (condition) cond(root);
    else gen(root);
  } catch (e) {
    if (e.reason) return {reason: e.reason};
    throw e;
  }
  return {lines, checks};
}

// ---------------------------------------------------------------------------
// The whole pipeline for one assignment's value.

export function compile(text, options = {}) {
  const parsed = parse(text);
  if (!parsed.rpn) return {text, admitted: false, stage: 'parse', reason: parsed.reason};
  // A root / of integers stored in an integer is I16DIV's, rounded down.
  if (!options.condition && parsed.rpn.at(-1).op === 'div' && parsed.rpn.slice(0, -1).every(o => o.op !== 'div' && (o.op !== 'load' || o.kind === 'int'))) parsed.rpn[parsed.rpn.length - 1] = {op: 'fdiv'};
  const recorded = parsed.rpn;
  const first = analyze(recorded);
  const {rpn, log} = rewrite(recorded);
  const second = analyze(rpn);
  if (!second.facts) return {text, recorded, rpn, log, admitted: false, stage: 'analyze', reason: second.reason};
  const lowered = lower(rpn, second.facts, options);
  const base = {text, recorded, recordedFacts: first.facts, rpn, facts: second.facts, log};
  if (!lowered.lines) return {...base, admitted: false, stage: 'lower', reason: lowered.reason};
  return {...base, admitted: true, lines: lowered.lines, checks: lowered.checks};
}
