import { compilerSource } from './sources.mjs'
// Run the BAZC port of the range pipeline, src/compiler/range.asm, rganal.asm,
// rgemit.asm and rgwide.asm, natively on its own, and compare it with
// tools/range-pipeline.mjs without the interval guard.
//
//   node tools/qualify-range-port.mjs TECOS_ROOT PACKET [REPORT.json]
//
// Native TAS assembles the two files with a driver that stands in for the
// compiler: the emitter writes to a buffer and the one scalar's cell is
// 7E00h. The driver's workspace, buffer and stack are fixed areas in its
// own image, below the 8000h-BFFFh window Tecos banks, with WORK.ASM's
// range block placed there. For each fixture the driver loads the
// recording into RGRECS and runs rgRewr, rgAnal, rgAdmit and rgEmit. The admission, the rewritten
// records, their descriptors and the emitted bytes must equal the host's,
// whose code is assembled by TAS with the same cell and hook addresses.
import assert from 'node:assert/strict';
import {readFileSync, writeFileSync} from 'node:fs';
import {createHarness} from './tecos-harness.mjs';
import {compile, parse, formatRpn} from './range-pipeline.mjs';
import {FIXTURES} from './range-fixtures.mjs';

const [root, packet, reportPath] = process.argv.slice(2);
assert.ok(root && packet, 'usage: qualify-range-port.mjs TECOS_ROOT PACKET [REPORT.json]');
const h = await createHarness(root, packet);
const src = f => readFileSync(compilerSource(f), 'utf8');
// WORK.ASM's range block, from RG_MAX to the stack, based at the driver's.
const work = src('work.asm'), block = work.slice(work.indexOf('RG_MAX'), work.indexOf('STKBASE'))
  .replace(/^RGCOUNT(\s+)EQU\s+\S+/m, 'RGCOUNT$1EQU   TWS');
const OPS = {load: 1, const: 2, neg: 3, not: 4, add: 5, sub: 6, mul: 7, idiv: 8, rel: 9, and: 10, or: 11, xor: 12, elem: 13, mod: 14, fdiv: 15};
const CELL = 0x7e00, HOOK = 0x7d00, FALSE = 0x7c00, AR_ONE = 0x7b00, ARRAY = 0x7a00, I16IDV = 0x7900, I16MOD = 0x7910, I16MUL = 0x7920, I16DIV = 0x7930, DIVZERO = 0x7800;

const driver = [
  '  org $0100',
  '  jp TDRIVE',
  'TEMIT:', '  push hl', '  ld hl,(TBUFP)', '  ld (hl),a', '  inc hl', '  ld (TBUFP),hl', '  pop hl', '  ret',
  'TEMITW:', '  call TEMIT', '  ld a,e', '  call TEMIT', '  ld a,d', '  jp TEMIT',
  'TEMITHB:', '  ld a,(hl)', '  call TEMIT', '  inc hl', '  djnz TEMITHB', '  ret',
  'TEMITS:', '  ex (sp),hl', '  push bc', '  ld b,(hl)',
  'TEMSLP:', '  inc hl', '  ld a,(hl)', '  call TEMIT', '  djnz TEMSLP', '  inc hl', '  pop bc', '  ex (sp),hl', '  ret',
  'TVCELL:', '  ld de,' + CELL, '  ret',
  // CALL HL + DE, as callRel emits it; NOUTARR holds 0, so AR_ONE is the
  // target.
  'TCALLREL:', '  add hl,de', '  ex de,hl', '  ld a,$CD', '  jp TEMITW',
  'TZERO:', '  dw 0',
  'TCALLI16:', '  ld hl,(TZERO)', '  jp TCALLREL', 'TDIVZ:', '  dw ' + DIVZERO,
  'TRET:', '  ret',
  'TNOUT:', '  dw ' + HOOK,
  'emitW     EQU   TEMITW', 'emitHb    EQU   TEMITHB', 'vCell     EQU   TVCELL', 'callRel   EQU   TCALLREL',
  'NOUTARR   EQU   TZERO', 'AR_ONE    EQU   ' + AR_ONE, 'i16Call   EQU   TCALLI16', 'I6_IDV    EQU   ' + I16IDV, 'I6_MOD    EQU   ' + I16MOD, 'I6_MUL    EQU   ' + I16MUL, 'I6_DIV    EQU   ' + I16DIV,
  'NOUTDIV   EQU   TDIVZ', 'MODIDIV   EQU   $7F08', 'XPAKIND   EQU   $7F04', 'XPARN     EQU   $7F05', 'XPARCEL   EQU   $7F06', 'XPARKND   EQU   $7F09',
  ...['nameKey', 'intHooks', 'xpSpan', 'xpParse', 'spendSt', 'intStore', 'nlMark', 'xpATail',
    'nlWord', 'xpAtomOk', 'xpAunsUp', 'xpCbOk', 'elMatch', 'elPush', 'nextLine', 'ifAfter', 'xpAOpen', 'setArr', 'xpSelect', 'xpAFn', 'rgReg', 'qLit', 'xpCbRet', 'cplxErr', 'rgNeg8', 'rgTops'].map(n => n.padEnd(10) + 'EQU   TRET'),
  'XPGOP     EQU   $7F00', 'XPSOURCE  EQU   $7F02', 'NOUTERR   EQU   TNOUT',
  // f32 literal recording, which no fixture reaches, reads NlValue.
  'NlValue   EQU   $7F10',
  // Fixed areas inside the image, well below 8000h: Tecos maps its block
  // cache into 8000h-BFFFh (EXPAND 1) during its own disk work, so a stack
  // or workspace there is exposed to anything that runs in that view.
  'TWS:', '  ds 640', ...block.split('\n'),
  'TBUF:', '  ds 128',
  'TSTKLO:', '  ds 128', 'TSTACK:',
  // A condition's value must fit a word, as PIPE.ASM's IF requires.
  'TDRIVE:', '  call rgRewr', '  call rgAnal', '  jr c,TREFUSE', '  ld a,(RGCOND)', '  or a', '  jr z,TLET',
  '  ld a,(RGCOUNT)', '  dec a', '  call rgFits', '  jr c,TREFUSE',
  'TLET:', '  call rgAdmit', '  jr c,TREFUSE', '  call rgMark',
  '  call rgEmit', '  ld a,1', '  ld (TRESULT),a',
  'TREFUSE:', 'TDONE:', '  halt',
  'TBUFP:', '  dw TBUF', 'TRESULT:', '  db 0',
  'PORTBEG:', '%include "RANGE.ASM"', '%include "RGANAL.ASM"', '%include "RGEMIT.ASM"', '%include "RGWIDE.ASM"', '%include "RGLOGIC.ASM"', 'PORTEND:',
  '  db "RNGT"', '  dw TDRIVE,TDONE,RGRECS,RGCOUNT,RGFACT,TBUFP,TRESULT,PORTEND,PORTBEG,TEMIT,TEMITS,TBUF,TSTACK,RGPOOL+32,RGCOND,RGF', '',
].join('\n');
const {bytes} = h.assemble(driver, 'RNGPORT', Object.fromEntries(['range', 'rganal', 'rgemit', 'rgwide', 'rglogic'].map(f => [f.toUpperCase() + '.ASM', src(f + '.asm')])));
const image = Buffer.from(bytes), tag = image.lastIndexOf('RNGT');
const [drive, done, recs, count, facts, bufp, result, portEnd, portStart, emitAt, emitsAt, buf, stack, wsEnd, condAt, falseAt] =
  Array.from({length: 16}, (_, i) => image.readUInt16LE(tag + 4 + 2 * i));

assert.ok(wsEnd <= buf, 'the port workspace fits its 192 bytes');
assert.ok(stack < 0x8000, 'the stack is below the banked window');

// The host's code, assembled with the driver's addresses.
function hostBytes(lines) {
  const source = ['  org $0100', ...['V_I', 'V_J', 'V_K'].map(v => v.padEnd(10) + 'EQU   ' + CELL), 'RANGEERR  EQU   ' + HOOK, 'FALSE     EQU   ' + FALSE,
    'AR_ONE    EQU   ' + AR_ONE, ...['A_A', 'A_P'].map(v => v.padEnd(10) + 'EQU   ' + ARRAY),
    'I16IDV    EQU   ' + I16IDV, 'I16MOD    EQU   ' + I16MOD, 'I16MUL    EQU   ' + I16MUL, 'I16DIV    EQU   ' + I16DIV, 'DIVZERO   EQU   ' + DIVZERO,
    ...lines.map(l => l.endsWith(':') ? l : '  ' + l), 'TEND:', '  db "HEND"', '  dw TEND', ''].join('\n');
  const b = Buffer.from(h.assemble(source, 'RNGHOST').bytes);
  return b.subarray(0, b.readUInt16LE(b.lastIndexOf('HEND') + 4) - 0x100);
}

const rows = [];
for (const fixture of FIXTURES) {
  const parsed = parse(fixture.text);
  // PIPE.ASM's pFdiv: a root / of integers stored in an integer.
  if (parsed.rpn && !fixture.condition && parsed.rpn.at(-1).op === 'div' && parsed.rpn.slice(0, -1).every(o => o.op !== 'div' && (o.op !== 'load' || o.kind === 'int'))) parsed.rpn[parsed.rpn.length - 1] = {op: 'fdiv'};
  // BAZC records only integer scalars and word literals, through + - * \
  // and negation; the parser refuses the rest before the port runs.
  if (!parsed.rpn || parsed.rpn.some(o => !(o.op in OPS) || (o.op === 'load' && o.kind !== 'int') || (o.op === 'elem' && !['A%', 'P%'].includes(o.name)))) {
    rows.push({text: fixture.text, recorded: false});
    continue;
  }
  const host = compile(fixture.text, {guard: false, condition: fixture.condition});
  const m = h.boot(h.card()), cpu = m.cpu.cpu, write = m.cpu.hardware.memWrite;
  for (let i = 0; i < tag; i++) write(0x100 + i, image[i]);
  // RST 1 and RST 3 jump to the driver's emit and inline emit.
  for (const [at, to] of [[0x08, emitAt], [0x18, emitsAt]]) { write(at, 0xc3); write(at + 1, to & 0xff); write(at + 2, to >> 8); }
  parsed.rpn.forEach((o, i) => {
    const v = o.op === 'const' ? o.value & 0xffff : o.op === 'load' ? 0x1234 : o.op === 'rel' ? o.mask : o.op === 'elem' ? ARRAY : 0;
    write(recs + 3 * i, OPS[o.op]); write(recs + 3 * i + 1, v & 0xff); write(recs + 3 * i + 2, v >> 8);
  });
  write(count, parsed.rpn.length);
  write(condAt, fixture.condition ? 1 : 0); write(falseAt, FALSE & 0xff); write(falseAt + 1, FALSE >> 8);
  write(bufp, buf & 0xff); write(bufp + 1, buf >> 8); write(result, 0);
  cpu.pc = drive;
  cpu.sp = stack;   // the driver's own fixed stack
  m.runUntil(() => m.pc === done, 20000000, fixture.text);
  const admitted = m.read(result) === 1;
  const row = {text: fixture.text, recorded: true, admitted, hostAdmitted: host.admitted, reason: host.reason};
  assert.equal(admitted, host.admitted, fixture.text + ': port ' + admitted + ', host ' + host.admitted + ' ' + (host.reason ?? ''));
  if (host.rpn) {
    const n = m.read(count);
    const ops = Array.from({length: n}, (_, i) => m.read(recs + 3 * i));
    assert.deepEqual(ops, host.rpn.map(o => OPS[o.op]), fixture.text + ' rewritten operations');
    host.rpn.forEach((o, i) => {
      if (o.op === 'const') assert.equal(m.read(recs + 3 * i + 1) | m.read(recs + 3 * i + 2) << 8, o.value & 0xffff, fixture.text + ' constant ' + i);
      if (o.op === 'rel') assert.equal(m.read(recs + 3 * i + 1), o.mask, fixture.text + ' relation ' + i);
    });
    if (admitted) host.facts.forEach((d, i) => {
      assert.equal(m.read(facts + 2 * i), d & 0xff, fixture.text + ' descriptor ' + i);
      assert.equal(m.read(facts + 2 * i + 1) & 1, (d >> 8) & 1, fixture.text + ' power of two ' + i);
    });
    row.rewritten = formatRpn(host.rpn);
  }
  if (admitted) {
    const end = m.read(bufp) | m.read(bufp + 1) << 8;
    const emitted = Buffer.from(Array.from({length: end - buf}, (_, i) => m.read(buf + i)));
    const expected = hostBytes(host.lines);
    assert.deepEqual(emitted, expected, fixture.text + ' emitted ' + emitted.toString('hex') + ' host ' + expected.toString('hex'));
    row.bytes = emitted.length;
  }
  rows.push(row);
  console.log(JSON.stringify(row));
}
const report = {kind: 'range-port-qualification', portCodeBytes: portEnd - portStart,
  fixtures: rows.length, recorded: rows.filter(r => r.recorded).length,
  admitted: rows.filter(r => r.admitted).length, rows};
if (reportPath) writeFileSync(reportPath, JSON.stringify(report, null, 1) + '\n');
console.log(JSON.stringify({portCodeBytes: report.portCodeBytes, recorded: report.recorded, admitted: report.admitted}));
