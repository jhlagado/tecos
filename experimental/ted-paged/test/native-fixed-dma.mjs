// W02 compares actual native loops at equal reserved RAM, including failures.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdtempSync, rmSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const original = readFileSync(join(root, 'experimental/ted-paged/src/ioprobe.asm'), 'utf8');
const once = (s, a, b) => { assert.equal(s.split(a).length, 2); return s.replace(a, b); };
let fixed = once(original, '  dec a\n  cp 16\n  jp nc,BADARG', '  cp 1\n  jp nz,BADARG');
assert.equal(fixed.split('  ld de,(BUFAT)\n  ld c,26\n  call BDOS\n').length, 3);
fixed = fixed.replaceAll('  ld de,(BUFAT)\n  ld c,26\n  call BDOS\n', '');
fixed = once(fixed, '  ld de,SRCFCB\n  ld c,15', '  ld de,BUFFER\n  ld c,26\n  call BDOS\n  ld de,SRCFCB\n  ld c,15');
const rows = [], checks = [];
for (const [variant, source] of [['baseline', original], ['fixed DMA', fixed]]) {
  const dir = mkdtempSync(join(tmpdir(), 'pg-dma-'));
  let result;
  try {
    writeFileSync(join(dir, 'probe.asm'), source);
    result = await assemble({ dir, root: 'probe.asm', out: 'DMA.COM' });
    assert.equal(result.code, 0, result.console);
  } finally { rmSync(dir, { recursive: true, force: true }); }
  const names = Object.fromEntries(symbols(result.dbg));
  for (const faultFn of [20, 21, 16, 48, null]) {
    const repeats = faultFn === null ? 3 : 1;
    for (let sample = 0; sample < repeats; sample++) {
      for (const mode of faultFn === null ? [0, 1] : [1]) {
        const data = Buffer.from(Array.from({ length: faultFn === null ? 65536 : 4096 }, (_, i) => 32 + i % 95));
        const image = standardCard(), a = volume(image, 'A');
        a.write('DMA.COM', result.bytes); a.write('SOURCE.TXT', data);
        const m = boot(image), cpu = m.cpu.cpu;
        m.type('DMA\r'); m.runUntil(() => m.pc === names.PARK, 100_000_000, 'DMA probe load');
        let pending = null, injected = false, records = 0, setDma = 0, sectorReads = 0, sectorWrites = 0;
        const step = m.step.bind(m), sdread = m.sym('SDREAD'), sdwrite = m.sym('SDWRITE');
        m.step = () => {
          if (m.pc === sdread) sectorReads++;
          if (m.pc === sdwrite) sectorWrites++;
          if (m.pc === 5) {
            assert.equal(pending, null);
            pending = { fn: cpu.c, ret: m.read(cpu.sp) | m.read(cpu.sp + 1) << 8, sp: cpu.sp + 2 };
            if (cpu.c === 26) setDma++;
          }
          const v = step();
          if (pending && m.pc === pending.ret && cpu.sp === pending.sp) {
            const p = pending; pending = null;
            if (p.fn === 20 && cpu.a === 0) {
              assert.deepEqual(Buffer.from(Array.from({ length: 128 }, (_, i) => m.read(0x4000 + i))), data.subarray(records * 128, ++records * 128));
            }
            if (!injected && p.fn === faultFn) { cpu.a = 255; cpu.l = 255; cpu.h = 1; injected = true; }
          }
          return v;
        };
        m.write(names.MODE, mode); m.write(names.BATCH, 1);
        cpu.sp = names.STACK - 2; m.write(cpu.sp, names.PARK & 255); m.write(cpu.sp + 1, names.PARK >> 8);
        cpu.pc = names.RUN;
        const start = m.cycles;
        m.runUntil(() => m.pc === names.PARK, 1_000_000_000, 'fixed DMA run');
        m.step = step;
        assert.deepEqual(m.violations, []);
        assert.deepEqual(Buffer.from(volume(image, 'A').read('SOURCE.TXT')), data);
        if (faultFn !== null) {
          assert.ok(injected); assert.notEqual(m.read(names.ERROR), 0);
          assert.equal(m.read(names.CLEANERR), 0); assert.equal(volume(image, 'A').find('WORK.TMP'), undefined);
          checks.push({ variant, faultFn, sourcePreserved: true, scratchRemoved: true });
        } else {
          assert.equal(m.read(names.ERROR), 0); assert.equal(records * 128, data.length);
          if (mode) assert.deepEqual(Buffer.from(volume(image, 'A').read('WORK.TMP')), data);
          rows.push({ variant, mode: mode ? 'copy' : 'read', sample, cycles: m.cycles - start,
            secondsAt4MHz: (m.cycles - start) / 4_000_000, setDma, sectorReads, sectorWrites,
            reservedCodeBytes: 640, actualCodeBytes: result.bytes.length, reservedBufferBytes: 2048,
            reservedStackBytes: 256, sourceSha256: sha(source), binarySha256: sha(result.bytes) });
          console.log(`${variant} ${mode ? 'copy' : 'read'}: ${rows.at(-1).secondsAt4MHz.toFixed(3)} s, DMA ${setDma}, writes ${sectorWrites}`);
        }
      }
    }
  }
}
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/fixed-dma.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ clockHz: 4_000_000, scope: 'Same native file operations/close/flush, equal reserved RAM; no physical-card timing',
  runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))), romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))),
  baselineSourceSha256: sha(original), generatedFixedSource: fixed, checks, rows }, null, 2) + '\n');
console.log(`Fixed DMA: ${checks.length} failure checks, ${rows.length} timings; ${out}`);
