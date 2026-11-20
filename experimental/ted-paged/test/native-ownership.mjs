// Distinguish absent scratch names (00FF) from BDOS errors (xxFF).
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'edit.asm', out: 'OWN.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
for (const target of ['WORKFCB', 'IXFCB1', 'IXFCB2']) for (const error of [1, 2, 3]) {
  const image = standardCard(), a = volume(image, 'A');
  a.write('OWN.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.from('source\x1a'));
  // The hidden foreign name must survive an error from its actual open.
  if (target === 'IXFCB1') a.write('EDIT.IXA', Buffer.from('foreign scratch'));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('OWN\r'); m.runUntil(() => m.pc === s.PARK, 100_000_000);
  const before = Uint8Array.from(image), step = m.step.bind(m);
  let pending = null, injected = false, creates = 0;
  m.step = () => {
    if (m.pc === 5 && cpu.c === 22) creates++;
    if (!injected && !pending && m.pc === 5 && cpu.c === 15 && cpu.d * 256 + cpu.e === s[target])
      pending = { pc: word(m, cpu.sp), sp: cpu.sp + 2 };
    const result = step();
    if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
      cpu.a = 255; cpu.l = 255; cpu.h = error; cpu.b = error; injected = true; pending = null;
    }
    return result;
  };
  cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8);
  cpu.pc = s.EDINIT; m.runUntil(() => m.pc === s.PARK, 100_000_000);
  assert.ok(injected); assert.equal(m.read(s.EDERR), 2); assert.equal(m.read(s.EDOPEN), 0);
  assert.equal(creates, 0); assert.deepEqual(image, before); assert.deepEqual(m.violations, []);
  rows.push({ target, error, creates });
}
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/ownership.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Returned-status scratch ownership; no Save or physical fault qualification',
  binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))),
  sources: Object.fromEntries(['cache.asm', 'edit.asm', 'spans.asm', 'index.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: rows.length, rows }, null, 2) + '\n');
console.log(`Ownership: ${rows.length} native cases passed; ${out}`);
