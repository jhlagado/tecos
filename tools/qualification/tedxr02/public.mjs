// Run the fixed writable reference route.
// The caller supplies a synchronous
// bounded evidence writer and deadline.
import { createHash } from 'node:crypto';
import { gunzipSync } from 'node:zlib';
import { installMonitor } from './monitor.mjs';
import { createCardAccount } from './cards.mjs';
import { installPublicObserver } from './pubobs.mjs';
import { assertPublicEnd, publicEndCandidate, requirePublicSymbols } from './pubend.mjs';

const need = (ok, code) => { if (!ok) throw new Error(code); };
const clone = value => JSON.parse(JSON.stringify(value));
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const hash = value => createHash('sha256').update(value).digest('hex');
const OLD = Buffer.from('ORIGINAL KEEP SENTINEL\r\n', 'latin1');
const NEW = Buffer.from('NEW EDITOR TEXT', 'latin1');
const SAFE = Buffer.from('UNRELATED SAFE SENTINEL\r\n', 'latin1');
const TEXT = Buffer.concat([NEW, OLD]);
const record = value => { need(value.length <= 128, 'PUBLIC_ONE_RECORD'); const b = Buffer.alloc(128, 26); b.set(value); return b; };
export const PUBLIC_INPUTS = Object.freeze([
  ['old-type', 'TYPE A:KEEP.TXT\r'], ['load', 'TED KEEP.TXT\r'], ['edit', 'NEW EDITOR TEXT'],
  ['save', '\x13'], ['quit', '\x11'], ['dir', 'DIR A:\r'], ['new-type', 'TYPE A:KEEP.TXT\r'],
  ['reopen', 'TED A:KEEP.TXT\r'], ['final-quit', '\x11'],
].map(row => Object.freeze(row)));
export const PUBLIC_FILES = Object.freeze({
  'init.bin': 3145728, 'loaded1.bin': 11925, 'loaded2.bin': 11925,
  'pre.bin': 3145728, 'saved.bin': 3145728, 'quit1.bin': 3145728,
  'reop.bin': 3145728, 'final.bin': 3145728,
  'console.bin': 1000000, 'serial.bin': 1000000, 'keys.bin': 512,
  'guest.dat': 16000000, 'sd.dat': 2000000, 'phase.dat': 2000000,
  'native.dat': 512000, 'case.dat': 16000000, 'facts.dat': 128000,
  'inputs.dat': 2000000, 'failure.dat': 65536,
});
const INPUT_BINDINGS = Object.freeze({
  com: [11925, '6f0e259b2674fe6092e2ef93c073d94f0e61c8b2089859a990b378247db2aa1f'],
  rawSym: [14068, '62d05ca45d0c649c033b57de43bd1dce1196e7a15af9d40dea03158f7a8c4c94'],
  fixtureJson: [47660, '67c304d3faa6a69a315a131f6cbcab6c21adaa014f1c22f70cd1ebc669ce6a6e'],
  ledgerJson: [22424, 'b22476c160018bd53235e57186b03cc2f5b1674608330a8cf400da492d10cecc'],
  sourceJson: [430355, '5274dc04dd2225c301f907567189c53cbe12b575dc08d2a9a06b57a75d984012'],
  firmwareD8Gzip: [164202, 'd01805d464b9af1057bf3043abfe3a5668a54c2ee04f3de7bde6ff6fabcf916a'],
  rom: [16384, 'a3dd9ee9763d94efff6b7a93a2cc8f9d7300f04a3e57f5cd0a5f24868f8ed6bb'],
});

export function createPublicPositive({ Machine, volumeTools, reference, rom, deadline, retain }) {
  need(typeof Machine === 'function' && typeof retain === 'function' &&
    Number.isFinite(deadline) && volumeTools && reference, 'PUBLIC_COMPONENT_INTERFACE');
  const { createContainer, parseContainer, findVolume, volumePayload, CpmVolume } = volumeTools;
  need([createContainer, parseContainer, findVolume, volumePayload, CpmVolume].every(x => typeof x === 'function'),
    'PUBLIC_PROVIDER_INTERFACE');
  let m = null, monitor = null, observer = null, account = null, native = null;
  let started = false, hasFailure = false, firstError, phase = 'preflight', artifactBytes = 0;
  let guestBytes = 0, phaseBytes = 0, pendingArtifact = null;
  const guestRows = [], phaseRows = [], attempts = new Map(), receivedKeys = [];
  const failedArtifacts = new Map();
  const inputRows = [], secondaryFailures = [];
  const report = { state: 'NOT_RUN', fixtureQualified: false, nativeComplete: false,
    baselineCompilerExecuted: false, owningAcceptance: false, public: [], endpoints: [],
    checkpoints: [], inputs: [], save: null, nativeEntries: [], quitTransfers: [], firstFailure: null };
  const clock = () => need(performance.now() < deadline, 'PUBLIC_ABSOLUTE_DEADLINE');
  const text = error => { try { return String(error?.stack ?? error); } catch { return 'unprintable exception'; } };
  function firstFailure(error, where) {
    if (hasFailure) return;
    hasFailure = true; firstError = error; report.state = 'FAILED_HELD_NO_ACCEPTANCE';
    report.firstFailure = { phase: where, error: text(error) };
    if (observer) {
      try { observer.hold(error, where); }
      catch (secondary) { secondaryFailures.push({ phase: 'stop-observer', error: text(secondary) }); }
    } else if (monitor) {
      try { monitor.stop(); }
      catch (secondary) { secondaryFailures.push({ phase: 'stop-monitor', error: text(secondary) }); }
    }
  }
  function artifact(name, value) {
    const bytes = Buffer.from(value);
    need(Object.hasOwn(PUBLIC_FILES, name) && !attempts.has(name), 'PUBLIC_ARTIFACT_FRESH_NAME');
    const row = { name, bytes: bytes.length, sha256: hash(bytes), complete: false, reserved: false };
    attempts.set(name, row); pendingArtifact = { name, bytes };
    try {
      need(bytes.length <= PUBLIC_FILES[name] && artifactBytes + bytes.length <= 64000000,
        'PUBLIC_ARTIFACT_BOUND');
      artifactBytes += bytes.length; row.reserved = true;
      const result = retain(name, bytes);
      need(result === undefined, 'PUBLIC_RETENTION_MUST_BE_SYNCHRONOUS');
      row.complete = true; pendingArtifact = null;
    } catch (error) {
      row.error = text(error); failedArtifacts.set(name, bytes);
      throw error;
    }
  }
  function append(target, row, limit, used, code) {
    const bytes = Buffer.from(JSON.stringify(row) + '\n');
    need(used + bytes.length <= limit, code);
    target.push(bytes);
    return used + bytes.length;
  }
  function preflight() {
    clock();
    const raw = {};
    for (const [name, [length, sha256]] of Object.entries(INPUT_BINDINGS)) {
      const value = name === 'rom' ? rom : reference[name];
      need(value instanceof Uint8Array, 'PUBLIC_REFERENCE_BYTES_' + name);
      raw[name] = Buffer.from(value);
      const row = { name, bytes: raw[name].length, sha256: hash(raw[name]) };
      inputRows.push(row);
      need(row.bytes === length && row.sha256 === sha256, 'PUBLIC_REFERENCE_IDENTITY_' + name);
    }
    const source = JSON.parse(raw.sourceJson.toString('utf8'));
    const ledger = JSON.parse(raw.ledgerJson.toString('utf8'));
    const fixture = JSON.parse(raw.fixtureJson.toString('utf8'));
    const inflated = gunzipSync(raw.firmwareD8Gzip, { maxOutputLength: 2392782 });
    need(inflated.length === 2392782, 'PUBLIC_FIRMWARE_MAP_LENGTH');
    const d8 = JSON.parse(inflated.toString('utf8')), osSymbols = new Map();
    for (const symbol of d8.symbols) osSymbols.set(symbol.name.toUpperCase(), symbol.address ?? symbol.value);
    requirePublicSymbols(osSymbols);
    need(raw.rawSym.at(-1) === 26 && raw.rawSym.subarray(-3, -1).equals(Buffer.from('\r\n')),
      'PUBLIC_RAW_SYMBOL_EOF');
    const lines = raw.rawSym.subarray(0, -3).toString('ascii').split('\r\n');
    need(lines.length === 1021 && source.rawSymbolRows.length === 1021, 'PUBLIC_RAW_SYMBOL_COUNT');
    const tedSymbols = new Map();
    for (const [index, line] of lines.entries()) {
      need(/^[0-9A-F]{4} [!-~]+$/.test(line), 'PUBLIC_RAW_SYMBOL_ROW');
      const name = line.slice(5), value = Number.parseInt(line.slice(0, 4), 16), expected = source.rawSymbolRows[index];
      need(expected.name === name && expected.value === value && !tedSymbols.has(name.toUpperCase()),
        'PUBLIC_ORDERED_RAW_SYMBOL_JOIN');
      tedSymbols.set(name.toUpperCase(), value);
    }
    need(Object.keys(ledger).length === 589 && source.ledgerRows.length === 589 &&
      Object.keys(source.fixedStorage).length === 240 && Object.keys(fixture.symbols).length === 1021,
      'PUBLIC_BASELINE_DATA_COUNTS');
    for (const row of source.ledgerRows)
      need(ledger[row.alias] === row.storedCanonical && row.rawName.toUpperCase() === row.storedCanonical.toUpperCase() &&
        tedSymbols.get(row.rawName.toUpperCase()) === row.value, 'PUBLIC_LEDGER_ALIAS_JOIN');
    for (const [name, value] of Object.entries(source.fixedStorage))
      need(tedSymbols.get(name.toUpperCase()) === value, 'PUBLIC_FIXED_STORAGE_JOIN');
    const canonical = new Map(); let aliases = 0;
    for (const [key, value] of Object.entries(fixture.symbols)) {
      const name = (ledger[key] ?? key).toUpperCase();
      need(!canonical.has(name) && tedSymbols.get(name) === value, 'PUBLIC_FIXTURE_NATIVE_JOIN');
      canonical.set(name, value); aliases += Object.hasOwn(ledger, key) ? 1 : 0;
    }
    need(canonical.size === 1021 && aliases === 589 &&
      Buffer.from(fixture.binaryBase64, 'base64').equals(raw.com) && fixture.bytes === 11925 &&
      fixture.sha256 === INPUT_BINDINGS.com[1], 'PUBLIC_FIXTURE_IMAGE_JOIN');
    report.reference = { comSha256: INPUT_BINDINGS.com[1], rawSymSha256: INPUT_BINDINGS.rawSym[1],
      orderedRawRows: 1021, aliases: 589, unaliasedFixtureKeys: 432, storageValues: 240,
      currentCompilerExecuted: false, candidateSha256: null };
    report.inputs = inputRows;
    clock();
    return { com: raw.com, rom: raw.rom, tedSymbols, osSymbols };
  }
  function disk(card, drive) {
    const volume = findVolume(parseContainer(card), drive);
    return new CpmVolume(volumePayload(card, volume), volume.g, { readOnly: true });
  }
  function identity(card, drive, name, expected) {
    clock(); const d = disk(card, drive);
    need(d.verify().length === 0, 'PUBLIC_DIRECTORY_DAMAGE');
    const rows = d.scan().filter(x => x.user === 0 && x.name === name);
    need(rows.length === 1 && rows[0].extent === 0 && rows[0].rc === 1 && rows[0].blocks.length === 1,
      'PUBLIC_FILE_IDENTITY');
    const entry = rows[0], block = entry.blocks[0];
    need(block >= d.g.dirBlocks && block <= d.d.dsm, 'PUBLIC_FILE_ALLOCATION');
    need(Buffer.from(d.read(name)).equals(record(expected)) &&
      Buffer.from(d.data.subarray(block * d.blockBytes, block * d.blockBytes + 128)).equals(record(expected)),
      'PUBLIC_LOGICAL_PHYSICAL_PAYLOAD');
    return entry;
  }
  function preserve(before, after, drive, name) {
    const left = disk(before, drive), right = disk(after, drive);
    const a = left.scan().filter(x => x.user === 0 && x.name === name);
    const b = right.scan().filter(x => x.user === 0 && x.name === name);
    need(a.length > 0 && equal(a, b), 'PUBLIC_PRESERVED_FILE_IDENTITY');
    for (const entry of a) {
      need(Buffer.from(left.entry(entry.index)).equals(Buffer.from(right.entry(entry.index))),
        'PUBLIC_PRESERVED_DIRECTORY_BYTES');
      for (const block of entry.blocks) {
        const lo = block * left.blockBytes;
        need(Buffer.from(left.data.subarray(lo, lo + left.blockBytes)).equals(
          Buffer.from(right.data.subarray(lo, lo + right.blockBytes))), 'PUBLIC_PRESERVED_FULL_BLOCK');
      }
    }
  }
  function document() {
    const s = native.tedSymbols, word = a => m.read(a) | m.read(a + 1) << 8;
    const length = word(s.get('LENGTH')), start = word(s.get('DOCGAPST'));
    const end = word(s.get('DOCGAPEN')), capacity = word(s.get('TEXCAP')), base = s.get('TEXTBASE');
    need(start <= end && end <= capacity && length === capacity - (end - start) &&
      base + capacity <= 65536, 'PUBLIC_DOCUMENT_BOUNDS');
    return Buffer.from(Array.from({ length }, (_, i) => m.read(base + (i < start ? i : i + end - start))));
  }
  function editorState() {
    const s = native.tedSymbols, word = a => m.read(a) | m.read(a + 1) << 8;
    const memory = (a, n) => Array.from({ length: n }, (_, i) => m.read(a + i));
    return { pc: m.pc, sp: m.cpu.cpu.sp, cycle: m.cycles, documentHex: document().toString('hex'),
      cursor: word(s.get('CURSOR')), flags: m.read(s.get('FLAGS')), status: m.read(s.get('STATUS')),
      saveState: m.read(s.get('SAVSTA')), projectDrive: m.read(s.get('SESDRV')),
      fcb: memory(s.get('FCB'), 36), session: memory(s.get('SESREC'), 128), pendingMain: memory(s.get('SESPMN'), 11) };
  }
  function replay(card) {
    const raw = account.cards(), state = account.capture(), actual = Buffer.from(raw.initial);
    for (const row of state.writes) {
      clock();
      need(row.actualCommitOccurred === true && row.callbackReturned === true && row.bytesHex.length === 1024 &&
        Number.isInteger(row.start) && row.start >= 0 && row.start + 512 <= actual.length,
        'PUBLIC_WRITE_REPLAY_ROW');
      actual.set(Buffer.from(row.bytesHex, 'hex'), row.start);
    }
    need(actual.equals(card), 'PUBLIC_COMPLETE_CARD_REPLAY');
    return state.writes.length;
  }
  function checkpoint(name) {
    clock(); const card = Buffer.from(m.sdImage), writes = replay(card);
    artifact(name, card);
    report.checkpoints.push({ name, bytes: card.length, sha256: hash(card), writes, cycle: m.cycles,
      calls: monitor.capture().callCount });
    return card;
  }
  function wait(predicate, label) {
    clock();
    const remaining = 150000000 - m.cycles;
    need(remaining > 0, 'PUBLIC_REMAINING_GUEST_CYCLES');
    m.runUntil(predicate, remaining, label); clock();
  }
  function waitEditor() { wait(() => observer.inputReady(), 'actual editor post-flush input'); }
  function send(index, editor) {
    const [id, bytes] = PUBLIC_INPUTS[index]; phase = id;
    const outputStart = m.output.length;
    for (const ch of bytes) {
      clock(); if (editor) waitEditor();
      need(receivedKeys.length < 512, 'PUBLIC_KEY_BOUND');
      const value = ch.charCodeAt(0);
      observer.sendByte(value); receivedKeys.push(value);
    }
    return outputStart;
  }
  function prompt(outputStart, boot = false) {
    wait(() => publicEndCandidate(m, outputStart), 'fresh actual serial CCP input');
    const result = assertPublicEnd(m, monitor, observer, { outputStart, boot, deadline });
    report.endpoints.push(result); return result;
  }
  function typeOutput(mark, expected) {
    const output = m.text(mark), line = expected.toString('latin1').replace(/\r\n$/, '');
    need(output.split('\r\n').includes(line), 'PUBLIC_TYPE_ACTUAL_LINE');
    return output;
  }
  function cleanQuit(index, inputIndex) {
    const before = editorState();
    need((before.flags & 129) === 0, 'PUBLIC_QUIT_REQUIRES_CLEAN_DOCUMENT');
    observer.beginQuit(index); const mark = send(inputIndex, true);
    prompt(mark);
    const observed = observer.snapshot();
    need(observed.quits.length === index && observed.quits[index - 1].actualNextPc === 0,
      'PUBLIC_ACTUAL_QUIT_TRANSFER');
    report.public.push({ phase: PUBLIC_INPUTS[inputIndex][0], output: m.text(mark), before,
      actualTransfer: observed.quits[index - 1] });
  }
  function name(call, offset = 0) {
    const fcb = call.fcbBefore?.bytes;
    return fcb ? Buffer.from(fcb.slice(offset + 1, offset + 12).map(x => x & 127)).toString('ascii') : null;
  }
  const padded = value => { const [base, ext = ''] = value.split('.'); return base.padEnd(8) + ext.padEnd(3); };
  function transaction(before, firstIndex) {
    const observed = monitor.capture(), all = observed.calls.slice(firstIndex);
    need(observed.pending?.service === 6 && observed.pending.parameter === 255 &&
      equal(observed.pending, all.at(-1)), 'PUBLIC_SAVE_FINAL_INPUT_CONTINUATION');
    need(all.slice(0, -1).every(call => call.outcome?.kind === 'matched-retword') &&
      !all.some(call => call.service === 47), 'PUBLIC_SAVE_ACTUAL_RETURNS');
    const onDrive = call => call.fcbBefore?.bytes[0] === before.fcb[0];
    const found = (fn, file, predicate, start = 0) => all.findIndex((call, index) => index >= start &&
      call.service === fn && onDrive(call) && name(call) === padded(file) &&
      call.outcome?.kind === 'matched-retword' && predicate(call.outcome.a, call));
    const tempAbsent = found(15, 'KEEP.$$$', a => a === 255);
    const backupAbsent = found(15, 'KEEP.BAK', a => a === 255);
    const make = found(22, 'KEEP.$$$', a => a !== 255);
    const write = found(21, 'KEEP.$$$', (a, call) => a === 0 && call.dmaBefore &&
      Buffer.from(call.dmaBefore.bytes).equals(record(TEXT)), make + 1);
    const close = found(16, 'KEEP.$$$', a => a !== 255, write + 1);
    const backup = found(23, 'KEEP.TXT', (a, call) => a !== 255 && name(call, 16) === padded('KEEP.BAK'), close + 1);
    const install = found(23, 'KEEP.$$$', (a, call) => a !== 255 && name(call, 16) === padded('KEEP.TXT'), backup + 1);
    const erase = found(19, 'KEEP.BAK', a => a !== 255, install + 1);
    need(tempAbsent >= 0 && backupAbsent >= 0 && make > tempAbsent && make > backupAbsent &&
      write > make && close > write && backup > close && install > backup && erase > install,
      'PUBLIC_SAVE_FULL_NATIVE_TRANSACTION');
    const snapshots = observer.snapshot();
    need(snapshots.saves.length === 1, 'PUBLIC_SAVE_REAL_FUNCTION_COUNT');
    const actual = snapshots.saves[0];
    need(actual.returned.cpu.flags.C === 0 && actual.complete.cpu.flags.C === 0 &&
      actual.complete.status === 1 && (actual.complete.flags & 131) === 0,
      'PUBLIC_SAVE_NATIVE_STATUS');
    const after = editorState();
    need(after.documentHex === before.documentHex && after.cursor === before.cursor &&
      after.projectDrive === before.projectDrive && after.fcb[0] === before.fcb[0],
      'PUBLIC_SAVE_EDITOR_PRESERVATION');
    need(!m.text().includes('Save as:'), 'PUBLIC_NAMED_SAVE_AS_PROMPT');
    report.save = { before, after, actual, firstCallIndex: firstIndex, lastCallIndex: observed.callCount - 1,
      calls: all, orderedIndexes: { tempAbsent, backupAbsent, make, write, close, backup, install, erase } };
  }
  function remainingArtifacts() {
    const capture = (name, get) => {
      if (attempts.has(name)) return;
      try { const value = get(); artifact(name, value); }
      catch (error) { firstFailure(error, 'retention-' + name); secondaryFailures.push({ phase: name, error: text(error) }); }
    };
    if (m) {
      capture('final.bin', () => Buffer.from(m.sdImage));
      capture('console.bin', () => Buffer.from(m.output));
      capture('serial.bin', () => Buffer.from(m.serial));
    }
    capture('keys.bin', () => Buffer.from(monitor ? monitor.failureSnapshot().keys.map(row => row.byte) : receivedKeys));
    capture('guest.dat', () => Buffer.concat(guestRows));
    capture('phase.dat', () => Buffer.concat(phaseRows));
    capture('sd.dat', () => Buffer.from(JSON.stringify(account ? account.failureSnapshot() : { writes: [] }) + '\n'));
    capture('native.dat', () => Buffer.from(JSON.stringify(observer ? observer.failureSnapshot() : { entries: [] }) + '\n'));
    capture('inputs.dat', () => Buffer.from(JSON.stringify({ rows: inputRows,
      providerCallerClosureStillWorkerDuty: true }) + '\n'));
    capture('facts.dat', () => Buffer.from(JSON.stringify({ reference: report.reference ?? null,
      artifactBytesReserved: artifactBytes, attempts: Array.from(attempts.values()),
      nativeComplete: false, fixtureQualified: false, resourcePrice: null }) + '\n'));
    capture('case.dat', () => Buffer.from(JSON.stringify({ ...report,
      monitorEndpoint: monitor ? endpointRecord(monitor.failureSnapshot()) : null,
      secondaryFailures, artifacts: Array.from(attempts.values()),
      missingActualArtifacts: ['loaded1.bin', 'loaded2.bin', 'pre.bin', 'saved.bin', 'quit1.bin', 'reop.bin']
        .filter(name => !attempts.has(name)) }) + '\n'));
    if (hasFailure) capture('failure.dat', () => Buffer.from(JSON.stringify({ state: 'FAILED_HELD_NO_ACCEPTANCE',
      phase: report.firstFailure?.phase, firstFailure: report.firstFailure,
      fullPrimaryErrorRecord: 'failure.dat',
      caseComplete: attempts.get('case.dat')?.complete ?? false,
      pendingArtifactName: pendingArtifact?.name ?? null,
      failedArtifactNames: Array.from(failedArtifacts.keys()),
      incomplete: Array.from(attempts.values()).filter(row => !row.complete),
      secondaryCount: secondaryFailures.length, nativeComplete: false, fixtureQualified: false }) + '\n'));
  }
  function endpointRecord(snapshot) {
    const { calls: _calls, keys: _keys, interrupts: _interrupts, ...endpoint } = snapshot;
    return { ...endpoint, fullRawCallKeyInterruptLedger: 'guest.dat' };
  }
  return Object.freeze({
    run() {
      need(!started, 'PUBLIC_ONE_RUN_ONLY'); started = true;
      try {
        native = preflight();
        const image = createContainer(['A', 'B'].map(mount => ({ geometry: 'G1M', label: 'MODEL' + mount, mount })), { drives: 2 });
        const writable = drive => {
          const v = findVolume(parseContainer(image), drive);
          return new CpmVolume(volumePayload(image, v), v.g, { readOnly: false });
        };
        writable('A').write('TED.COM', native.com);
        for (const drive of ['A', 'B']) writable(drive).write('SAFE.TXT', record(SAFE));
        writable('A').write('KEEP.TXT', record(OLD));
        account = createCardAccount({ volumeTools, deadline });
        m = new Machine({ rom: native.rom, symbols: native.osSymbols, sdImage: image,
          ram96: true, mains: 2, expands: 2, tms: false, matrix: false, glcd: false,
          clock: new Date('2026-01-01T12:00:00Z'), onSdWrite: account.onSdWrite });
        monitor = installMonitor(m, { osSymbols: native.osSymbols, deadline,
          emit: row => { guestBytes = append(guestRows, row, 16000000, guestBytes, 'PUBLIC_GUEST_STREAM_BOUND'); } });
        observer = installPublicObserver(m, monitor, { tedSymbols: native.tedSymbols,
          nativeCom: native.com, deadline,
          emit: row => { phaseBytes = append(phaseRows, row, 2000000, phaseBytes, 'PUBLIC_PHASE_STREAM_BOUND'); },
          loaded: artifact });
        const attached = account.attach(m, monitor, native.com);
        artifact('init.bin', attached.artifacts.initialCard);
        const initial = Buffer.from(attached.artifacts.initialCard);
        report.state = 'PUBLIC_ROUTE_IN_PROGRESS'; phase = 'boot'; prompt(0, true);
        let mark = send(0, false); prompt(mark);
        report.public.push({ phase: 'old-type', output: typeOutput(mark, OLD) });
        observer.expectLoad(1); const beforeLoad = observer.position().mainLoops;
        mark = send(1, false);
        wait(() => observer.position().entries === 1 && observer.position().mainLoops > beforeLoad && observer.inputReady(),
          'first real public TED load');
        need(document().equals(OLD) && editorState().cursor === 0 && (editorState().flags & 128) === 0,
          'PUBLIC_FIRST_NAMED_DOCUMENT');
        const beforeEdit = observer.position().mainLoops;
        send(2, true);
        wait(() => observer.position().mainLoops >= beforeEdit + NEW.length && observer.inputReady(),
          'fifteen real editor mutations and redraw');
        const beforeSave = editorState();
        need(document().equals(TEXT) && beforeSave.cursor === NEW.length &&
          (beforeSave.flags & 129) === 1 && beforeSave.projectDrive === 0 && beforeSave.fcb[0] === 0,
          'PUBLIC_DIRTY_NAMED_NEW_DOCUMENT');
        const preCard = checkpoint('pre.bin'); identity(preCard, 'A', 'KEEP.TXT', OLD);
        const beforeCalls = monitor.capture();
        need(beforeCalls.pending?.service === 6 && beforeCalls.pending.parameter === 255,
          'PUBLIC_BEFORE_SAVE_REAL_INPUT');
        observer.beginSave(); send(3, true);
        wait(() => observer.position().saves === 1 && observer.inputReady(), 'public SAVE and actual redraw');
        transaction(beforeSave, beforeCalls.callCount - 1);
        const saved = checkpoint('saved.bin'); identity(saved, 'A', 'KEEP.TXT', TEXT);
        need(!disk(saved, 'A').scan().some(x => x.user === 0 && ['KEEP.$$$', 'KEEP.BAK'].includes(x.name)),
          'PUBLIC_SAVE_WORK_NAMES_REMAIN');
        for (const drive of ['A', 'B']) preserve(initial, saved, drive, 'SAFE.TXT');
        preserve(initial, saved, 'A', 'TED.COM');
        cleanQuit(1, 4); checkpoint('quit1.bin');
        mark = send(5, false); prompt(mark); report.public.push({ phase: 'dir', output: m.text(mark) });
        mark = send(6, false); prompt(mark); report.public.push({ phase: 'new-type', output: typeOutput(mark, TEXT) });
        observer.expectLoad(2); const beforeReopen = observer.position().mainLoops;
        send(7, false);
        wait(() => observer.position().entries === 2 && observer.position().mainLoops > beforeReopen && observer.inputReady(),
          'second real public TED load');
        need(document().equals(TEXT) && (editorState().flags & 129) === 0, 'PUBLIC_REOPEN_SAVED_DOCUMENT');
        checkpoint('reop.bin'); cleanQuit(2, 8);
        const final = checkpoint('final.bin'); identity(final, 'A', 'KEEP.TXT', TEXT);
        for (const drive of ['A', 'B']) preserve(initial, final, drive, 'SAFE.TXT');
        preserve(initial, final, 'A', 'TED.COM');
        need(!disk(final, 'A').scan().some(x => x.user === 0 && ['KEEP.$$$', 'KEEP.BAK'].includes(x.name)),
          'PUBLIC_FINAL_WORK_NAMES');
        const obs = observer.snapshot(), full = monitor.capture();
        need(obs.entries.length === 2 && obs.entries.every(x => x.outputComplete) && obs.quits.length === 2 &&
          obs.saves.length === 1 && receivedKeys.length === 85 && full.keyCount === 85 &&
          !full.calls.some(call => call.service === 47) && m.violations.length === 0 && m.expand1Writes.length === 0,
          'PUBLIC_FULL_ROUTE_ACCOUNT');
        report.nativeEntries = obs.entries; report.quitTransfers = obs.quits;
        report.logicalSteps = obs.steps; report.cycles = m.cycles;
        report.finalConsoleContinuation = report.endpoints.at(-1);
        report.state = 'PUBLIC_REFERENCE_COMPLETED_PENDING_RESULT_REVIEW';
      } catch (error) { firstFailure(error, phase); }
      finally { remainingArtifacts(); }
      try { clock(); } catch (error) { firstFailure(error, 'complete-public-tail'); remainingArtifacts(); }
      if (hasFailure) throw firstError;
      return clone(report);
    },
    failureSnapshot() {
      return clone({ report, secondaryFailures, artifactBytesReserved: artifactBytes,
        attempts: Array.from(attempts.values()), phase, guestBytes, phaseBytes,
        pendingArtifact: pendingArtifact ? { name: pendingArtifact.name, bytes: pendingArtifact.bytes.length,
          sha256: hash(pendingArtifact.bytes) } : null,
        failedArtifactNames: Array.from(failedArtifacts.keys()) });
    },
    failureArtifact() { return pendingArtifact ? { name: pendingArtifact.name, bytes: Buffer.from(pendingArtifact.bytes) } : null; },
    failureArtifacts() { return Array.from(failedArtifacts, ([name, bytes]) => ({ name, bytes })); },
  });
}
