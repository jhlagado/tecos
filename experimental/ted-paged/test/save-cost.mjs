// Design-model checks include independently measured native planning cases.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { saveCost, allocation, capacity } from '../cost.mjs';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const inputPath = resolve(process.argv[2] ?? join(root, 'build/ted-paged/saveplan-space.json'));
const out = resolve(process.argv[3] ?? join(root, 'build/ted-paged/cost.json'));
const inputBytes = readFileSync(inputPath), native = JSON.parse(inputBytes);
const sha = b => createHash('sha256').update(b).digest('hex');
const A = { blockRecords: 16, extentRecords: 128 }, B = { blockRecords: 32, extentRecords: 256 };
const rows = [];

assert.deepEqual(allocation(0, A), { records: 0, bytes: 0, allocatedRecords: 0, directoryEntries: 1 });
assert.deepEqual(allocation(129, A), { records: 129, bytes: 16512, allocatedRecords: 144, directoryEntries: 2 });
assert.deepEqual(allocation(257, B), { records: 257, bytes: 32896, allocatedRecords: 288, directoryEntries: 2 });
for (const p of native.rows) for (const [workDrive, work] of [['A', A], ['B', B]]) for (const layout of ['split', 'append']) {
  const report = saveCost(p, { source: A, work, sourceDrive: 'A', workDrive, physicalRecords: p.sourcePhysicalRecords, layout });
  for (const c of report.candidates) {
    // This is a design comparison, never a writer authorization token.
    assert.equal(c.implementationQualified, false);
    const exact = { ...c.additionalAllocatedRecordsByDrive };
    assert.equal(capacity(c, exact), true);
    for (const [drive, records] of Object.entries(exact)) if (records > 0) {
      assert.equal(capacity(c, { ...exact, [drive]: records - 1 }), false);
    }
    if (p.class === 0) {
      assert.equal(c.sourceDataRecordWrites, 0); assert.equal(c.workFiles.length, 0);
      assert.equal(c.minimumCloseFlushPairs, 0);
      assert.ok(Object.values(c.logicalTransfersBeyondPlanning).every(n => n === 0));
    }
    if (c.name === 'replacement' && p.class !== 0) {
      assert.ok(c.additionalAllocatedRecordsByDrive.A >= Math.ceil(p.bytes / 2048) * 16,
        'new output space is needed while old source remains allocated');
    }
  }
  rows.push({ case: p.case, planClass: p.class, layout, sourceDrive: 'A', workDrive,
    planningSecondsAt4MHz: p.secondsAt4MHz, ...report });
}

const base = { class: 1, sourceLogicalBytes: 65536, bytes: 65536, dirtyRecords: 1, dataRecordWrites: 1, firstDifferentByte: 100 };
const options = { source: A, work: A, sourceDrive: 'A', workDrive: 'A', physicalRecords: 513 };
const split = saveCost(base, { ...options, layout: 'split' }).candidates[0];
const append = saveCost(base, { ...options, layout: 'append' }).candidates[0];
// Eight vs four files, identical 53-record logical payload, different rounding.
assert.equal(split.workFiles.reduce((n, f) => n + f.records, 0), 53);
assert.equal(append.workFiles.reduce((n, f) => n + f.records, 0), 53);
assert.equal(split.additionalAllocatedRecordsByDrive.A, 144);
assert.equal(append.additionalAllocatedRecordsByDrive.A, 80);
assert.equal(split.requiredNewWorkDirectoryEntries, 8);
assert.equal(append.requiredNewWorkDirectoryEntries, 4);
assert.ok(append.minimumCloseFlushPairs < split.minimumCloseFlushPairs);
const dense = saveCost({ ...base, dirtyRecords: 512, dataRecordWrites: 512, firstDifferentByte: 0 }, options);
const peak = c => Object.values(c.additionalAllocatedRecordsByDrive).reduce((a, n) => a + n, 0);
assert.ok(peak(append) < peak(saveCost(base, options).candidates[2]), 'sparse edits favor a small journal space budget');
assert.ok(peak(dense.candidates[2]) < peak(dense.candidates[0]), 'dense edits favor retaining old source plus new replacement');

// A 64-KiB source with a separate SUB record has 513 physical records, not
// 512. A record-mapping page holds 32 entries, so this needs 17 map records.
assert.equal(append.workFiles.find(f => f.name === 'MAP').records, 17);
const paddingPlan = native.rows.find(p => p.case.startsWith('early replacement'));
assert.equal(paddingPlan.lastOutputRecordChanged, false);
assert.equal(paddingPlan.dataRecordWrites, 1);
const paddingCost = saveCost(paddingPlan, { ...options, physicalRecords: paddingPlan.sourcePhysicalRecords });
assert.equal(paddingCost.canonicalEofRecordAllowance, 1);
assert.equal(paddingCost.candidates[0].sourceDataRecordWrites, 2);
const suffixPlan = { ...base, class: 3, bytes: 67584, dirtyRecords: 520, dataRecordWrites: 520, firstDifferentByte: 1024 };
const twoDrives = saveCost(suffixPlan, { ...options, work: B, workDrive: 'B' });
assert.equal(twoDrives.tailRecords, 520);
const suffix = twoDrives.candidates.find(c => c.name === 'suffix');
assert.equal(suffix.additionalAllocatedRecordsByDrive.A, 0, 'existing allocation already accommodates 528 records');
assert.ok(suffix.additionalAllocatedRecordsByDrive.B > 0);
const larger = saveCost({ ...suffixPlan, bytes: 67585 }, { ...options, work: B, workDrive: 'B' }).candidates[1];
assert.equal(larger.additionalAllocatedRecordsByDrive.A, 16, 'crossing source allocation boundary requires another block');
assert.equal(capacity(larger, { A: 0, B: 999999 }), false, 'work space cannot substitute for source-drive space');

for (const bad of [
  { ...base, bytes: -1 }, { ...base, dirtyRecords: 1000 }, { ...base, class: 0 },
  { ...base, firstDifferentByte: 65536 }, { ...base, dataRecordWrites: NaN },
]) assert.throws(() => saveCost(bad, options));
assert.throws(() => saveCost(base, { ...options, physicalRecords: 511 }));
assert.throws(() => saveCost(base, { ...options, sourceDrive: undefined }));
assert.throws(() => allocation(1, { blockRecords: 17, extentRecords: 128 }));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Design-time allocation/logical-transfer comparison; not measured Save, recovery, physical sector upper bounds or writer authorization',
  planningEvidenceSha256: sha(inputBytes), modelSha256: sha(readFileSync(join(root, 'experimental/ted-paged/cost.mjs'))),
  runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))), cases: rows.length, rows }, null, 2) + '\n');
console.log(`Save cost: ${rows.length} native-plan/layout/drive comparisons passed; ${out}`);
