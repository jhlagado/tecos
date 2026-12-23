// Observe actual committed card writes.
// A proof cannot release the frozen
// lease until its supplement is reviewed.
import { createHash } from 'node:crypto';
import { FIRMWARE } from './monitor.mjs';

const OLD = Buffer.from('ORIGINAL KEEP SENTINEL\r\n', 'latin1');
const NEW = Buffer.from('NEW EDITOR TEXT', 'latin1');
const SAFE = Buffer.from('UNRELATED SAFE SENTINEL\r\n', 'latin1');
const LIMITS = Object.freeze({ cardBytes: 3145728, writes: 1024,
  writeBytes: 2000000, checkpoints: 5, episodes: 2 });
const USERNO = 48779, ROVEC = 48783;
const proofs = new WeakMap();
const need = (ok, code) => { if (!ok) throw new Error(code); };
const clone = value => JSON.parse(JSON.stringify(value));
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const hash = value => createHash('sha256').update(value).digest('hex');
const record = value => { const bytes = Buffer.alloc(128, 26); bytes.set(value); return bytes; };
const fingerprint = token => hash(Buffer.from(JSON.stringify({ top: token.top, stack: token.stack,
  readOnly: token.readOnly, config: token.config, cpu: token.cpu, selected: token.selected,
  startCycle: token.startCycle, startTecCycle: token.startTecCycle,
  acquisitionCalls: token.acquisitionCalls, keyCount: token.keyCount,
  predecessor: token.predecessor }), 'utf8'));

export function consumeCardProof(proof, machine, token) {
  const row = proofs.get(proof);
  need(row && row.used === false && row.machine === machine &&
    row.tokenFingerprint === fingerprint(token), 'XR02_CARD_RELEASE_PROOF_IDENTITY');
  row.check();
  row.used = true;
  return clone(row.receipt);
}

export function createCardAccount({ volumeTools, deadline }) {
  const { parseContainer, findVolume, volumePayload, CpmVolume } = volumeTools ?? {};
  need([parseContainer, findVolume, volumePayload, CpmVolume].every(x => typeof x === 'function') &&
    Number.isFinite(deadline), 'XR02_CARD_ACTUAL_PROVIDER_INTERFACE');
  let m = null, monitor = null, image = null, initial = null, nativeImage = null;
  let state = 'UNATTACHED', primaryFailure, hasFailure = false, failure = null;
  let current = null, last = null, writeBytes = 0, overflowWrite = null;
  const writes = [], points = [], episodes = [];
  const clock = () => need(performance.now() < deadline, 'XR02_CARD_HOST_DEADLINE');
  const text = error => { try { return String(error); } catch { return 'unprintable exception'; } };
  function fail(error, phase) {
    if (hasFailure) return;
    hasFailure = true; primaryFailure = error; state = 'FAILED';
    failure = { phase, error: text(error), contextFailures: [] };
    for (const [name, get] of [
      ['cycle', () => m?.cycles ?? null], ['pc', () => m?.pc ?? null],
      ['cardSha256', () => image ? hash(image) : null],
      ['imageIdentityStillBound', () => m ? m.sdImage === image && m.sd.image === image : null],
      ['cpu', () => m ? m.cpu.captureCpuState() : null],
      ['monitor', () => monitor ? monitor.failureSnapshot() : null],
      ['overflowWrite', () => overflowWrite],
    ]) {
      try { failure[name] = clone(get()); }
      catch (secondary) { failure.contextFailures.push({ name, error: text(secondary) }); }
    }
    if (monitor) try { monitor.stop(); }
    catch (secondary) { failure.contextFailures.push({ name: 'monitor.stop', error: text(secondary) }); }
  }
  function guard(phase, action) {
    if (hasFailure) throw primaryFailure;
    try { return action(); }
    catch (error) { fail(error, phase); throw error; }
  }
  function bounded() {
    if (hasFailure) throw primaryFailure;
    clock();
    need(m && m.sdImage === image && m.sd.image === image &&
      image instanceof Uint8Array && image.length === initial.length,
      'XR02_CARD_MACHINE_IMAGE_IDENTITY');
  }
  function sameBytes(a, b, code) {
    need(a.length === b.length, code);
    for (let i = 0; i < a.length; i++) {
      if ((i & 65535) === 0) clock();
      need(a[i] === b[i], code);
    }
  }
  function disk(card, drive) {
    clock();
    const info = parseContainer(card);
    need(info.drives === 2 && info.volumes.length === 2 && info.minor === 1 &&
      info.containerBlocks === 6144 && card.length === LIMITS.cardBytes,
      'XR02_CARD_TWO_VOLUME_PROFILE');
    for (const letter of ['A', 'B']) {
      const v = findVolume(info, letter);
      need(v.drive === letter && v.label === 'MODEL' + letter && v.g.name === 'G1M' &&
        v.start === (letter === 'A' ? 2048 : 4096) && v.length === 2048 &&
        v.id === (letter === 'A' ? 1 : 2) && v.geometry === 2 && v.flags === 0 && v.cache === 0 &&
        v.readOnly === false && v.writeBehind === false, 'XR02_CARD_WRITABLE_G1M_PROFILE');
    }
    const v = findVolume(info, drive);
    return { descriptor: v, disk: new CpmVolume(volumePayload(card, v), v.g, { readOnly: true }) };
  }
  function identity(card, drive, name, expected) {
    const { descriptor, disk: d } = disk(card, drive);
    need(d.verify().length === 0, 'XR02_CARD_DIRECTORY_STRUCTURAL_DAMAGE');
    const entries = d.scan().filter(x => x.user === 0 && x.name === name);
    need(entries.length === 1 && entries[0].extent === 0 && entries[0].rc === 1 &&
      entries[0].blocks.length === 1, 'XR02_CARD_ONE_EXTENT_ONE_RECORD');
    const entry = entries[0], block = entry.blocks[0];
    need(Number.isInteger(block) && block >= d.g.dirBlocks && block <= d.d.dsm,
      'XR02_CARD_TARGET_ALLOCATION_RANGE');
    const raw = Buffer.from(d.entry(entry.index));
    const fullBlock = Buffer.from(d.data.subarray(block * d.blockBytes, (block + 1) * d.blockBytes));
    sameBytes(fullBlock.subarray(0, 128), record(expected), 'XR02_CARD_PHYSICAL_SENTINEL_PAYLOAD');
    sameBytes(d.read(name), record(expected), 'XR02_CARD_LOGICAL_SENTINEL_PAYLOAD');
    return { drive, name, entry: clone(entry), raw, fullBlock,
      attributeOffset: descriptor.start * 512 + entry.index * 32 + 9 };
  }
  function preserveFile(before, after, drive, name) {
    const left = disk(before, drive).disk, right = disk(after, drive).disk;
    const a = left.scan().filter(x => x.user === 0 && x.name === name);
    const b = right.scan().filter(x => x.user === 0 && x.name === name);
    need(a.length > 0 && equal(a, b), 'XR02_CARD_PRESERVED_FILE_IDENTITY');
    for (const entry of a) {
      sameBytes(left.entry(entry.index), right.entry(entry.index), 'XR02_CARD_PRESERVED_RAW_ENTRY');
      for (const block of entry.blocks) {
        const lo = block * left.blockBytes;
        sameBytes(left.data.subarray(lo, lo + left.blockBytes),
          right.data.subarray(lo, lo + right.blockBytes), 'XR02_CARD_PRESERVED_ALLOCATION_BLOCK');
      }
    }
  }
  function noWorkNames(card) {
    const d = disk(card, 'A').disk;
    need(!d.scan().some(x => x.user === 0 && ['KEEP.$$$', 'KEEP.BAK'].includes(x.name)),
      'XR02_CARD_UNEXPECTED_WORK_NAME');
  }
  function replay(card) {
    bounded();
    const actual = Buffer.from(initial);
    for (const row of writes) {
      clock();
      need(row.actualCommitOccurred === true && row.callbackReturned === true &&
        Number.isInteger(row.start) && row.start >= 0 && row.start + 512 <= actual.length &&
        row.bytesHex.length === 1024, 'XR02_CARD_REPLAY_ROW');
      actual.set(Buffer.from(row.bytesHex, 'hex'), row.start);
    }
    sameBytes(actual, card, 'XR02_CARD_COMPLETE_WRITE_REPLAY');
  }
  function checkpoint(name) {
    bounded(); need(points.length < LIMITS.checkpoints, 'XR02_CARD_CHECKPOINT_CAP');
    const card = Buffer.from(image);
    replay(card);
    const point = { name, cycle: m.cycles, pc: m.pc, writes: writes.length, sha256: hash(card) };
    points.push(point);
    return { card, point };
  }
  function fields(lease) {
    const view = lease.capture();
    need(view.symbols && view.originalNativeComSha256 === hash(nativeImage), 'XR02_CARD_NATIVE_IMAGE_JOIN');
    const s = view.symbols;
    for (const name of ['FCB', 'TRAFCB', 'TEXTBASE', 'TEXCAP', 'DOCGAPST', 'DOCGAPEN', 'LENGTH', 'CURSOR', 'FLAGS'])
      need(Number.isInteger(s[name]), 'XR02_CARD_NATIVE_STORAGE_SYMBOL');
    need(s.FCB === 9216 && s.TRAFCB === 9252 && s.TEXTBASE === 13802,
      'XR02_CARD_FIXED_STORAGE');
    const word = a => m.read(a) | m.read(a + 1) << 8;
    const length = word(s.LENGTH), start = word(s.DOCGAPST), end = word(s.DOCGAPEN), cap = word(s.TEXCAP);
    need(start <= end && end <= cap && length === cap - (end - start) && word(s.CURSOR) <= length &&
      s.TEXTBASE + cap <= 65536, 'XR02_CARD_DOCUMENT_BOUNDS');
    const document = Buffer.from(Array.from({ length }, (_, i) =>
      m.read(s.TEXTBASE + (i < start ? i : i + end - start))));
    const fcb = Array.from({ length: 36 }, (_, i) => m.read(s.FCB + i));
    return { view, document, fcb, cpu: m.cpu.captureCpuState(), cursor: word(s.CURSOR), flags: m.read(s.FLAGS) };
  }
  function context() {
    need(m.symbols instanceof Map && m.symbols.get('ROVEC') === ROVEC &&
      m.symbols.get('USERNO') === USERNO && m.read(USERNO) === 0 &&
      m.read(FIRMWARE.CURDRV) === 0 && m.read(FIRMWARE.DEFDRV) === 0 &&
      m.read(FIRMWARE.ERRMODE) === 0 && (m.read(ROVEC) & 1) === 0,
      'XR02_CARD_A_USER0_WRITABLE_DEFAULT_BDOS');
  }
  const api = Object.freeze({
    limits: LIMITS,
    onSdWrite(actualImage) {
      return guard('actual-sd-commit', () => {
        need(m && image && actualImage === image && m.sdImage === image && m.sd.image === image,
          'XR02_CARD_CALLBACK_IMAGE_IDENTITY');
        const write = m.sd.writeState;
        need(write && Number.isInteger(write.start) && write.start >= 0 && write.start + 512 <= image.length &&
          write.buffer instanceof Uint8Array && write.buffer.length === 512 && write.index === 512 &&
          write.crcRemaining === 0, 'XR02_CARD_ACTUAL_WRITE_STATE');
        const row = { sequence: writes.length + 1, start: write.start,
          bytesHex: Buffer.from(write.buffer).toString('hex'), cycle: m.cycles, pc: m.pc,
          actualCommitOccurred: true, callbackReturned: false };
        overflowWrite = row;
        sameBytes(image.subarray(row.start, row.start + 512), write.buffer, 'XR02_CARD_COMMIT_IMAGE_BYTES');
        const length = Buffer.byteLength(JSON.stringify(row)) + 1;
        need(writes.length < LIMITS.writes && writeBytes + length <= LIMITS.writeBytes,
          'XR02_CARD_COMMITTED_WRITE_BOUND');
        writeBytes += length; writes.push(row); overflowWrite = null;
        clock();
        row.callbackReturned = true;
      });
    },
    attach(machine, guestMonitor, com) {
      return guard('attach-before-boot', () => {
        need(state === 'UNATTACHED' && machine && machine.pc === 0 && machine.cycles === 0 &&
          machine.sdImage instanceof Uint8Array && machine.sdImage.length > 0 &&
          machine.sdImage.length === LIMITS.cardBytes && machine.sd?.image === machine.sdImage &&
          machine.sd.onWrite === api.onSdWrite && typeof guestMonitor?.capture === 'function' &&
          typeof guestMonitor?.failureSnapshot === 'function' && typeof guestMonitor?.stop === 'function' &&
          com instanceof Uint8Array && com.length > 0 && com.length <= 65279,
          'XR02_CARD_ATTACH_IDENTITY_PROFILE');
        m = machine; monitor = guestMonitor; image = m.sdImage;
        initial = Buffer.from(image); nativeImage = Buffer.from(com);
        clock();
        const d = disk(initial, 'A').disk;
        for (const drive of ['A', 'B']) {
          const entries = disk(initial, drive).disk.scan();
          const names = drive === 'A' ? ['KEEP.TXT', 'SAFE.TXT', 'TED.COM'] : ['SAFE.TXT'];
          need(equal(entries.map(x => x.name).sort(), names) &&
            entries.every(x => x.user === 0 && x.readOnly === false && x.system === false),
            'XR02_CARD_CLOSED_INITIAL_DIRECTORY');
        }
        const installed = d.read('TED.COM');
        need(installed.length === Math.ceil(com.length / 128) * 128, 'XR02_CARD_TED_FILE_LENGTH');
        sameBytes(installed.subarray(0, com.length), nativeImage, 'XR02_CARD_TED_FILE_IMAGE');
        need(installed.subarray(com.length).every(x => x === 0), 'XR02_CARD_TED_FILE_PADDING');
        const keep = identity(initial, 'A', 'KEEP.TXT', OLD);
        need(keep.entry.readOnly === false, 'XR02_CARD_INITIAL_KEEP_WRITABLE');
        for (const drive of ['A', 'B']) identity(initial, drive, 'SAFE.TXT', SAFE);
        noWorkNames(initial); state = 'ATTACHED';
        const first = checkpoint('attached');
        return { receipt: clone(first.point), artifacts: { initialCard: first.card } };
      });
    },
    begin(lease, kind) {
      return guard('before-fixture', () => {
        bounded(); context();
        need(typeof lease?.capture === 'function' && typeof lease?.active === 'function' && lease.active() === false &&
          current === null && episodes.length < LIMITS.episodes &&
          ((kind === 'set' && state === 'ATTACHED' && episodes.length === 0) ||
           (kind === 'clear' && state === 'PROOF_ISSUED' && episodes.length === 1 && last?.used === true &&
            last.lease.active() === false && lease !== last.lease)), 'XR02_CARD_CLOSED_EPISODE_ORDER');
        const before = fields(lease);
        need(before.view.status === 'IDLE' && before.view.token === null && (before.flags & 129) === 1,
          'XR02_CARD_DIRTY_NAMED_PRECONDITION');
        const expected = kind === 'set' ? Buffer.concat([NEW, OLD]) : Buffer.concat([NEW, Buffer.from('!'), OLD]);
        sameBytes(before.document, expected, 'XR02_CARD_REAL_EDIT_DOCUMENT');
        need(before.cursor === (kind === 'set' ? NEW.length : NEW.length + 1) &&
          [0, 1].includes(before.fcb[0]) &&
          Buffer.from(before.fcb.slice(1, 12).map(x => x & 127)).equals(Buffer.from('KEEP    TXT')) &&
          (kind !== 'set' || (before.fcb[9] & 128) === 0), 'XR02_CARD_SELECTED_FCB_PREMISE');
        const checkpointBefore = checkpoint('before-' + kind);
        const target = identity(checkpointBefore.card, 'A', 'KEEP.TXT', OLD);
        need(target.entry.readOnly === (kind === 'clear'), 'XR02_CARD_DIRECTORY_ATTRIBUTE_PREMISE');
        for (const drive of ['A', 'B']) identity(checkpointBefore.card, drive, 'SAFE.TXT', SAFE);
        noWorkNames(checkpointBefore.card);
        const observed = monitor.capture();
        need(!observed.pending && !observed.front && !observed.queued && observed.stopped === false,
          'XR02_CARD_PENDING_NATIVE_CALL');
        current = { kind, lease, before, card: checkpointBefore.card, target,
          point: checkpointBefore.point, cycle: m.cycles, tecCycle: m.tec1g.state.timing.cycleClock.now(),
          calls: observed.callCount, keys: observed.keyCount, initialWrite: writes.length };
        state = 'PRECONDITION_RECORDED';
        return { receipt: clone({ state, fixtureQualified: false, tokenReleased: false,
          kind, point: current.point, documentHex: before.document.toString('hex'), fcb: before.fcb }),
          artifacts: { beforeCard: checkpointBefore.card } };
      });
    },
    finish(lease) {
      return guard('after-fixture-card-proof', () => {
        bounded(); context();
        need(state === 'PRECONDITION_RECORDED' && current && current.lease === lease && lease.active() === true,
          'XR02_CARD_FINISH_EPISODE_IDENTITY');
        const after = fields(lease), t = after.view.token;
        need(after.view.status === 'HELD_PENDING_CARD_PROOF' && t &&
          t.readOnly === (current.kind === 'set') && t.startCycle === current.cycle &&
          t.startTecCycle === current.tecCycle && t.acquisitionCalls === current.calls &&
          t.keyCount === current.keys && equal(t.cpu, current.before.cpu) && equal(t.selected, current.before.fcb),
          'XR02_CARD_CONTINUOUS_TOKEN_JOIN');
        sameBytes(after.document, current.before.document, 'XR02_CARD_FIXTURE_DOCUMENT_PRESERVED');
        need(equal(after.fcb, current.before.fcb) && after.cursor === current.before.cursor &&
          after.flags === current.before.flags && equal(after.cpu, current.before.cpu),
          'XR02_CARD_FIXTURE_FCB_CPU_FLAGS_CURSOR');
        const observed = monitor.capture();
        need(observed.callCount === current.calls + 3 && observed.keyCount === current.keys &&
          !observed.pending && !observed.front && !observed.queued && observed.stopped === false,
          'XR02_CARD_EXACT_THREE_CALLS_NO_INPUT');
        need(after.view.stages.length === 3 && after.view.stages.every((stage, i) =>
          stage.index === i && stage.service === [30, 48, 15][i] && stage.restored === true &&
          stage.call.id === current.calls + i + 1 && stage.call.outcome?.kind === 'matched-retword' &&
          equal(stage.call, observed.calls[current.calls + i])), 'XR02_CARD_REAL_STAGE_LEDGER_JOIN');
        const open = after.view.stages[2];
        need(open.call.outcome.a >= 0 && open.call.outcome.a <= 3 &&
          open.input[9] >> 7 === 0 && (open.output[9] & 128) === (t.readOnly ? 128 : 0),
          'XR02_CARD_INDEPENDENT_OPEN_OUTPUT');
        const checkpointAfter = checkpoint('after-' + current.kind);
        const target = identity(checkpointAfter.card, 'A', 'KEEP.TXT', OLD);
        need(target.entry.readOnly === t.readOnly && target.entry.index === current.target.entry.index &&
          target.attributeOffset === current.target.attributeOffset &&
          equal(target.entry.blocks, current.target.entry.blocks), 'XR02_CARD_DIRECTORY_RO_IDENTITY');
        sameBytes(target.fullBlock, current.target.fullBlock, 'XR02_CARD_TARGET_FULL_ALLOCATION_PRESERVED');
        const expectedRaw = Buffer.from(current.target.raw);
        expectedRaw[9] = t.readOnly ? expectedRaw[9] | 128 : expectedRaw[9] & 127;
        sameBytes(target.raw, expectedRaw, 'XR02_CARD_ONLY_TARGET_ATTRIBUTE_CHANGED');
        for (const drive of ['A', 'B']) {
          identity(checkpointAfter.card, drive, 'SAFE.TXT', SAFE);
          preserveFile(current.card, checkpointAfter.card, drive, 'SAFE.TXT');
        }
        preserveFile(current.card, checkpointAfter.card, 'A', 'TED.COM');
        noWorkNames(checkpointAfter.card);
        const expectedCard = Buffer.from(current.card);
        expectedCard[target.attributeOffset] = expectedRaw[9];
        sameBytes(checkpointAfter.card, expectedCard, 'XR02_CARD_OTHER_BYTES_CHANGED_HELD');
        const receipt = { state: 'CARD_CONJUNCTION_PENDING_RELEASE_REVIEW', fixtureQualified: false,
          tokenReleased: false, nativeComplete: false, kind: current.kind,
          before: current.point, after: checkpointAfter.point, initialWrite: current.initialWrite,
          committedWriteCount: writes.length - current.initialWrite,
          selectedFcbUnchanged: true, selectedInputRoClear: current.kind === 'set' ? true : null,
          directoryReadOnly: target.entry.readOnly, freshOpenInputRoClear: true,
          freshOpenOutputRo: (open.output[9] & 128) !== 0, targetRawHex: target.raw.toString('hex'),
          targetBlockSha256: hash(target.fullBlock), documentHex: after.document.toString('hex'),
          exactOnlyCardDifference: { offset: target.attributeOffset, before: current.target.raw[9], after: expectedRaw[9] },
          tokenFingerprint: fingerprint(t), calls: [30, 48, 15], writeReplayFull: true };
        const episode = { ...receipt, stages: clone(after.view.stages) };
        episodes.push(episode);
        const proof = Object.freeze(Object.create(null));
        const endpoint = { cycle: m.cycles, tecCycle: m.tec1g.state.timing.cycleClock.now(),
          writes: writes.length, lastStep: observed.lastStep, cpu: after.cpu, cardSha256: checkpointAfter.point.sha256 };
        const row = { used: false, machine: m, lease, tokenFingerprint: receipt.tokenFingerprint, receipt,
          check() {
            guard('consume-closed-card-proof', () => {
              bounded(); context();
              need(state === 'PROOF_ISSUED' && current === null && m.cycles === endpoint.cycle &&
                m.tec1g.state.timing.cycleClock.now() === endpoint.tecCycle && writes.length === endpoint.writes &&
                hash(image) === endpoint.cardSha256 && equal(m.cpu.captureCpuState(), endpoint.cpu) &&
                equal(monitor.capture().lastStep, endpoint.lastStep), 'XR02_CARD_STALE_RELEASE_PROOF');
            });
          } };
        proofs.set(proof, row); last = row; current = null; state = 'PROOF_ISSUED';
        return Object.freeze({ proof, receipt: clone(receipt), artifacts: { afterCard: checkpointAfter.card } });
      });
    },
    capture() {
      return guard('card-account-capture', () => {
        bounded();
        return clone({ state, fixtureQualified: false, nativeComplete: false,
          initialSha256: hash(initial), actualCardSha256: hash(image), writeBytes, writes, points, episodes,
          current: current ? { kind: current.kind, cycle: current.cycle, calls: current.calls, keys: current.keys } : null });
      });
    },
    cards() {
      return guard('complete-card-data', () => {
        bounded();
        return { initial: Buffer.from(initial), actual: Buffer.from(image),
          episodeBefore: current ? Buffer.from(current.card) : null };
      });
    },
    failureSnapshot() {
      return clone({ state, fixtureQualified: false, nativeComplete: false, failure,
        writeBytes, writes, overflowWrite, points, episodes,
        current: current ? { kind: current.kind, cycle: current.cycle, calls: current.calls, keys: current.keys } : null });
    },
    failureCard() { return image ? Buffer.from(image) : null; },
  });
  return api;
}
