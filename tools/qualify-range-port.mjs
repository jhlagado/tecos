// Run the BAZC port of the range pipeline, src/range.asm, rganal.asm,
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
const src = f => readFileSync(new URL('../src/' + f, import.meta.url), 'utf8');
// WORK.ASM's range block, from RG_MAX to the stack, based at the driver's.
const work = src('work.asm'), block = work.slice(work.indexOf('RG_MAX'), work.indexOf('STKBASE'))
  .replace(/^RGON(\s+)EQU\s+\S+/m, 'RGON$1EQU   TWS');
const OPS = {load: 1, const: 2, neg: 3, add: 4, sub: 5, mul: 6, idiv: 7};
const CELL = 0x7e00, HOOK = 0x7d00;

const driver = [
  '  org $0100',
  '  jp TDRIVE',
  'TEMIT:', '  push hl', '  ld hl,(TBUFP)', '  ld (hl),a', '  inc hl', '  ld (TBUFP),hl', '  pop hl', '  ret',
  'TEMITW:', '  call TEMIT', '  ld a,e', '  call TEMIT', '  ld a,d', '  jp TEMIT',
  'TEMITHB:', '  ld a,(hl)', '  call TEMIT', '  inc hl', '  djnz TEMITHB', '  ret',
  'TEMITS:', '  ex (sp),hl', '  push bc', '  ld b,(hl)',
  'TEMSLP:', '  inc hl', '  ld a,(hl)', '  call TEMIT', '  djnz TEMSLP', '  inc hl', '  pop bc', '  ex (sp),hl', '  ret',
  'TVCELL:', '  ld de,' + CELL, '  ret',
  'TRET:', '  ret',
  'TNOUT:', '  dw ' + HOOK,
  'emitW     EQU   TEMITW', 'emitHb    EQU   TEMITHB', 'vCell     EQU   TVCELL',
  ...['nameKey', 'intHooks', 'xpSpan', 'xpParse', 'exprLet', 'spendSt', 'intStore', 'nlMark', 'xpATail',
    'nlWord', 'xpAtomOk', 'xpAunsUp', 'xpCbOk'].map(n => n.padEnd(10) + 'EQU   TRET'),
  'XPGOP     EQU   $7F00', 'NOUTERR   EQU   TNOUT',
  // Fixed areas inside the image, well below 8000h: Tecos maps its block
  // cache into 8000h-BFFFh (EXPAND 1) during its own disk work, so a stack
  // or workspace there is exposed to anything that runs in that view.
  'TWS:', '  ds 160', ...block.split('\n'),
  'TBUF:', '  ds 128',
  'TSTKLO:', '  ds 128', 'TSTACK:',
  'TDRIVE:', '  call rgRewr', '  call rgAnal', '  jr c,TREFUSE', '  call rgAdmit', '  jr c,TREFUSE',
  '  call rgEmit', '  ld a,1', '  ld (TRESULT),a',
  'TREFUSE:', 'TDONE:', '  halt',
  'TBUFP:', '  dw TBUF', 'TRESULT:', '  db 0',
  '%include "RANGE.ASM"', '%include "RGANAL.ASM"', '%include "RGEMIT.ASM"', '%include "RGWIDE.ASM"', 'PORTEND:',
  '  db "RNGT"', '  dw TDRIVE,TDONE,RGRECS,RGCOUNT,RGFACT,TBUFP,TRESULT,PORTEND,rngLet,TEMIT,TEMITS,TBUF,TSTACK,RGM+4', '',
].join('\n');
const {bytes} = h.assemble(driver, 'RNGPORT', Object.fromEntries(['range', 'rganal', 'rgemit', 'rgwide'].map(f => [f.toUpperCase() + '.ASM', src(f + '.asm')])));
const image = Buffer.from(bytes), tag = image.lastIndexOf('RNGT');
const [drive, done, recs, count, facts, bufp, result, portEnd, portStart, emitAt, emitsAt, buf, stack, wsEnd] =
  Array.from({length: 14}, (_, i) => image.readUInt16LE(tag + 4 + 2 * i));

assert.ok(wsEnd <= buf, 'the port workspace fits its 160 bytes');
assert.ok(stack < 0x8000, 'the stack is below the banked window');

// The host's code, assembled with the driver's addresses.
function hostBytes(lines) {
  const source = ['  org $0100', ...['V_I', 'V_J', 'V_K'].map(v => v.padEnd(10) + 'EQU   ' + CELL), 'RANGEERR  EQU   ' + HOOK,
    ...lines.map(l => l.endsWith(':') ? l : '  ' + l), 'TEND:', '  db "HEND"', '  dw TEND', ''].join('\n');
  const b = Buffer.from(h.assemble(source, 'RNGHOST').bytes);
  return b.subarray(0, b.readUInt16LE(b.lastIndexOf('HEND') + 4) - 0x100);
}

const rows = [];
for (const fixture of FIXTURES) {
  const parsed = parse(fixture.text);
  // BAZC records only integer scalars and word literals, through + - * \
  // and negation; the parser refuses the rest before the port runs.
  if (!parsed.rpn || parsed.rpn.some(o => !(o.op in OPS) || (o.op === 'load' && o.kind !== 'int'))) {
    rows.push({text: fixture.text, recorded: false});
    continue;
  }
  const host = compile(fixture.text, {guard: false});
  const m = h.boot(h.card()), cpu = m.cpu.cpu, write = m.cpu.hardware.memWrite;
  for (let i = 0; i < tag; i++) write(0x100 + i, image[i]);
  // RST 1 and RST 3 jump to the driver's emit and inline emit.
  for (const [at, to] of [[0x08, emitAt], [0x18, emitsAt]]) { write(at, 0xc3); write(at + 1, to & 0xff); write(at + 2, to >> 8); }
  parsed.rpn.forEach((o, i) => {
    const v = o.op === 'const' ? o.value & 0xffff : o.op === 'load' ? 0x1234 : 0;
    write(recs + 3 * i, OPS[o.op]); write(recs + 3 * i + 1, v & 0xff); write(recs + 3 * i + 2, v >> 8);
  });
  write(count, parsed.rpn.length);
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
