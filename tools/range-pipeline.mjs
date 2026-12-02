// Range analysis for compound integer expressions, on the host.
//
// An expression goes through four stages, each usable on its own:
//   parse     infix to a reverse Polish recording, with the native
//             parser's priorities: unary minus 125, * and / 123, \ 122,
//             + and - 119, left associative.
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
// refuses ranges that reach it.

export const WORD_MIN = -32768;
export const WORD_MAX = 32767;
export const F32_EXACT = 2 ** 24;

const WIDTH = 0x3f;
const MAY_BE_NEGATIVE = 0x40;
const WHOLE_NUMBER = 0x80;
const POWER_OF_TWO = 0x100;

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

const PRIORITY = {neg: 125, mul: 123, div: 123, idiv: 122, mod: 121, add: 119, sub: 119};
const BINARY = {'+': 'add', '-': 'sub', '*': 'mul', '/': 'div', '\\': 'idiv'};

// Return {rpn} or {reason} for an unsupported token or bad syntax. Values
// are {op:'load',name,kind} and {op:'const',value}; operators are
// {op:'neg'|'add'|'sub'|'mul'|'div'|'idiv'}.
export function parse(text) {
  const rpn = [], pending = [];
  let at = 0, valueDue = true;
  const reduce = () => {
    const op = pending.pop();
    if (op === '(') throw new Error('unmatched (');
    rpn.push({op});
  };
  try {
    for (;;) {
      while (text[at] === ' ') at++;
      const rest = text.slice(at);
      if (valueDue) {
        if (rest[0] === '(') { pending.push('('); at++; continue; }
        if (rest[0] === '-') { pending.push('neg'); at++; continue; }
        if (rest[0] === '+') { at++; continue; }
        let m = /^\d+/.exec(rest);
        if (m) {
          const value = Number(m[0]);
          if (value > WORD_MAX) return {reason: 'literal ' + value + ' is not a word'};
          rpn.push({op: 'const', value});
          at += m[0].length; valueDue = false; continue;
        }
        m = /^([A-Za-z][A-Za-z0-9]*)([%$]?)(\(?)/.exec(rest);
        if (!m) return {reason: 'unexpected ' + (rest[0] ?? 'end')};
        if (m[3]) return {reason: 'array ' + m[1] + m[2]};
        if (m[2] === '$') return {reason: 'string ' + m[1] + '$'};
        rpn.push({op: 'load', name: (m[1] + m[2]).toUpperCase(), kind: m[2] === '%' ? 'int' : 'f32'});
        at += m[1].length + m[2].length; valueDue = false; continue;
      }
      if (at >= text.length) break;
      if (rest[0] === ')') {
        while (pending.length && pending.at(-1) !== '(') reduce();
        if (!pending.length) return {reason: 'unmatched )'};
        pending.pop(); at++; continue;
      }
      const m = /^(MOD|[-+*/\\])/i.exec(rest);
      if (!m) return {reason: 'unexpected ' + rest[0]};
      const op = m[0].toUpperCase() === 'MOD' ? 'mod' : BINARY[m[0]];
      while (pending.length && pending.at(-1) !== '(' && PRIORITY[pending.at(-1)] >= PRIORITY[op]) reduce();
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

export const formatRpn = rpn => rpn.map(r => r.op === 'const' ? String(r.value) : r.op === 'load' ? r.name : r.op).join(' ');

// ---------------------------------------------------------------------------
// Reference: the current BAZC for one assignment to an integer.

// Return {value}, {error:'IQ'|'DIV0'} or {error:null, inexact:true} when an
// f32 intermediate could round. trace receives each operation's value.
export function reference(rpn, env, trace) {
  const stack = [];
  let inexact = false;
  const put = v => {
    v = zero(v);
    if (Math.abs(v) > F32_EXACT) inexact = true;
    stack.push(v);
    if (trace) trace.push(v);
  };
  for (const r of rpn) {
    if (r.op === 'load') put(env[r.name]);
    else if (r.op === 'const') put(r.value);
    else if (r.op === 'neg') put(-stack.pop());
    else {
      const b = stack.pop(), a = stack.pop();
      if (r.op === 'add') put(a + b);
      else if (r.op === 'sub') put(a - b);
      else if (r.op === 'mul') put(a * b);
      else if (r.op === 'idiv') {
        if (!inWord(a) || !inWord(b)) return {error: 'IQ', inexact};
        if (b === 0) return {error: 'DIV0', inexact};
        const q = Math.trunc(a / b);
        if (!inWord(q)) return {error: 'IQ', inexact};
        put(q);
      } else throw new Error('no reference for ' + r.op);
    }
  }
  const v = stack.pop();
  if (!inWord(v)) return {error: 'IQ', inexact};
  return {value: v, inexact};
}

// ---------------------------------------------------------------------------
// Analysis

// Return {facts} with one descriptor per operation, or {reason}.
export function analyze(rpn) {
  const facts = [], stack = [];
  // An entry's value is known for a literal, recovered from the recording,
  // and for its negation, which the parser records as a separate step.
  const literal = e => e.value !== undefined;
  const range = e => literal(e) ? [e.value, e.value] : bounds(e.desc);
  for (let at = 0; at < rpn.length; at++) {
    const r = rpn[at];
    let lo, hi, powerOfTwo = false, value;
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
    } else {
      const b = stack.pop(), a = stack.pop();
      const [al, ah] = range(a), [bl, bh] = range(b);
      if (r.op === 'add') [lo, hi] = [al + bl, ah + bh];
      else if (r.op === 'sub') [lo, hi] = [al - bh, ah - bl];
      else if (r.op === 'mul') {
        if (!literal(a) && !literal(b)) return {reason: 'product of two variables'};
        const corners = [al * bl, al * bh, ah * bl, ah * bh];
        [lo, hi] = [Math.min(...corners), Math.max(...corners)];
        powerOfTwo = powerOfTwoOf(a.desc) && powerOfTwoOf(b.desc);
      } else if (r.op === 'idiv') {
        if (!literal(b)) return {reason: 'variable divisor'};
        const c = b.value;
        if (c <= 0) return {reason: 'divisor ' + c};
        const l = Math.max(al, WORD_MIN), h = Math.min(ah, WORD_MAX);
        if (l > h) return {reason: 'dividend never a word'};
        [lo, hi] = [Math.trunc(l / c), Math.trunc(h / c)];
      } else if (r.op === 'div') return {reason: 'fractional division'};
      else return {reason: 'operator ' + r.op};
    }
    [lo, hi] = [zero(lo), zero(hi)];
    const desc = describe(lo, hi, powerOfTwo);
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
    else if (r.op === 'neg') stack.push(stack.pop());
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
      if (r.op !== 'add' && r.op !== 'mul') continue;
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
    if (r.op === 'neg') node.kids = [stack.pop()];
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
// allows the interval guard, host only, and wide the 24-bit region.
export function lower(rpn, facts, {guard = true, wide = true} = {}) {
  const root = tree(rpn, facts);
  root.narrowed = true;
  visit(root, n => { if (n.op === 'idiv') n.kids[0].narrowed = true; });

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
      case 'mul': return multiply(n, a, b.value);
      case 'idiv': return divide(n, a, b.value);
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

  function divide(n, a, c) {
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
    emit('bit 7,h', 'jr z,' + skip, ...(bias <= 3 ? Array(bias).fill('inc hl') : ['ld de,' + bias, 'add hl,de']), skip + ':');
    if (k >= 8) return emit('ld l,h', 'ld a,h', 'rla', 'sbc a,a', 'ld h,a', ...Array(k - 8).fill('sra l'));
    // A byte-sized dividend keeps H its sign through every shift of L.
    if (signedByte(a.desc)) return emit(...Array(k).fill('sra l'));
    emit(...Array(k).fill(['sra h', 'rr l']).flat());
  }

  try {
    gen(root);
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
