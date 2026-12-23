import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createHash } from 'node:crypto';
import { mkdtempSync, writeFileSync, rmSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { assemble } from '../tas.mjs';
import { symList } from './tbg-names.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const strip = text => text.replace(/[|/\\-]\x08/g, '').replace(/ \x08/g, '');
// TAS.COM from before the progress mark, kept apart from the candidate build.
const still = readFileSync(join(root, 'tools/test/baseline/still.com'));
assert.equal(createHash('sha256').update(still).digest('hex'), '8373f19c1562a706ff6724895f96996614e494cf2f1a37a02b658a4b92322773');
const long = '; a comment\n'.repeat(3500);

async function compare(source, out, initialFiles = {}, options = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'tas-progress-'));
  try {
    writeFileSync(join(dir, 'T.ASM'), source);
    const baseline = join(dir, 'OLD.COM');
    writeFileSync(baseline, still);
    // The baseline still names TED's files THOR.*; give each its own names, then compare as TED.*.
    const thor = files => Object.fromEntries(Object.entries(files).map(([n, b]) => [n.replace(/^TED\./, 'THOR.'), b]));
    const old = await assemble({ dir, root: 'T.ASM', out, initialFiles: thor(initialFiles), com: baseline, ...options });
    old.files = new Map([...old.files].map(([n, b]) => [n.replace(/^THOR\./, 'TED.'), b]));
    const now = await assemble({ dir, root: 'T.ASM', out, initialFiles, ...options });
    assert.equal(now.code, old.code);
    assert.equal(strip(now.console), old.console);
    // The baseline writes version 2 TBGs: their globals must match.
    const sym = files => new Map([...files].map(([n, b]) => [n, /\.TBG$/.test(n) ? symList(b) ?? b : b]));
    assert.deepEqual(sym(now.files), sym(old.files), 'all artifacts, symbols and diagnostic records are identical');
    const marks = [...now.console.matchAll(/([|/\\-])\x08/g)].map(m => m[1]);
    assert.ok(marks.length > 32, 'counter wraps and continues');
    assert.deepEqual(marks, marks.map((_, i) => '|/-\\'[i % 4]));
    assert.equal(now.console.replace(/[|/\\-]\x08/g, '').match(/ \x08/g)?.length, 1, 'one clean erasure');
    return { old, now };
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

for (const out of ['T.COM', 'T.BIN', 'T.HEX']) {
  test(`progress leaves ${out} and debug bytes unchanged`, async () => {
    const { now } = await compare(long + ' ORG 100H\n LD HL,NEXT\n JR NEXT\nNEXT: RET\n', out);
    assert.equal(now.code, 0);
    assert.ok(now.console.endsWith(' \x08' + out + ' written\r\n'));
  });
}
test('progress leaves failure records, prior outputs and cleanup unchanged', async () => {
  const { now } = await compare(long + ' LD A,256\n', 'T.COM', {
    'TED.SES': Buffer.from('session'), 'T.COM': Buffer.from('previous'), 'T.TBG': Buffer.from('debug')
  });
  assert.equal(now.code, 0xff00);
  assert.ok(!Buffer.from(now.files.get('TED.ERR')).includes(8));
});
test('read-only publication clears the mark and preserves files', async () => {
  await compare(long + ' RET\n', 'T.COM', { 'T.COM': Buffer.from('previous') }, { readOnly: ['T.COM'] });
});
test('progress survives streamed output and far word patching', async () => {
  await compare(long + ' DW LAST\n DS 45000,42\nLAST: RET\n', 'T.BIN');
});
test('progress leaves service relocation bytes unchanged', async () => {
  await compare(long + 'ORG $100\nDB \'D\',4,0,1\nDW 0,0,0,0\nDB 0,0,0\nDW 0\nDB "SMALL   "\nINIT: LD HL,0\nXOR A\nRET\nREMOVE: RET\n', 'T.SVC');
});
test('progress spans includes without restarting its sequence', async () => {
  await compare(long + '%INCLUDE "I.ASM"\n RET\n', 'T.COM', { 'I.ASM': Buffer.from(' LD HL,LAST\nLAST: NOP\n') });
});
test('output-write failure clears the mark without changing the diagnostic', async () => {
  await compare(long + ' RET\n', 'T.COM', { 'TED.SES': Buffer.from('session') }, { failWrite: ({ name }) => name === 'T.$$O' || name === 'T.$$$' });
});

test('console BDOS may clobber main registers and IX/IY', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'tas-hostile-console-'));
  try {
    // Instrument only the host shim: exercise the actual unmodified TAS image.
    const source = readFileSync(join(root, 'tools/tas.mjs'), 'utf8');
    const rootLine = 'const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");';
    const returnLine = 'cpu.a = result;';
    const runtime = '@jhlagado/debug80-runtime/z80/runtime';
    assert.ok(source.includes(rootLine) && source.includes(returnLine) && source.includes(runtime));
    writeFileSync(join(dir, 'host.mjs'), source.replace(rootLine, `const ROOT = ${JSON.stringify(root)};`)
      .replace(runtime, import.meta.resolve(runtime))
      .replace(returnLine, `if (cpu.c === 6) {
        cpu.b = 0xa1; cpu.c = 0xb2; cpu.d = 0xc3; cpu.e = 0xd4;
        cpu.ix = 0x1234; cpu.iy = 0x5678;
      }
      ${returnLine}`));
    const hostile = (await import(pathToFileURL(join(dir, 'host.mjs')))).assemble;
    writeFileSync(join(dir, 'T.ASM'), long + ' DW LAST\n DS 45000,42\nLAST: RET\n');
    const options = { dir, root: 'T.ASM', out: 'T.BIN' };
    const good = await assemble(options), actual = await hostile(options);
    assert.equal(actual.code, 0);
    assert.equal(actual.console, good.console);
    assert.deepEqual(actual.files, good.files);
  } finally { rmSync(dir, { recursive: true, force: true }); }
});
