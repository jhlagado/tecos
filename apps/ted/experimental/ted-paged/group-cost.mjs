// Allocation accounting for the implemented fixed-size group journal.
// A host planning aid, not a reservation, ownership proof or Save permission.
import { allocation } from './cost.mjs';
const limit = 0x20000;
const count = (n, name, max = limit) => {
  if (!Number.isSafeInteger(n) || n < 0 || n > max) throw Error(`invalid ${name}`);
  return n;
};
const drive = d => { if (!/^[A-P]$/.test(d)) throw Error('explicit drive required'); return d; };
function records(values, physical, label) {
  if (!Array.isArray(values)) throw Error(`invalid ${label}`);
  const result = new Set();
  for (const n of values) {
    count(n, label); if (n >= physical || result.has(n)) throw Error(`invalid ${label}`);
    result.add(n);
  }
  return result;
}
export function groupCost({ physicalRecords, dirtyRecords, backedRecords = [],
  sourceDrive, workDrive, geometries, scratch = [], witnessesPresent = false }) {
  count(physicalRecords, 'physicalRecords'); drive(sourceDrive); drive(workDrive);
  if (typeof witnessesPresent !== 'boolean' || !Array.isArray(scratch)) throw Error('invalid live state');
  const dirty = records(dirtyRecords, physicalRecords, 'dirty record');
  const backed = records(backedRecords, physicalRecords, 'backed record');
  const groups = [...new Set([...dirty].map(n => Math.floor(n / 4) * 4))].sort((a,b) => a-b);
  const touched = groups.flatMap(start => Array.from({length:Math.min(4,physicalRecords-start)},(_,i)=>start+i));
  const finalBacked = new Set([...backed, ...touched]);
  const journalRecordsEach = groups.length ? 8 + 12 * groups.length : 0;
  // These are actual random-file/OVBACK probe bounds, not a document-size goal.
  count(journalRecordsEach, 'journal records'); count(finalBacked.size * 4, 'original backing records');
  const names = new Set(['SOURCE.TXT','EDIT.OVB','EDIT.JA0','EDIT.JA1','EDIT.WT0','EDIT.WT1']);
  const existing = scratch.map(f => {
    if (!f || typeof f.name !== 'string' || names.has(f.name)) throw Error('invalid scratch name');
    names.add(f.name); drive(f.drive); count(f.records, 'scratch records'); return {...f};
  });
  const file = (name, records, onDrive) => {
    const g = geometries?.[onDrive]; if (!g) throw Error('missing drive geometry');
    return {name, drive:onDrive, ...allocation(records,g)};
  };
  function state({orig=backed.size, journals=false, witnesses=witnessesPresent}={}) {
    const files = [file('SOURCE.TXT', physicalRecords, sourceDrive),
      ...existing.map(f=>file(f.name,f.records,f.drive)),file('EDIT.OVB',orig*4,workDrive)];
    if (journals) for (const n of ['EDIT.JA0','EDIT.JA1']) files.push(file(n,journalRecordsEach,workDrive));
    if (witnesses) for (const n of ['EDIT.WT0','EDIT.WT1']) files.push(file(n,1,workDrive));
    const byDrive = {};
    for (const f of files) {
      const t = byDrive[f.drive] ??= {allocatedRecords:0,directoryEntries:0};
      t.allocatedRecords += f.allocatedRecords; t.directoryEntries += f.directoryEntries;
    }
    return {files,byDrive};
  }
  const before = state(), prepared = state({orig:finalBacked.size,journals:groups.length>0});
  const retirementPeak = state({orig:finalBacked.size,journals:groups.length>0,
    witnesses:groups.length>0 || witnessesPresent});
  const retired = state({orig:finalBacked.size,witnesses:groups.length>0 || witnessesPresent});
  const additionalPeakByDrive = {};
  for (const [d, t] of Object.entries(retirementPeak.byDrive)) additionalPeakByDrive[d] = {
    allocatedRecords:t.allocatedRecords-before.byDrive[d].allocatedRecords,
    directoryEntries:t.directoryEntries-before.byDrive[d].directoryEntries};
  return {model:'fixed-group-v2', implementationQualified:false, physicalRecords,
    dirtyRecords:[...dirty].sort((a,b)=>a-b), groups, touchedRecords:touched,
    newBackupRecords:touched.filter(n=>!backed.has(n)), retainedBackupRecords:[...finalBacked].sort((a,b)=>a-b),
    journalRecordsEach, sourceRecordWrites:dirty.size, rollbackRecordWrites:touched.length, referenceSourceRecordWrites:touched.length, before, prepared,
    committed:prepared, retirementPeak, retired, additionalPeakByDrive,
    assumptions:['successful new transaction after prior journals were retired; no pre-existing unknown names',
      'accepted edit-store/index high-water lengths supplied, not predicted',
      'each touched original record backed once; current-before journal images remain distinct',
      'completion witnesses allocated before journal deletion; source size unchanged',
      'failure/undo/compaction storage and filesystem/controller amplification not bounded']};
}
