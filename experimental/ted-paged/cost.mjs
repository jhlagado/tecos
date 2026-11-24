// W05 design-time model. Counts logical file transfers and fresh allocation;
// no candidate is a qualified Save/recovery implementation.
const record = 128;
const integer = (n, label) => {
  if (!Number.isSafeInteger(n) || n < 0) throw Error(`invalid ${label}`);
  return n;
};
export function allocation(records, geometry) {
  integer(records, 'records');
  const { blockRecords, extentRecords } = geometry;
  for (const [name, n] of Object.entries({ blockRecords, extentRecords })) {
    integer(n, name);
    if (!n || (n & (n - 1)) || n > 65536) throw Error(`unsupported ${name}`);
  }
  return { records, bytes: records * record,
    allocatedRecords: Math.ceil(records / blockRecords) * blockRecords,
    directoryEntries: Math.max(1, Math.ceil(records / extentRecords)) };
}

export function saveCost(plan, { source, work, sourceDrive, workDrive, physicalRecords, layout = 'append' }) {
  for (const name of ['class', 'sourceLogicalBytes', 'bytes', 'dirtyRecords', 'dataRecordWrites', 'firstDifferentByte'])
    integer(plan[name], name);
  integer(physicalRecords, 'physicalRecords');
  if (plan.class > 5 || Math.ceil(plan.sourceLogicalBytes / record) > physicalRecords)
    throw Error('inconsistent source metadata');
  if (!['append', 'split'].includes(layout)) throw Error('unsupported layout');
  if (!/^[A-P]$/.test(sourceDrive) || !/^[A-P]$/.test(workDrive)) throw Error('explicit drives required');
  if (Math.max(plan.sourceLogicalBytes, plan.bytes) >= 0x1000000 || physicalRecords > 0x20000)
    throw Error('outside native probe size bounds');
  const newRecords = Math.ceil(plan.bytes / record), oldRecords = Math.ceil(plan.sourceLogicalBytes / record);
  if (plan.dataRecordWrites > newRecords || plan.dirtyRecords > Math.max(newRecords, oldRecords))
    throw Error('inconsistent dirty record counts');
  if (plan.dataRecordWrites > plan.dirtyRecords ||
    ((plan.class === 0 || plan.class === 1 || plan.class === 5) && plan.bytes !== plan.sourceLogicalBytes) ||
    ((plan.class === 2 || plan.class === 3) && plan.bytes <= plan.sourceLogicalBytes) ||
    (plan.class === 4 && plan.bytes >= plan.sourceLogicalBytes)) throw Error('inconsistent plan class');
  if ((plan.class === 0) !== (plan.dirtyRecords === 0)) throw Error('inconsistent unchanged classification');
  const unchanged = plan.class === 0;
  if (plan.lastOutputRecordChanged !== undefined && typeof plan.lastOutputRecordChanged !== 'boolean')
    throw Error('invalid final record flag');
  // Changed Save canonicalizes the partial final physical record even if its
  // logical text is unchanged. The stream can prove it is already included.
  const selectiveRecords = Math.min(newRecords, plan.dataRecordWrites +
    (!unchanged && plan.bytes % record && plan.lastOutputRecordChanged !== true ? 1 : 0));
  const canonicalEofRecordAllowance = selectiveRecords - plan.dataRecordWrites;
  const tailRecords = unchanged ? 0 : Math.max(newRecords, oldRecords) - Math.floor(plan.firstDifferentByte / record);
  if (tailRecords < 0 || (!unchanged && plan.firstDifferentByte >= Math.max(plan.bytes, plan.sourceLogicalBytes)))
    throw Error('invalid first difference');
  if (plan.dirtyRecords > tailRecords) throw Error('dirty records precede first difference');
  const mapRecords = Math.ceil(physicalRecords / 32);
  const sourceAllocation = allocation(physicalRecords, source).allocatedRecords;
  const targetAllocation = allocation(newRecords, source).allocatedRecords;
  const files = n => layout === 'split'
    ? [{ name: 'J0', records: 4 * (n + 1) }, { name: 'J1', records: 4 * (n + 1) },
      ...['P0', 'P1', 'C0', 'C1'].map(name => ({ name, records: 4 })),
      { name: 'BASE', records: 4 * n }, { name: 'MAP', records: mapRecords }]
    : [{ name: 'J0', records: 4 * (n + 3) }, { name: 'J1', records: 4 * (n + 3) },
      { name: 'BASE', records: 4 * n }, { name: 'MAP', records: mapRecords }];
  function candidate(name, n, { replacement = false, sourceGrowth = 0, limitations }) {
    const workFiles = (unchanged ? [] : files(n)).map(f => ({ ...f, ...allocation(f.records, work) }));
    // Replacement retains the original file by verified rename/recovery,
    // rather than duplicating before/after packets for all output records.
    if (replacement && !unchanged) {
      const manifests = layout === 'split'
        ? ['J0', 'J1', 'P0', 'P1', 'C0', 'C1'].map(name => ({ name, records: 4 }))
        : ['J0', 'J1'].map(name => ({ name, records: 12 }));
      workFiles.splice(0, workFiles.length, ...manifests.map(f => ({ ...f, ...allocation(f.records, work) })));
    }
    const workAllocation = workFiles.reduce((a, f) => a + f.allocatedRecords, 0);
    const workWrites = workFiles.reduce((a, f) => a + f.records, 0);
    const sourceExtra = unchanged ? 0 : replacement ? targetAllocation : sourceGrowth;
    const byDrive = { [workDrive]: workAllocation };
    byDrive[sourceDrive] = (byDrive[sourceDrive] ?? 0) + sourceExtra;
    const outputRecords = unchanged ? 0 : replacement ? newRecords : name === 'suffix' ? Math.max(0, newRecords - Math.floor(plan.firstDifferentByte / record)) : n;
    return { name, implementationQualified: false, workFiles,
      additionalAllocatedRecordsByDrive: byDrive,
      requiredNewWorkDirectoryEntries: workFiles.reduce((a, f) => a + f.directoryEntries, 0),
      requiredNewSourceDirectoryEntries: unchanged ? 0 : replacement ? allocation(newRecords, source).directoryEntries
        : Math.max(0, allocation(newRecords, source).directoryEntries - allocation(physicalRecords, source).directoryEntries),
      sourceDataRecordWrites: outputRecords,
      // Beyond measured planning. Original-view map building shares the
      // captured before-images; every packet is read back before mutation.
      logicalTransfersBeyondPlanning: {
        freshSourceValidationReads: unchanged ? 0 : physicalRecords,
        beforeImageSourceReads: unchanged || replacement ? 0 : Math.min(n, physicalRecords),
        acceptedTextRecordFetches: unchanged ? 0 : replacement ? newRecords : n,
        privateRecordWrites: workWrites,
        privateVerificationReads: workWrites,
        journalReplayReads: unchanged || replacement ? 0 : 4 * n,
        sourceDataRecordWrites: outputRecords,
        finalSourceVerificationReads: unchanged ? 0 : replacement ? newRecords : Math.max(physicalRecords, newRecords),
      },
      minimumCloseFlushPairs: unchanged ? 0 : workFiles.length + (layout === 'append' ? 2 : 0) + 2,
      // Each non-atomic rename may visit multiple directory entries;
      // retain original backing instead of deleting it during Save.
      replacementDirectoryEntryRenames: unchanged || !replacement ? 0
        : allocation(physicalRecords, source).directoryEntries + allocation(newRecords, source).directoryEntries,
      assumptions: ['fresh allocation; no credit for existing private capacity',
        'full original-view map rewritten privately; every changed record counted as a first backup',
        'packet=512 bytes; header/prepare/commit=512 bytes each per journal copy',
        'planning costs reported separately; logical transfers are not physical sector traffic',
        'extra zero-fill reservation pass, if used, adds another private write pass',
        'metadata/search/allocation/cache write amplification and failure recovery require native measurement'],
      limitations };
  }
  return { model: 'packet-layout-v1', layout, physicalRecords, newRecords, tailRecords, canonicalEofRecordAllowance,
    candidates: [
      candidate('selective', selectiveRecords, { sourceGrowth: Math.max(0, targetAllocation - sourceAllocation), limitations: plan.class === 1 || unchanged
        ? ['stable-offset recovery and original-view layer not implemented']
        : ['classification requires W08; existing-record path not selected automatically'] }),
      candidate('suffix', tailRecords, { sourceGrowth: Math.max(0, targetAllocation - sourceAllocation),
        limitations: ['safe traversal and recovery not implemented', 'growth rollback/shrink require a supported size operation; BDOS 99 is unavailable'] }),
      candidate('replacement', 0, { replacement: true,
        limitations: ['non-atomic multi-extent rename/restart protocol not implemented', 'pre-existing destination names must be refused',
          'old source/overlay must remain available to original spans and undo'] }),
    ] };
}

export function capacity(cost, available) {
  return Object.entries(cost.additionalAllocatedRecordsByDrive).every(([drive, records]) =>
    Number.isSafeInteger(available[drive]) && available[drive] >= records);
}
