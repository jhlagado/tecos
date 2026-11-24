// Explicit serialized-size and rounding expectations for the current writer.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';
import {groupCost} from '../group-cost.mjs';
const geometries={A:{blockRecords:16,extentRecords:128},B:{blockRecords:32,extentRecords:256}};
const options={physicalRecords:513,dirtyRecords:[0],sourceDrive:'A',workDrive:'A',geometries};
const sparse=groupCost(options),byName=(phase,name)=>phase.files.find(f=>f.name===name);
assert.equal(sparse.journalRecordsEach,20); // Header4 + group12 + terminal4.
assert.equal(byName(sparse.prepared,'EDIT.OVB').records,16); // Four originals, four records each.
assert.equal(sparse.sourceRecordWrites,1); // Only the changed live record is written.
assert.equal(sparse.rollbackRecordWrites,4);assert.equal(sparse.referenceSourceRecordWrites,4);
assert.equal(sparse.additionalPeakByDrive.A.allocatedRecords*128,14336);
assert.equal(sparse.additionalPeakByDrive.A.directoryEntries,4); // Two journals plus two witnesses.
assert.equal(byName(sparse.retirementPeak,'EDIT.WT0').allocatedRecords,16);
assert.equal(byName(sparse.retirementPeak,'EDIT.WT0').directoryEntries,1);
assert.equal(byName(sparse.before,'EDIT.OVB').directoryEntries,1); // Empty names consume directory entries.
const last=groupCost({...options,dirtyRecords:[512]});
assert.equal(last.sourceRecordWrites,1);assert.deepEqual(last.newBackupRecords,[512]);
assert.equal(byName(last.prepared,'EDIT.OVB').records,4);
const repeat=groupCost({...options,dirtyRecords:[0,512],backedRecords:[0,1,2,3],witnessesPresent:true});
assert.deepEqual(repeat.newBackupRecords,[512]);assert.equal(repeat.sourceRecordWrites,2);assert.equal(repeat.rollbackRecordWrites,5);
assert.equal(repeat.journalRecordsEach,32);assert.equal(repeat.additionalPeakByDrive.A.directoryEntries,2);
const none=groupCost({...options,dirtyRecords:[],backedRecords:repeat.retainedBackupRecords,witnessesPresent:true});
assert.equal(none.journalRecordsEach,0);assert.deepEqual(none.before,none.retired);
assert.deepEqual(none.additionalPeakByDrive.A,{allocatedRecords:0,directoryEntries:0});
const dense=groupCost({...options,dirtyRecords:Array.from({length:512},(_,i)=>i)});
assert.equal(dense.groups.length,128);assert.equal(dense.journalRecordsEach,1544);
assert.equal(byName(dense.prepared,'EDIT.JA0').directoryEntries,13);
assert.equal(dense.additionalPeakByDrive.A.allocatedRecords*128,663552);
const cross=groupCost({...options,workDrive:'B',dirtyRecords:Array.from({length:512},(_,i)=>i),
  scratch:[{name:'EDIT.$$$',drive:'A',records:512},{name:'EDIT.IXA',drive:'A',records:1},{name:'EDIT.IXB',drive:'A',records:1}]});
assert.equal(cross.additionalPeakByDrive.A.allocatedRecords,0);
assert.equal(cross.additionalPeakByDrive.B.allocatedRecords*128,671744);
assert.equal(byName(cross.prepared,'EDIT.JA0').directoryEntries,7);
assert.equal(byName(cross.retirementPeak,'EDIT.WT0').allocatedRecords,32);
assert.equal(cross.before.byDrive.A.allocatedRecords*128,137216); // Source67584 + data65536 + indices4096.
for(const patch of [{physicalRecords:-1},{physicalRecords:513.5},{dirtyRecords:[513]},
  {dirtyRecords:[0,0]},{backedRecords:[-1]},{backedRecords:[513]},{sourceDrive:'a'},
  {workDrive:'Q'},{witnessesPresent:1},{scratch:[{name:'EDIT.JA0',drive:'A',records:1}]},
  {scratch:[{name:'X',drive:'A',records:1},{name:'X',drive:'A',records:0}]},
  {geometries:{A:{blockRecords:17,extentRecords:128}}},
  {physicalRecords:131072,dirtyRecords:Array.from({length:32769},(_,i)=>i)},
  {physicalRecords:131072,backedRecords:Array.from({length:32769},(_,i)=>i)}])
  assert.throws(()=>groupCost({...options,...patch}));
console.log('Group-cost boundaries, per-file rounding, retained originals, witness peak and 14 invalid inputs passed');

const root=resolve(dirname(fileURLToPath(import.meta.url)),'../../..');
const out=resolve(process.argv[2]??join(root,'build/ted-paged/group-cost-check.json'));
const sha=b=>createHash('sha256').update(b).digest('hex');
mkdirSync(dirname(out),{recursive:true});
writeFileSync(out,JSON.stringify({scope:'Host exact-format allocation boundary checks; no native execution, reservation or qualification permission',
  node:process.version,validScenarios:6,invalidInputs:14,
  runnerSha256:sha(readFileSync(fileURLToPath(import.meta.url))),
  modelSha256:sha(readFileSync(join(root,'experimental/ted-paged/group-cost.mjs'))),
  allocationSha256:sha(readFileSync(join(root,'experimental/ted-paged/cost.mjs'))),
  samples:[sparse,last,repeat,none,dense,cross]},null,2)+'\n');
