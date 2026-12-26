// Edits of any row, judged against TAS. Each case is a program and a list of
// changes. A change is typed on the matrix, and the same change is made to
// the program's source. Esc then binds the project, and memory must hold
// the bytes TAS makes of the changed source. At the end the pair is saved:
// its COM must be that assembly, and its TBG must mean the same as that
// assembly's: the same statements in the same order, with the same names,
// values, kinds of label and index. The pair must then open cold and stay
// as it is. asks holds lists that Save takes or refuses.
//
//   node test/projects.mjs rows NAME
//
// LOG=1 prints every screen. FAULT refuses each transfer of the first
// change in turn instead.
import assert from 'node:assert/strict';
import { inEditor } from './built.mjs';
import { writeSource } from './model/facts.mjs';
import { readTbg4, toSource } from './model/tbg4.mjs';

const org = '  ORG $0100\n';
// Data, equates and references, so that each change moves or alters
// something another row names.
const rich = `COUNT     EQU   3
LIMIT     EQU   COUNT+4
${org}START:
  ld a,(FLAG)
  ld b,COUNT
  ld hl,MSG
LOOP:
  call PUT
  inc hl
  djnz LOOP
  ld de,LIMIT*2+LOOP-START
  jr DONE
PUT:
  ld a,(hl)
  ret
DONE:
  ld bc,TABLE+2
  ret
FLAG:     DB    1
MSG:      DB    "HELLO"
          DB    13,10,0
TABLE:    DW    START,MSG,LIMIT
LAST:     DB    $FF
`;
// A change: [how, the Edit row to find, what is typed there, the source
// line it stands for, the lines that take its place].
const put = (at, typed, line, ...want) => ({ how: 'put', at, typed, line, want });
const above = (at, typed, line, ...want) => ({ how: 'above', at, typed, line, want: [...want, line] });
const below = (at, typed, line, ...want) => ({ how: 'end', at, typed, line, want: [line, ...want] });
const cut = (at, line, rows = 1, ...want) => ({ how: 'cut', at, rows, line, want });

// A line LIVE refuses when it is typed.
const no = s => ({ ...s, no: true });

// ROWS rows from AT copied or cut, and pasted above the row TO, where the
// source line PLACE is. A paste keeps an expression's value, not its text.
const paste = key => (at, line, rows, to, place, ...want) => ({ how: 'paste', key, at, rows, line, to, place, want });
const copy = paste('C'), move = paste('X');

// Private names, two alike in two scopes.
const scopes = `${org}START:
  ld b,3
.loop:
  inc a
  djnz .loop
  ld hl,NEXT
  ret
NEXT:
  ld b,4
.loop:
  dec a
  jr z,.out
  djnz .loop
.out:
  jr NEXT
`;
// START, a body and LAST, for a project of some size.
const long = body => `${org}START:
  ld b,2
  call LAST
  ret
${body}LAST:
  inc a
  ret
`;

const cases = {
  // One row fewer than LIVE holds, with the ORG.
  LARGE: [long('  nop\n'.repeat(9207)), []],
  // Several records of each working file.
  TWOK: [long(Array.from({ length: 500 }, (_, i) => `${i % 16 ? '.' : ''}D${i}:\n  ld (${i % 2 ? 'START' : 'LAST'}),bc\n`).join('')), []],
  // checkFaulty: a change that a later row cannot take, an operand, an
  // equate, a reserve and a name an equate loses. Each has its own equate.
  FAULTY: [`COLS      EQU   24
ROWS      EQU   24
GONE      EQU   24
SIZE      EQU   24
LESS      EQU   24
STEP      EQU   100/ROWS
USED      EQU   100/GONE
${org}START:
  ld hl,1+START/COLS
  ld a,LESS-20
  ld hl,STEP
  ld de,USED
  ld bc,LAST
  ret
ROOM:     DS    SIZE*1
LAST:     DB    1
`, []],
  POINTS: [rich, []],
  RANGE: [`COUNT     EQU   3
${org}START:
  jr TARGET
${'  DB 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16\n'.repeat(7)}  DB 1,2,3,4,5,6,7,8
TARGET:
  ld a,COUNT
  ret
`, []],
  REFUSE: [`COUNT     EQU   3
${org}START:
  ld a,(FLAG)
  ret
FLAG:     DB    1
BIG:      DS    300
TAIL:     DB    9
`, []],
  // Equates and then labels, which fill the slots past 1,024.
  SYMLIM: [`${Array.from({ length: 1000 }, (_, i) => `S${String(i).padStart(4, '0')}     EQU   ${i}`).join('\n')}
${org}START:
  ld a,1
  ld b,1
${Array.from({ length: 342 }, (_, i) => `S${1000 + i}:\n  nop\n`).join('')}  jp START
`, []],
  REFLIM: [`${org}START:
  ret
${'  DW START,START,START,START,START,START,START,START,START,START,START,START,START,START,START\n'.repeat(546)}  DW START
`, []],
  // Expressions that compile to 2,304 bytes, all the room there is, and to
  // one more. Each is 12 bytes, and 13 with a complement.
  EXPFULL: [`${org}START:
${'  ld hl,1+START*1\n'.repeat(192)}LAST:
  ret
`, []],
  EXPOVER: [`${org}START:
${'  ld hl,1+START*1\n'.repeat(191)}  ld hl,1+START*~1
LAST:
  ret
`, []],
  // JR reaches 127 bytes on and DJNZ 128 back, and not one more.
  EDGE: [`${org}START:
  jr FAR
BACK:
${'  DB 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16\n'.repeat(7)}  DB 1,2,3,4,5,6,7,8,9,10,11,12
FAR:
  nop
  djnz BACK
LAST:
  ret
`, []],
  // The jump that named a private first goes, and a new scope begins
  // between it and the private.
  RESCOPE: [scopes, [
    cut('JR Z,OUT', '  jr z,.out'),
    above('OUT:', 'EXTRA: LDIR', '.out:', 'EXTRA:', '  ldir'),
  ]],
  OTHER: [`${org}START:
.v:
  nop
  ld hl,0+(.v-START)*2+START
NEXT:
  nop
.v:
  nop
  ld de,.v
  ret
`, []],
  HERE2: [`COUNT     EQU   3
${org}START:
  ld a,COUNT*2
  nop
LOOP:
  djnz LOOP
  ret
TABLE:    DW    LOOP
LAST:     DB    1
`, []],
  // Every operator and a private name, worked again as rows about them change.
  OPERATE: [`ROWS      EQU   24
MASK      EQU   ROWS*2|1
${org}START:
  jr BEGIN
TABLE:    DB    ROWS>>1,'z'-ROWS
          DW    TABLE % 100,~START&$FF00
BEGIN:
  ld a,ROWS % 5
.step:
  ld hl,TABLE-START<<3
  ld bc,0+(MASK<<8)/ROWS^'A'
.end:
  ld de,1+(.end-.step)*MASK
  ld a,LOW(TABLE)^HIGH(TABLE)
  ret
`, [
    put('ROWS EQU', 'ROWS EQU 7', 'ROWS EQU 24', 'ROWS EQU 7'),
    above('LD BC,', 'NOP', "ld bc,0+(MASK<<8)/ROWS^'A'", '  nop'),
    cut('LD HL,', 'ld hl,TABLE-START<<3'),
    above('LD A,', 'LD BC,1234', 'ld a,ROWS % 5', '  ld bc,$1234'),
    above('DB', 'DB 1,2,3', "TABLE: DB ROWS>>1,'z'-ROWS", '  DB 1,2,3'),
    put('ROWS EQU', 'ROWS EQU 28', 'ROWS EQU 7', 'ROWS EQU 40'),
  ]],
  // Rows copied and moved, with labels, data and references.
  PASTED: [rich, [
    copy('LD HL,MSG', 'ld hl,MSG', 1, 'JR DONE', 'jr DONE', '  ld hl,MSG'),
    move('LD A,(HL', 'ld a,(hl)', 2, 'LD A,(FLAG', 'ld a,(FLAG)', '  ld a,(hl)', '  ret'),
    move('DB "HELLO"', 'MSG: DB "HELLO"', 2, 'DB 01', 'FLAG: DB 1', 'MSG:', '  DB "HELLO"', '  DB 13,10,0'),
    move('LOOP:', 'LOOP:', 4, 'LD B,COUNT', 'ld b,COUNT', 'LOOP:', '  call PUT', '  inc hl', '  djnz LOOP'),
  ]],
  // One row for one row, of the same length and of others.
  RICH: [rich, [
    put('DB 01', 'FLAG: DB 2', 'FLAG: DB 1', 'FLAG: DB 2'),
    put('COUNT EQU', 'COUNT EQU 5', 'COUNT EQU 3', 'COUNT EQU 5'),
    put('DB "HELLO"', 'MSG: DB "jello"', 'MSG: DB "HELLO"', 'MSG: DB "jello"'),
    put('LD B,', 'LD B,LIMIT', 'ld b,COUNT', '  ld b,LIMIT'),
    put('DW START', 'TABLE: DW LOOP,MSG+1,7', 'TABLE: DW START,MSG,LIMIT', 'TABLE: DW LOOP,MSG+1,7'),
  ]],
};
// Names LIVE shows by others: FACE_, P1, B1_, ADD_ and HL1.
cases.SHOWN = [`FACE      EQU   10
P         EQU   3
HL        EQU   4
B1        EQU   7
${org}START:
  ld hl,1+P*2
  ld de,1+B1*2
ADD:
  nop
  ld bc,ADD-START
  ld a,2*(HL)
  ld bc,1+FACE*2
  ret
`, []];
// Private names alike in two scopes, equates and labels.
cases.EQUTWINS = [`${org}START:
.x        EQU   5
  nop
NEXT:
  ld a,1
.x        EQU   6
  ld hl,1+.x*2
  ret
LAST:
.x:
  jr .x
`, []];
// A project built with TAS's /C keeps its %IF lines.
cases.IFS = [`; A program.
SIZE      EQU   6        ; how many
WIDE      EQU   9
${org}START:                   ; in
  ld b,SIZE              ; count
.loop:
  djnz .loop             ; round
%IF SIZE-4
  inc a                  ; big
%ELSE
  dec a                  ; small
%ENDIF
  ld c,WIDE
%IF .loop-START==2
  inc c
%ENDIF
  ret                    ; done
; the end
`, []];
cases.IFHERE = [`FACE      EQU   10
MINUS     EQU   -1
${org}START:
  ld b,3
  ld c,4
%IF $-START==4
  inc a
%ENDIF
%IF FACE==10
  inc b
%ENDIF
%IF MINUS
  inc c
%ENDIF
  ret
`, []];
// Each operator with a name after it, and % before the digits of a number.
cases.IFOPS = [`${Array.from('123456789', n => 'N' + n + '        EQU   ' + (n === '9' ? 5 : 1)).join('\n')}
SPARE     EQU   1
CODE      EQU   5
${org}START:
  ld a,1
%IF (N1*N2/N3<<N4>>N5&N6^~N7|N8)%N9
  inc a
%ENDIF
%IF %101-N9%%11+1==4
  inc b
%ENDIF
  ld b,SPARE
  ld hl,9%CODE*2
  ret
`, []];
// Conditions in an arm that TAS skips may use what is below, or nothing.
cases.IFDEAD = [`${org}START:
  ld b,7
%IF 0
%IF LATER
  dec b
%ENDIF
%IF .none
  dec b
%ENDIF
%ENDIF
LATER:
  ret
`, []];
// A private name is never an operation to TAS.
cases.PRIVOP = [`${org}START:
  nop
.end      EQU   6
  ld b,.end
  ret
`, []];
// Built with /C.
export const noted = new Set(['IFS', 'IFHERE', 'IFOPS', 'IFDEAD']);
// Names that TAS reads as something else.
cases.WORDS = [`P         EQU   3
B         EQU   5
${org}START:
  nop
  ld a,0+B
  ld a,0+P
ADD:
  ret
`, []];
export const sources = Object.fromEntries(Object.entries(cases).map(([n, [s]]) => [n, s]));

const plainly = s => s.trim().replace(/\s+/g, ' ');

/** What a pair says, whatever its order of names, its layout and its files. */
export function meaning(com, tbg) {
  const t = readTbg4(tbg), s = toSource(t, com), up = x => x?.replace(/[A-Za-z_.][\w.]*/g, w => w.toUpperCase());
  const statements = [];
  for (const o of s.order) {
    const a = o.statement;
    if (!a) continue;
    const prior = statements.at(-1);
    const row = {
      address: a.address, length: a.length, kind: a.kind, label: up(a.label?.name),
      text: up([a.equate && a.equate.name + '=' + a.equate.text + '=' + a.equate.value, a.mnemonic, a.countText, a.fillText, a.alignText, a.valueText,
        ...(a.exprs ?? a.items ?? []).map(f => f.offset + ':' + (f.string ? JSON.stringify(f.string) : f.text ?? (f.name ? f.form + ' ' + f.name + ' ' + f.addend : f.value)))].filter(x => x !== undefined && x !== null).join(' ')),
    };
    // A label alone and the statement after it are one statement.
    if (prior?.kind === 'label' && !row.label && row.length) {
      prior.kind = row.kind; prior.length = row.length; prior.text = row.text;
    } else statements.push(row);
  }
  const name = (list, n) => list[n].name.toUpperCase();
  const flat = list => list.map(n => [n.name.toUpperCase(), n.value, n.label, n.data, n.negative].join(' ')).sort();
  return {
    origin: t.origin, end: t.end, statements, names: flat(t.names), privates: flat(t.privates),
    labels: t.labels.map(l => l.address.toString(16) + ' ' + name(l.private ? t.privates : t.names, l.number)).sort(),
  };
}

const CTRL = 1, SHIFT = 0;

/** Make one change on the matrix, up to the key that ends it. LAST presses that key. */
function make(c, x, { how, key, at, typed, rows: n, to }, last = k => x.tap(...k)) {
  const { keys: { Y, UP, DOWN, ENTER, BS } } = c;
  const say = l => process.env.LOG && console.log(l, JSON.stringify(x.screen()));
  // From the top: Up stops on the first row.
  for (let was; was !== x.screen();) { was = x.screen(); x.tap(UP); x.tap(UP); }
  if (at) x.seek(at);
  say(how + ' ' + at);
  if (how === 'paste') {
    for (let i = 1; i < n; i++) x.tap(DOWN, SHIFT);
    x.tap(key.charCodeAt(0) - 29, CTRL);
    if (/End run/.test(x.screen())) x.tap(Y);
    say('taken ' + key);
    for (let was; was !== x.screen();) { was = x.screen(); x.tap(UP); x.tap(UP); }
    x.seek(to);
    last(['V'.charCodeAt(0) - 29, CTRL]);
  } else if (how === 'cut') {
    for (let i = 1; i < n; i++) x.tap(DOWN, SHIFT);
    last(n > 1 ? [BS] : ['Y'.charCodeAt(0) - 29, CTRL]);
  } else {
    if (how === 'end') for (let was; was !== x.screen();) { was = x.screen(); x.tap(DOWN); }
    x.tap(ENTER, how === 'above' ? CTRL : undefined);
    if (how === 'put') for (let i = 0; i < 40; i++) x.tap(BS);
    x.type(typed);
    last([UP]);
  }
  if (/End run/.test(x.screen())) x.tap(Y);
  say('after ' + (typed ?? 'cut'));
}
/** The same change to the source. */
function changed(source, { how, key, line, rows: n, want, place }) {
  const lines = source.split('\n'), same = l => plainly(l) === plainly(line);
  const i = how === 'end' ? lines.findLastIndex(same) : lines.findIndex(same);
  assert(i >= 0, 'source line ' + line);
  if (how === 'paste') {
    if (key === 'X') lines.splice(i, n);
    lines.splice(lines.findIndex(l => plainly(l) === plainly(place)), 0, ...want);
  } else lines.splice(i, how === 'cut' ? n : 1, ...want);
  return lines.join('\n');
}
const called = s => s.typed ?? s.how + ' ' + s.at;
const top = (x, UP) => { for (let was; was !== x.screen();) { was = x.screen(); x.tap(UP); x.tap(UP); } };

// Breakpoints before (0100), on (0103) and after (0105) edited rows in RICH.
// Same-length edits keep all three; layout changes clear them and X05.
async function checkPoints(c) {
  const { session, image, tbg, pair, padded, text, tas, rootName, pointRecord, keys: { E, ESC, S, Y, UP, DOWN, ENTER, BS } } = c;
  const SPACE = 13;
  let x = session(false);
  const table = () => Buffer.from(x.ram.subarray(x.da('BPTAB'), x.da('BPTAB') + 16)).toString('hex');
  x.open();
  // Set breakpoints at 0100 (LD A,(FLAG)), 0103 (LD B,COUNT) and 0105 (LD HL,MSG).
  x.tap(SPACE);
  x.tap(DOWN); x.tap(SPACE);
  x.tap(DOWN); x.tap(SPACE);
  const three = table();
  assert.equal(three.slice(0, 12), '000103010501', 'three breakpoints set: ' + three);
  // Same-length edit on 0103 (rich project with symbolic field -> apAdd).
  assert.equal(x.key('E', E), 'edit');
  top(x, UP);
  x.seek('LD B,COUNT');
  x.tap(ENTER);
  for (let i = 0; i < 20; i++) x.tap(BS);
  x.type('LD B,LIMIT');
  x.tap(UP);
  if (/End run/.test(x.screen())) x.tap(Y);
  assert.doesNotMatch(x.screen(), /Error|not supported|failed/i);
  assert.equal(x.key('Esc', ESC), 'debug');
  assert.equal(table(), three, 'same-length rich edit keeps all three breakpoints');
  assert.notEqual(pointRecord(), 'none', 'X05 kept after same-length edit');
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  x.quit();
  x = session(true);
  x.open();
  assert.equal(table(), three, 'all three breakpoints survive cold reopen');
  // Changed-length edit: insert NOP above 0103 LD B,LIMIT.
  assert.equal(x.key('E', E), 'edit');
  top(x, UP);
  x.seek('LD B,LIMIT');
  x.tap(ENTER, CTRL);
  x.type('NOP');
  x.tap(UP);
  if (/End run/.test(x.screen())) x.tap(Y);
  assert.doesNotMatch(x.screen(), /Error|not supported|failed/i);
  assert.equal(x.key('Esc', ESC), 'debug');
  assert.equal(table(), '0'.repeat(32), 'changed-length edit clears all breakpoints');
  assert.equal(pointRecord(), 'none', 'X05 removed after layout change');
  // Set a fresh breakpoint at 0104 (LD B,LIMIT) and save.
  x.tap(DOWN); x.tap(DOWN);
  x.tap(SPACE);
  const after = table();
  assert.equal(after.slice(0, 4), '0401', 'fresh breakpoint at 0104: ' + after);
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  const edited = text(image, tbg).replace('ld b,COUNT', 'nop\n  ld b,LIMIT');
  const [com, want] = await tas({ [rootName]: edited }, rootName, 'EDITED');
  const saved = pair();
  assert.deepEqual(saved[0], padded(com), 'COM matches TAS');
  assert.deepEqual(meaning(com, saved[1]), meaning(com, want), 'TBG matches TAS');
  x.quit();
  x = session(true);
  x.open();
  assert.equal(table(), after, 'fresh breakpoint survives cold reopen');
  x.quit();
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows POINTS');
}

// Branch going out of range: refused on Esc with the faulty branch selected;
// both fixing it (JP TARGET) and discarding (Y) recover cleanly.
async function checkRange(c) {
  const { session, image, tbg, pair, padded, text, tas, rootName, keys: { E, ESC, S, R, Y, N, UP, ENTER, BS } } = c;
  const pushOut = x => {
    assert.equal(x.key('E', E), 'edit');
    top(x, UP);
    x.seek('TARGET:');
    x.tap(ENTER, CTRL);
    x.type('DB 1,2,3,4,5,6,7,8,9,10');
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|not supported|failed/i);
    // Esc must refuse and ask to discard with out of range visible.
    assert.equal(x.key('Esc', ESC, undefined, { ask: /Y\/N/ }), 'edit');
    assert.match(x.screen(), /range/i, 'out of range diagnostic: ' + JSON.stringify(x.screen()));
  };
  // Path B first (before Save mutates the card): push out of range and discard (Y).
  const z = session(false);
  z.open();
  const orig = Buffer.from(z.ram.subarray(256, 256 + image.length));
  pushOut(z);
  assert.equal(z.key('discard', Y, undefined, { cap: 3e9 }), 'debug');
  assert.deepEqual(Buffer.from(z.ram.subarray(256, 256 + image.length)), orig, 'memory after discard');
  z.quit();
  // Path A: keep edits (N), replace JR TARGET with JP TARGET, Esc, save and reopen.
  const x = session(false);
  x.open();
  pushOut(x);
  x.tap(N);
  assert.match(x.screen(), /JR TARGET/, 'faulty branch selected: ' + JSON.stringify(x.screen()));
  x.tap(ENTER);
  for (let i = 0; i < 20; i++) x.tap(BS);
  x.type('JP TARGET');
  x.tap(UP);
  assert.doesNotMatch(x.screen(), /Error|not supported|failed/i);
  assert.equal(x.key('Esc', ESC), 'debug');
  const edited = text(image, tbg).replace('jr TARGET', 'jp TARGET').replace('TARGET:', '  DB 1,2,3,4,5,6,7,8,9,16\nTARGET:');
  const [com, want] = await tas({ [rootName]: edited }, rootName, 'EDITED');
  assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, 'memory after fix');
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  const saved = pair();
  assert.deepEqual(saved[0], padded(com), 'saved COM');
  assert.deepEqual(meaning(com, saved[1]), meaning(com, want), 'saved TBG');
  assert.equal(x.key('reload', R), 'debug');
  assert.equal(x.key('reload', Y, undefined, { cap: 3e9 }), 'debug');
  x.quit();
  const y = session(true);
  y.open();
  assert.equal(y.key('E', E), 'edit');
  assert.equal(y.key('Esc', ESC), 'debug');
  y.quit();
  assert.deepEqual(pair(), saved);
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows RANGE');
}

// A change that a later row cannot take is a fault of that row on Esc. Y
// discards, and N keeps the change until another value mends it.
async function checkFaulty(c) {
  const { session, image, tbg, pair, padded, text, tas, rootName, keys: { E, ESC, S, Y, N, UP, ENTER, BS } } = c;
  const x = session(false), before = pair(), memory = () => Buffer.from(x.ram.subarray(256, 256 + image.length));
  const type = (at, typed) => {
    top(x, UP);
    x.seek(at);
    x.tap(ENTER);
    for (let i = 0; i < 20; i++) x.tap(BS);
    x.type(typed);
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|not supported|failed/i);
  };
  const refused = (message, row, answer) => {
    assert.equal(x.key('Esc', ESC, undefined, { ask: /Y\/N/ }), 'edit');
    assert.match(x.screen(), message, 'the cause');
    assert.match(x.screen(), row, 'the row at fault');
    return x.key('answer', answer, undefined, { cap: 3e9 });
  };
  x.open();
  const start = memory();
  let source = text(image, tbg);
  assert.equal(x.key('E', E), 'edit');
  type('COLS EQU', 'COLS EQU 0');
  assert.equal(refused(/range/i, /~LD HL,/, Y), 'debug', 'discarded');
  assert.deepEqual(memory(), start, 'memory after discard');
  assert.deepEqual(pair(), before);
  assert.equal(x.key('E', E), 'edit');
  for (const [at, typed, message, row, bad, mended, value] of [
    ['COLS EQU', 'COLS EQU 0', /range/i, /~LD HL,/, 'COLS EQU', 'COLS EQU 10', 16],
    ['ROWS EQU', 'ROWS EQU 0', /range/i, /~STEP EQU/, 'ROWS EQU', 'ROWS EQU 10', 16],
    ['GONE EQU', 'OTHER EQU 18', /undefined/i, /~USED EQU/, 'OTHER EQU', 'GONE EQU 10', 16],
    ['SIZE EQU', 'SIZE EQU 19', /range/i, /~DB 00,00/, 'SIZE EQU', 'SIZE EQU 18', 24],
    ['LESS EQU', 'LESS EQU 13', /range/i, /~LD A,/, 'LESS EQU', 'LESS EQU 18', 24],
  ]) {
    type(at, typed);
    refused(message, row, N);
    type(bad, mended);
    source = source.replace(new RegExp('(' + at.replace(' ', ' +') + ' +)24', 'i'), '$1' + value);
  }
  assert.equal(x.key('Esc', ESC), 'debug', JSON.stringify(x.screen()));
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  const [com, want] = await tas({ [rootName]: source }, rootName, 'EDITED'), saved = pair();
  assert.deepEqual(saved[0], padded(com));
  assert.deepEqual(meaning(com, saved[1]), meaning(com, want));
  x.quit();
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows FAULTY');
}

// Save the project. If it says it did, TAS must take the source it saved and
// make the same COM of it, and with COLD the pair must open again with nothing
// carried over. If it did not, the pair must be as it was. True if it was saved.
async function kept(c, x, label, cold = true) {
  const { session, card, pair, text, tas, rootName, keys: { E, ESC, S } } = c, before = pair();
  assert.equal(x.key('save', S, undefined, { handoff: true, quiet: true }), 'debug', label);
  const saved = pair(), said = x.screen();
  if (!/Project saved/.test(said)) {
    assert.match(said, /Save failed|Cut off|Too late|Twice|%IF uses|TAS word/, label);
    assert.deepEqual(saved, before, 'the pair after a refused save, ' + label);
    return false;
  }
  const t = readTbg4(saved[1]), com = saved[0].subarray(0, t.end - t.origin), code = Buffer.from(x.ram.subarray(256, 256 + com.length));
  assert.deepEqual(Buffer.from(com), code, 'the COM saved is what memory holds, ' + label);
  const source = text(com, saved[1]);
  let built;
  try { built = await tas({ [rootName]: source }, rootName, 'KEPT'); } catch (e) {
    assert.fail(`TAS refuses the source saved, ${label}: ${e.message.split('\n')[0]}\n${source}`);
  }
  assert.deepEqual(built[0], Buffer.from(com), 'TAS builds the same COM, ' + label);
  assert.deepEqual(meaning(com, built[1]), meaning(com, saved[1]), 'TAS writes the same TBG, ' + label);
  if (!cold) return true;
  // X goes on after this with its own working files.
  const held = Buffer.from(card), y = session(true);
  y.open();
  assert.equal(y.key('E', E, undefined, { quiet: true }), 'edit', 'opens cold, ' + label);
  assert.equal(y.key('Esc', ESC, undefined, { quiet: true }), 'debug', label);
  assert.deepEqual(Buffer.from(y.ram.subarray(256, 256 + com.length)), code, 'memory when opened cold, ' + label);
  y.quit();
  assert.deepEqual(pair(), saved, 'the pair opened cold, ' + label);
  held.copy(card);
  assert.deepEqual(y.m.violations, []);
  return true;
}

// Each list of changes, whether LIVE saves them, and what it says if not.
// A third item is the changes that undo a refused list, without a reload.
// The lists that are saved come last, for each of those starts LIVE again.
const asks = {
  OTHER: [
    [[cut('NEXT:', ''), above('LD HL,', 'NEXT:', '')], /Cut off/],
    [[cut('NEXT:', '')], /Cut off/],
    [[cut('NEXT:', ''), above('LD DE,', 'NEXT:', '')], /Cut off/],
    [[cut('LD HL,', ''), above('NOP', 'FIRST: NOP', '')]],
  ],
  SHOWN: [
    [[cut('FACE_ EQU', ''), below('RET', 'FACE_ EQU 0A', '')], /Too late: +FACE_/],
    [[cut('P1 EQU', ''), below('RET', 'P1 EQU 3', '')], /Too late: +P1/],
    [[cut('ADD_:', ''), below('RET', 'ADD_: NOP', '')], /Too late: +ADD_/],
    [[cut('LD BC,', ''), cut('ADD_:', ''), above('RET', 'ADD_:', '')]],
  ],
  EQUTWINS: [
    [[move('X EQU', '', 1, 'LD A,', '')], /Twice: +X/],
    [[cut('X EQU', ''), above('LD A,', 'X: NOP', '')], /Twice: +X/],
    [[cut('JR X2', ''), cut('X2:', ''), above('LD A,', 'X2 EQU 5', '')], /Twice: +X/],
    [[cut('LD HL,', ''), cut('X1 EQU', ''), move('X EQU', '', 1, 'RET', '')]],
    [[cut('X EQU', ''), above('NOP', 'X EQU 7', '')]],
  ],
  IFS: [
    [[put('SIZE EQU', 'SIZE EQU 4', '')], /%IF uses: +SIZE/],
    [[cut('LD B,', ''), cut('SIZE EQU', '')], /%IF uses: +SIZE/],
    [[above('LD B,', 'NOP', '')], /%IF uses: +LOOP/],
    [[put('WIDE EQU', 'WIDE EQU 8', ''), above('INC A', 'NOP', '')]],
    [[cut('INC A', ''), above('RET', 'LD D,SIZE', '')]],
  ],
  IFHERE: [
    [[above('LD B,', 'NOP', '')], /%IF uses: +\$/],
    [[above('INC A', 'NOP', '')]],
    [[put('FACE_ EQU', 'FACE_ EQU 0B', '')], /%IF uses: +FACE_/],
  ],
  IFOPS: [
    ...Array.from('159', n => [[put(`N${n} EQU`, `N${n} EQU 3`, '')], new RegExp('%IF uses: +N' + n), [put(`N${n} EQU`, `N${n} EQU ${n === '9' ? 5 : 1}`, '')]]),
    [[put('SPARE EQU', 'SPARE EQU 3', '')]],
    [[cut('CODE EQU', ''), above('RET', 'CODE EQU 5', '')], /Too late: +CODE/],
  ],
  IFDEAD: [
    [[above('RET', 'NOP', ''), above('LD B,', 'NOP', '')]],
  ],
  PRIVOP: [
    [[put('END EQU', 'END EQU 7', '')]],
    [[no(above('RET', 'ORG EQU 7', ''))]],
  ],
  // What is typed is refused at once, and what is saved is TAS's too.
  WORDS: [
    [['IXH: INC A', 'IXL:', 'IYH EQU 5', 'LD HL,IXH', 'P: NOP', 'HL EQU 5', 'NZ:', 'LD A,P+1', 'DW SP',
      ...['ORG', 'EQU', 'ALIGN', 'INC'].map(n => n + ' EQU 5'),
    ].map(t => no(above('NOP', t, '')))],
    [[above('NOP', 'LOW EQU 5', ''), above('RET', 'LD A,LOW', ''), above('NOP', 'EQU: INC A', ''), above('RET', 'JP EQU', ''),
      above('NOP', 'ORG: INC A', ''), above('RET', 'CALL ORG', ''), above('RET', 'INC1 EQU 5', ''), above('RET', 'DB P1,B_', ''), above('RET', 'JP ADD_', '')]],
    [[above('NOP', 'LOW: INC A', ''), above('RET', 'LD HL,LOW', ''), above('RET', 'LD HL,LOW+3', ''), put('P1 EQU', 'P1 EQU 4', ''), put('B_ EQU', 'B_ EQU 6', '')]],
    [[above('RET', 'LD C,B_', '')], /TAS word: +B_/],
    [[above('RET', 'JP P1', '')], /TAS word: +P1/],
    [[cut('ADD_:', ''), above('RET', 'ADD_ EQU 5', '')], /TAS word: +ADD_/],
  ],
};
async function checkAsk(c) {
  const { name, session, pair, keys: { E, ESC, R, Y } } = c, first = pair();
  const refused = asks[name].filter(([, message]) => message), taken = asks[name].filter(([, message]) => !message);
  let x, undo;
  for (const [list, message, back] of [...refused, ...taken]) {
    const label = name + ' ' + list.map(called).join(', ').slice(0, 200);
    if (!x) {
      c.restore(first);
      x = session(true);
      x.open();
    }
    assert.equal(x.key('E', E, undefined, { quiet: true }), 'edit', label);
    for (const s of [...undo ?? [], ...list]) {
      make(c, x, s);
      if (s.no) {
        assert.match(x.screen(), /Error/, called(s) + ' was taken');
        x.tap(ESC);
      } else assert.doesNotMatch(x.screen(), /Error|not supported|failed|full|room/i, called(s));
    }
    assert.equal(x.key('Esc', ESC, undefined, { quiet: true }), 'debug', label + JSON.stringify(x.screen()));
    if (list.every(s => s.no)) {
      assert.deepEqual(pair(), first);
      continue;
    }
    assert.equal(await kept(c, x, label, false), !message, label + JSON.stringify(x.screen()));
    if (message) assert.match(x.screen(), message, label);
    console.log('ok', label, message ? 'refused' : 'saved');
    undo = back;
    if (message && !back) {
      assert.equal(x.key('reload', R, undefined, { quiet: true }), 'debug');
      assert.equal(x.key('reload', Y, undefined, { quiet: true, cap: 3e9 }), 'debug');
    }
    if (!message) {
      x.quit();
      assert.deepEqual(x.m.violations, []);
      x = undefined;
    }
  }
  if (x) x.quit();
  c.restore(first);
  console.log('PASS rows', name);
}

// $ typed is the place of its row, or of its item in a row of data, and
// still is when rows above it come and go, here and after a cold reopen.
async function checkHere(c) {
  const { session, image, tbg, text, tas, rootName, keys: { E, ESC, UP } } = c;
  let edited = text(image, tbg), x = session(false);
  const last = edited.trim().split('\n').at(-1);
  const plan = [
    [above('RET', 'JP $', 'ret', '  jp $'), above('RET', 'LD HL,$+3', 'ret', '  ld hl,$+3'), above('RET', 'LD DE,$-12', 'ret', '  ld de,$-12'),
      above('RET', 'JR $', 'ret', '  jr $'), above('RET', 'DJNZ $-2', 'ret', '  djnz $-2'), above('RET', 'CALL NZ,$+300', 'ret', '  call nz,$+300'),
      above('RET', 'LD ($+5),A', 'ret', '  ld ($+5),a'), below('', 'WORDS: DW $,$+2,START,$-300', last, 'WORDS: DW $,$+2,START,$-300')],
    [above('NOP', 'LD BC,1234', 'nop', '  ld bc,$1234'), cut('NOP', 'nop'), above('DJNZ LOOP', 'JP $', 'djnz LOOP', '  jp $')],
  ];
  for (const [i, list] of plan.entries()) {
    x.open();
    assert.equal(x.key('E', E), 'edit');
    for (const s of list) {
      make(c, x, s);
      assert.doesNotMatch(x.screen(), /Error|not supported|failed|full|room/i, called(s));
      edited = changed(edited, s);
    }
    if (!i) for (const row of ['JP $', 'LD HL,$+3', 'JR $', 'DJNZ $-2', 'DW $,$+2,STAR']) { top(x, UP); x.seek(row); }
    assert.equal(x.key('Esc', ESC), 'debug', JSON.stringify(x.screen()));
    const [com] = await tas({ [rootName]: edited }, rootName, 'EDITED');
    assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, 'memory after change ' + i);
    assert(await kept(c, x, 'change ' + i), 'saved: ' + x.screen());
    x.quit();
    assert.deepEqual(x.m.violations, []);
    x = session(true);
  }
  console.log('PASS rows', c.name);
}

// Both branches to the last byte they reach, then one past it by a typed
// row and by a paste, each mended by a cut.
async function checkEdge(c) {
  const { session, image, tbg, pair, padded, text, tas, rootName, keys: { E, ESC, S, Y, N, UP, ENTER } } = c;
  const x = session(false);
  let source = text(image, tbg).split('\n');
  const add = (at, typed, line) => {
    top(x, UP);
    x.seek(at);
    if (typed) { x.tap(ENTER, CTRL); x.type(typed); x.tap(UP); } else x.tap('V'.charCodeAt(0) - 29, CTRL);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|not supported|failed/i);
    source.splice(source.findIndex(l => plainly(l).startsWith(plainly(at))), 0, line);
  };
  const remove = (at, line) => {
    top(x, UP);
    x.seek(at);
    x.tap('X'.charCodeAt(0) - 29, CTRL);
    source.splice(source.findIndex(l => plainly(l) === line), 1);
  };
  const good = async label => {
    assert.equal(x.key('Esc', ESC), 'debug', label + JSON.stringify(x.screen()));
    const [com] = await tas({ [rootName]: source.join('\n') }, rootName, 'EDITED');
    assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, label);
    assert.equal(x.key('E', E), 'edit');
  };
  const bad = async (row, label) => {
    await assert.rejects(tas({ [rootName]: source.join('\n') }, rootName, 'EDITED'), label);
    assert.equal(x.key('Esc', ESC, undefined, { ask: /Y\/N/ }), 'edit', label);
    assert.match(x.screen(), /range/i, label);
    assert.match(x.screen(), row, label);
    x.key('keep', N);
  };
  x.open();
  assert.equal(x.key('E', E), 'edit');
  // 124 bytes: 3 more reach 127 on, and then 129 back is one too far.
  add('FAR:', 'NOP', '  nop');
  await good('125 bytes');
  add('LAST:', 'DEC A', '  dec a');   // After both: neither moves.
  await good('a row past them');
  add('FAR:', 'INC A', '  inc a');
  await bad(/~DJNZ BACK/, 'back past 128');
  remove('INC A', 'inc a');           // The clipboard has INC A now.
  await good('mended by a cut');
  add('FAR:', undefined, '  inc a');  // Pasted, the same fault.
  await bad(/~DJNZ BACK/, 'pasted past 128');
  remove('DJNZ', 'djnz BACK');
  add('FAR:', 'INC B', '  inc b');
  await good('127 on');
  add('FAR:', 'INC C', '  inc c');
  await bad(/~JR FAR/, 'on past 127');
  remove('INC C', 'inc c');
  await good('mended again');
  assert.equal(x.key('Esc', ESC), 'debug');
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  const [com, want] = await tas({ [rootName]: source.join('\n') }, rootName, 'EDITED'), saved = pair();
  assert.deepEqual(saved[0], padded(com));
  assert.deepEqual(meaning(com, saved[1]), meaning(com, want));
  x.quit();
  const y = session(true);
  y.open();
  assert.equal(y.key('E', E), 'edit');
  assert.equal(y.key('Esc', ESC), 'debug');
  y.quit();
  assert.deepEqual(pair(), saved);
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows EDGE');
}

// Refusals leave the project and symbol table unchanged: split long DS,
// code before ORG, duplicate label with new operand, and deleting a
// referenced label followed by recovery.
async function checkRefuse(c) {
  const { session, image, tbg, pair, padded, text, tas, rootName, keys: { E, ESC, S, Y, N, UP, DOWN, ENTER, BS } } = c;
  const x = session(false);
  x.open();
  const before = pair(), start = Buffer.from(x.ram.subarray(256, 256 + image.length));
  assert.equal(x.key('E', E), 'edit');
  // 1. Insert inside split 300-byte DS (row starting at 0204, after the 255-byte part).
  top(x, UP);
  x.seek('0204');
  x.tap(ENTER, CTRL);
  x.type('NEW1: NOP');
  x.tap(UP);
  assert.match(x.screen(), /Edit not supported/, 'split DS refused: ' + JSON.stringify(x.screen()));
  x.tap(ESC);
  // 2. Replace equate before ORG with code bytes.
  top(x, UP);
  x.seek('COUNT EQU');
  x.tap(ENTER);
  for (let i = 0; i < 20; i++) x.tap(BS);
  x.type('NEW2: NOP');
  x.tap(UP);
  assert.match(x.screen(), /Edit not supported/, 'code before ORG refused: ' + JSON.stringify(x.screen()));
  x.tap(ESC);
  // 3. Duplicate label carrying a brand-new operand symbol (NEW3 must be undone).
  top(x, UP);
  x.seek('RET');
  x.tap(ENTER, CTRL);
  x.type('START: LD HL,NEW3');
  x.tap(UP);
  assert.match(x.screen(), /Error|redefined/i, 'duplicate label refused: ' + JSON.stringify(x.screen()));
  x.tap(ESC);
  // Esc returns cleanly without unsaved marker and with pair/RAM untouched.
  assert.equal(x.key('Esc', ESC), 'debug');
  assert.match(x.screen(), /DEBUG  E Edit/, 'project stays clean after refusals: ' + JSON.stringify(x.screen()));
  assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + image.length)), start, 'RAM unchanged');
  assert.deepEqual(pair(), before, 'pair unchanged');
  // 4. Delete referenced label FLAG: -> Esc refuses undefined, then restore it.
  assert.equal(x.key('E', E), 'edit');
  top(x, UP);
  x.seek('DB 01');
  x.tap(ENTER);
  for (let i = 0; i < 20; i++) x.tap(BS);
  x.type('DB 1');
  x.tap(UP);
  if (/End run/.test(x.screen())) x.tap(Y);
  assert.equal(x.key('Esc', ESC, undefined, { ask: /Y\/N/ }), 'edit');
  assert.match(x.screen(), /undefined/i, 'undefined name diagnostic: ' + JSON.stringify(x.screen()));
  x.tap(N);
  top(x, UP);
  x.seek('DB 01');
  x.tap(ENTER, CTRL);
  x.type('FLAG:');
  x.tap(UP);
  assert.equal(x.key('Esc', ESC), 'debug');
  assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + image.length)), start, 'RAM restored');
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  const saved = pair(), [com, want] = await tas({ [rootName]: text(image, tbg) }, rootName, 'EDITED');
  assert.deepEqual(saved[0], padded(com));
  assert.deepEqual(meaning(com, saved[1]), meaning(com, want));
  x.quit();
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows REFUSE');
}

// Near symbol (1344), reference (8191) and row (9216) limits.
async function checkLimits(c) {
  const { name, session, image, tbg, pair, padded, text, tas, rootName, keys: { E, ESC, S, Y, UP, ENTER } } = c;
  const x = session(false);
  x.open();
  assert.equal(x.key('E', E), 'edit');
  if (name === 'SYMLIM') {
    // A row of code between two others moves every label below it. In a
    // visit of its own one walk of the rows is enough.
    x.seek('LD B,01');
    x.tap(ENTER, CTRL);
    x.type('INC A');
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|full|room|not supported/i, 'a row of code at the limit');
    assert.equal(x.key('Esc', ESC), 'debug');
    assert.equal(x.key('E', E), 'edit');
    // 1343 symbols present -> 1344th succeeds, 1345th refused with project unchanged.
    x.tap(ENTER, CTRL);
    x.type('S1342 EQU 1342');
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|full|room|not supported/i, '1344th symbol accepted');
    x.tap(ENTER, CTRL);
    x.type('S1343 EQU 1343');
    x.tap(UP);
    assert.match(x.screen(), /full|Error/i, '1345th symbol refused: ' + JSON.stringify(x.screen()));
    x.tap(ESC);
    assert.equal(x.key('Esc', ESC), 'debug');
    assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
    assert.match(x.screen(), /Project saved/);
    const [com, want] = await tas({ [rootName]: text(image, tbg).replace(/\bld b\b/i, 'inc a\n  ld b').replace(/\bld a\b/i, 'S1342 EQU 4930\n  ld a') }, rootName, 'EDITED');
    const saved = pair();
    assert.deepEqual(saved[0], padded(com));
    assert.deepEqual(meaning(com, saved[1]), meaning(com, want));
  } else if (name === 'REFLIM') {
    // 8191 refs present -> +1 ref refused, +0 ref (NOP) succeeds.
    x.seek('RET');
    x.tap(ENTER, CTRL);
    x.type('LD HL,START');
    x.tap(UP);
    assert.match(x.screen(), /room|Error/i, '8192nd ref refused: ' + JSON.stringify(x.screen()));
    x.tap(ESC);
    x.tap(ENTER, CTRL);
    x.type('NOP');
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|room|full|not supported/i, '0-ref NOP accepted');
    assert.equal(x.key('Esc', ESC), 'debug');
    const [com, want] = await tas({ [rootName]: text(image, tbg).replace('ret', 'nop\n  ret') }, rootName, 'EDITED');
    assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, 'RAM matches TAS');
    assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
    assert.match(x.screen(), /Project saved/);
    const saved = pair();
    assert.deepEqual(saved[0], padded(com));
    assert.deepEqual(meaning(com, saved[1]), meaning(com, want));
  } else {
    // LARGE: 9215 rows present -> 9216th succeeds, 9217th refused.
    x.seek('CALL');
    x.tap(ENTER, CTRL);
    x.type('NOP');
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|room|full|not supported/i, '9216th row accepted');
    x.tap(ENTER, CTRL);
    x.type('NOP');
    x.tap(UP);
    assert.match(x.screen(), /room|Error/i, '9217th row refused: ' + JSON.stringify(x.screen()));
    x.tap(ESC);
    // A copy has no room either, and a move takes the room it leaves.
    x.tap('C'.charCodeAt(0) - 29, CTRL);
    x.tap('V'.charCodeAt(0) - 29, CTRL);
    assert.match(x.screen(), /room|Error/i, 'a pasted 9217th row refused: ' + JSON.stringify(x.screen()));
    x.tap(ESC);
    x.tap('X'.charCodeAt(0) - 29, CTRL);
    assert.doesNotMatch(x.screen(), /Error|room|full|not supported/i, 'cut at the limit');
    x.tap('V'.charCodeAt(0) - 29, CTRL);
    assert.doesNotMatch(x.screen(), /Error|room|full|not supported/i, 'moved at the limit: ' + JSON.stringify(x.screen()));
    assert.equal(x.key('Esc', ESC), 'debug');
    const lines = text(image, tbg).split('\n');
    const at = lines.findIndex(l => /^\s*call\b/i.test(l));
    lines.splice(at, 0, '  nop');
    const [com] = await tas({ [rootName]: lines.join('\n') }, rootName, 'EDITED');
    assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, 'RAM matches TAS at 9216 rows');
  }
  x.quit();
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows', name);
}

// Expressions fill their room to the last byte, and the rows still move and
// save. One byte more and LIVE does not open the project or change its files.
async function checkRoom(c) {
  const { name, session, image, tbg, pair, text, tas, rootName, files, keys: { E, ESC } } = c, before = [pair(), files()];
  const x = session(false);
  if (name === 'EXPOVER') {
    assert.equal(x.key('open', undefined, undefined, { cap: 3e9 }), 'prompt', 'opened with 2,305 bytes');
    console.log(JSON.stringify(x.m.text().slice(-80)));
    assert.match(x.m.text().slice(-80), /LIVE failed/);
    assert.deepEqual([pair(), files()], before);
  } else {
    x.open();
    assert.equal(x.key('E', E), 'edit');
    make(c, x, above('LD HL,', 'NOP', ''));
    assert.equal(x.key('Esc', ESC), 'debug', JSON.stringify(x.screen()));
    const [com] = await tas({ [rootName]: text(image, tbg).replace(/ld hl/i, 'nop\n  ld hl') }, rootName, 'EDITED');
    assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com);
    assert(await kept(c, x, name), x.screen());
    x.quit();
  }
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows', name);
}

// A project the size of TED or TAS, edited three quarters of the way
// through and near its start, saved and opened cold.
async function checkBig(c) {
  const { session, image, tbg, text, tas, rootName, keys: { E, ESC, Y, UP, ENTER } } = c, x = session(false);
  let lines = text(image, tbg).split('\n');
  const labels = lines.filter(l => /^[A-Z_]\w*:\s*$/i.test(l)).map(l => l.match(/^\w+/)[0]);
  const deep = labels[labels.length * 3 >> 2], early = labels[2];
  x.open();
  const add = (name, typed, line) => {
    x.tap('F'.charCodeAt(0) - 29, CTRL);
    for (const ch of name) { x.type(ch); x.wait(40e6); }
    x.key('find', ENTER, undefined, { quiet: true, cap: 3e9 });
    assert(x.screen().toUpperCase().includes('~' + name.toUpperCase() + ':'), 'found ' + name + ' ' + JSON.stringify(x.screen()));
    x.tap(ENTER, CTRL);
    x.type(typed);
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|not supported|failed|full|room/i, typed);
    lines.splice(lines.findIndex(l => l.trim() === name + ':'), 0, '  ' + line);
  };
  const sets = [[[deep, 'LD HL,$+3', 'ld hl,$+3'], [early, 'DW $,' + deep, 'DW $,' + deep]]];
  for (const [i, set] of sets.entries()) {
    assert.equal(x.key('E', E), 'edit');
    for (const s of set) add(...s);
    assert.equal(x.key('Esc', ESC, undefined, { cap: 3e9 }), 'debug', JSON.stringify(x.screen()));
    const [com] = await tas({ [rootName]: lines.join('\n') }, rootName, 'EDITED');
    assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, 'memory after set ' + i);
  }
  // One of the two is opened cold as well.
  assert(await kept(c, x, 'both edits', c.name === 'TED'), x.screen());
  x.quit();
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows', c.name, 'edited at', early, 'and', deep, 'of', lines.length, 'lines');
}

async function rows(c, x, list, source) {
  const { keys: { E, ESC }, tas, rootName } = c;
  for (const s of list) {
    assert.equal(x.key('E', E), 'edit');
    make(c, x, s);
    assert.doesNotMatch(x.screen(), /Error|not supported|failed|full|room/i, called(s));
    source = changed(source, s);
    assert.equal(x.key('Esc', ESC), 'debug', JSON.stringify(x.screen()));
    const [com] = await tas({ [rootName]: source }, rootName, 'EDITED');
    assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, 'memory after ' + called(s));
  }
  return source;
}

// Refuse the NTH transfer of KIND while the Editor holds the page: a
// record's write or read, which then does nothing, or the load of a bank,
// which arrives changed.
function refuse(x) {
  const { m, ram } = x, cpu = m.cpu.cpu, prior = m.mvWatch, f = { kind: '', left: 0, hit: '' };
  const base = x.ed;
  let back = -1, bank = 0;
  m.mvWatch = pc => {
    prior?.(pc);
    if (pc === back) { cpu.a = 255; cpu.h = cpu.b = 1; cpu.l = 255; back = -1; }
    if (!f.left || x.owner() !== base) return;
    if (pc === base + inEditor('FETCH')) bank = cpu.a;
    if (pc === base + inEditor('READOV') && f.kind === 'bank' && --f.left === 0) { ram[base + 32] ^= 1; f.hit = 'bank ' + bank; }
    if (pc !== 5 || cpu.c !== { write: 34, read: 33 }[f.kind] || --f.left) return;
    const at = cpu.d * 256 + cpu.e;
    f.hit = f.kind + ' ' + Buffer.from(ram.subarray(at + 9, at + 12)).toString('latin1') + ' ' + (ram[at + 33] + 256 * ram[at + 34]);
    cpu.c = 25;   // the current drive: a call with no effect
    back = m.read(cpu.sp) + 256 * m.read(cpu.sp + 1);
  };
  return f;
}

/** The transfers of each change refused in turn, FAULT=1: N finishes the
 * change, and Y leaves LIVE with the project as it was. N meets every fourth
 * write and bank and one read in sixteen, and Y the first of each kind. */
async function faults(c, list) {
  const { name, session, image, tbg, pair, text, tas, rootName, keys: { E, ESC, R, Y, N } } = c;
  const ask = /N Retry Y lose edits/, source = text(image, tbg), before = pair(), hold = 500000;
  const x = session(false);
  x.open();
  const f = refuse(x), start = Buffer.from(x.ram.subarray(256, 256 + image.length));
  let count = 0;
  for (const s of list) {
    const [com] = await tas({ [rootName]: changed(source, s) }, rootName, 'EDITED');
    for (const kind of ['write', 'read', 'bank']) for (const answer of ['N', 'Y']) for (let nth = 1; ; nth += kind === 'read' ? 16 : 4) {
      assert.equal(x.key('E', E, undefined, { quiet: true }), 'edit');
      Object.assign(f, { kind, left: 0, hit: '' });
      // The change's own key, and the Y that ends a run.
      const end = ([k, mod]) => {
        x.key('change', k, mod, { quiet: true, ask: /N Retry Y lose edits|End run/ });
        if (/End run/.test(x.screen())) end([Y]);
      };
      make(c, x, s, k => { f.left = nth; end(k); f.left = 0; });
      const label = [called(s), kind, nth, answer, f.hit].join(' ');
      if (f.hit) {
        count++;
        assert.match(x.screen(), ask, label);
        x.wait(1e6);
        let where = x.key('answer', answer === 'N' ? N : Y, undefined, { quiet: true, hold, ask: /End run/ });
        if (/End run/.test(x.screen())) where = x.key('answer', Y, undefined, { quiet: true });
        console.log(label, where, JSON.stringify(x.screen()));
        assert.equal(where, answer === 'N' ? 'edit' : 'prompt', label);
        if (answer === 'Y') {
          assert.deepEqual(pair(), before, 'pair after ' + label);
          assert.equal(x.key('open', undefined, undefined, { quiet: true, cap: 3e9 }), 'debug', label);
        }
      }
      if (answer === 'N' || !f.hit) {
        assert.equal(x.key('Esc', ESC, undefined, { quiet: true }), 'debug', label);
        assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + com.length)), com, 'memory after ' + label);
        assert.equal(x.key('reload', R, undefined, { quiet: true }), 'debug');
        assert.equal(x.key('reload', Y, undefined, { quiet: true, cap: 3e9 }), 'debug');
      }
      assert.deepEqual(Buffer.from(x.ram.subarray(256, 256 + image.length)), start, 'the old project after ' + label);
      if (!f.hit || answer === 'Y') break;
    }
  }
  assert.deepEqual(pair(), before);
  assert.deepEqual(x.m.violations, []);
  console.log('PASS rows', name, 'faults', count);
}

export async function run(c) {
  const { name, session, image, tbg, pair, padded, text, tas, rootName, keys: { E, ESC, S, R, Y } } = c;
  const check = {
    POINTS: checkPoints, RANGE: checkRange, REFUSE: checkRefuse, EDGE: checkEdge, FAULTY: checkFaulty, HERE2: checkHere,
    SYMLIM: checkLimits, REFLIM: checkLimits, LARGE: checkLimits, EXPFULL: checkRoom, EXPOVER: checkRoom, TED: checkBig, TAS: checkBig,
  }[name] ?? (name in asks ? checkAsk : undefined);
  if (check) return check(c);
  const list = cases[name][1];
  if (process.env.FAULT) return faults(c, list.slice(0, 1));
  const x = session(false);
  x.open();
  const edited = await rows(c, x, list, text(image, tbg));
  const [com, want] = await tas({ [rootName]: edited }, rootName, 'EDITED');
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  const saved = pair();
  assert.deepEqual(saved[0], padded(com), 'saved COM against TAS');
  assert.deepEqual(meaning(com, saved[1]), meaning(com, want), 'saved TBG against TAS');
  // Its own source gives the same pair, index and all.
  const again = await tas({ [rootName]: text(com, saved[1]) }, rootName, 'AGAIN');
  assert.deepEqual(again[0], com);
  assert.deepEqual(meaning(com, again[1]), meaning(com, saved[1]));
  assert.equal(x.key('reload', R), 'debug');
  assert.equal(x.key('reload', Y, undefined, { cap: 3e9 }), 'debug');
  assert.deepEqual(pair(), saved, 'pair after reload');
  x.quit();
  const y = session(true);
  y.open();
  assert.equal(y.key('E', E), 'edit');
  assert.equal(y.key('Esc', ESC), 'debug');
  assert.deepEqual(x.m.violations, []);
  y.quit();
  assert.deepEqual(pair(), saved, 'pair after cold reopen');
  console.log('PASS rows', name, list.length);
}
