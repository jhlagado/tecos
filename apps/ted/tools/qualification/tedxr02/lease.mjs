// Keeps one pause across three guest
// calls. Card proof permits release;
// full qualification remains separate.
import { createHash } from 'node:crypto';
import { FIRMWARE } from './monitor.mjs';
import { consumeCardProof } from './cards.mjs';

const USERNO = 48779;
const LIMITS = Object.freeze({ writeRows: 65536, writeBytes: 16000000,
  hostWrites: 228, callCycles: 50000000 });
const need = (ok, code) => { if (!ok) throw new Error(code); };
const clone = value => JSON.parse(JSON.stringify(value));
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const hash = bytes => createHash('sha256').update(Uint8Array.from(bytes)).digest('hex');
const FIXED = Object.freeze({ FCB: 9216, TRAFCB: 9252, TEXTBASE: 13802,
  STASIZ: 256, TEXMIN: 1024, CODLIM: 9216, FLADIR: 1, FLAGNEW: 128 });
const NAMES = Object.freeze(['ENTRY', 'ENTMEM', 'RUN', 'MAINLOOP', 'COMREN', 'PRESENT',
  'READBYTE', 'TEXLIM', 'TEXCAP', 'DOCGAPST', 'DOCGAPEN', 'LENGTH', 'CURSOR', 'FLAGS']);

export function createLease(m, monitor, { tedSymbols, nativeCom, deadline }) {
  need(m && typeof m.read === 'function' && typeof m.write === 'function' &&
    typeof m.runUntil === 'function' && typeof m.cpu?.captureCpuState === 'function' &&
    typeof m.cpu?.restoreCpuState === 'function' && typeof m.cpu?.hardware?.memWrite === 'function' &&
    typeof monitor?.capture === 'function' && typeof monitor?.failureSnapshot === 'function' &&
    typeof monitor?.assertSerialIdle === 'function' && typeof monitor?.stop === 'function' &&
    tedSymbols instanceof Map && nativeCom instanceof Uint8Array &&
    nativeCom.length > 0 && nativeCom.length <= 65279 && Number.isFinite(deadline),
    'XR02_LEASE_INTERFACE');
  for (const [name, value] of Object.entries(FIXED))
    need(tedSymbols.get(name) === value, 'XR02_LEASE_FIXED_NATIVE_SYMBOL');
  const symbols = {};
  for (const name of [...Object.keys(FIXED), ...NAMES]) {
    const value = tedSymbols.get(name);
    need(Number.isInteger(value) && value >= 0 && value < 65536, 'XR02_LEASE_NATIVE_SYMBOL');
    symbols[name] = value;
  }
  const runtime = m.cpu, cpu = runtime.cpu, hardware = runtime.hardware;
  const image = Uint8Array.from(nativeCom);
  const originalWrite = hardware.memWrite;
  const main = m.main, expand = m.expand;
  need(Array.isArray(main) && main.length === 2 && main.every(x => x instanceof Uint8Array && x.length === 32768) &&
    Array.isArray(expand) && expand.length === 2 && expand.every(x => x instanceof Uint8Array && x.length === 16384),
    'XR02_LEASE_RAM96_PROFILE');
  const bankObjects = [...main, ...expand];
  let status = 'IDLE', token = null, primaryFailure, hasFailure = false;
  let released = false;
  let failure = null, writeBytes = 0, overflowWrite = null;
  const writes = [], hostWrites = [], stages = [];
  const bytes = (address, count) => Array.from({ length: count }, (_, i) => m.read(address + i));
  const word = address => m.read(address) | m.read(address + 1) << 8;
  const tecCycle = () => m.tec1g.state.timing.cycleClock.now();
  function bounded() {
    if (hasFailure) throw primaryFailure;
    need(performance.now() < deadline, 'XR02_LEASE_HOST_DEADLINE');
    need(m.cpu === runtime && runtime.cpu === cpu && runtime.hardware === hardware &&
      cpu.hardware === hardware && hardware.cpu === cpu && m.main === main && m.expand === expand &&
      [...main, ...expand].every((bank, index) => bank === bankObjects[index]) &&
      hardware.memWrite === watchedWrite, 'XR02_LEASE_RUNTIME_IDENTITY');
    for (const [name, value] of Object.entries(symbols))
      need(tedSymbols.get(name) === value, 'XR02_LEASE_SYMBOL_IDENTITY');
  }
  const config = () => ({ latch: m.sysCtrl, drive: m.read(FIRMWARE.CURDRV),
    defaultDrive: m.read(FIRMWARE.DEFDRV), user: m.read(USERNO), dma: word(FIRMWARE.CURDMA),
    errorMode: m.read(FIRMWARE.ERRMODE) });
  function safeCpu() {
    const state = runtime.captureCpuState();
    need(state.cycle_counter === 0 && state.halted === false &&
      state.do_delayed_di === false && state.do_delayed_ei === false,
      'XR02_LEASE_CPU_DEBT_HALT_DELAY');
    need(m.tec1g.state.input.nmiPending === false &&
      m.tec1g.state.display.tms9918.stateSnapshot().active === false &&
      m.tec1g.state.timing.clockHz === 4000000,
      'XR02_LEASE_INPUT_INTERRUPT_PROFILE');
    return state;
  }
  function text(error) { try { return String(error); } catch { return 'unprintable exception'; } }
  function fail(error, phase) {
    if (hasFailure) return;
    hasFailure = true; primaryFailure = error; status = 'FAILED';
    failure = { phase, error: text(error), contextFailures: [] };
    const retain = (name, get) => {
      try { failure[name] = clone(get()); }
      catch (secondary) { failure.contextFailures.push({ name, error: text(secondary) }); }
    };
    retain('cpu', () => runtime.captureCpuState());
    retain('config', config);
    retain('cycle', () => m.cycles);
    retain('tecCycle', tecCycle);
    retain('monitor', () => monitor.failureSnapshot());
    retain('overflowWrite', () => overflowWrite);
    try { monitor.stop(); }
    catch (secondary) { failure.contextFailures.push({ name: 'monitor.stop', error: text(secondary) }); }
  }
  function guard(phase, action) {
    try { return action(); }
    catch (error) { fail(error, phase); throw error; }
  }
  function selectedPhysical(address, latch) {
    return address < 32768 ? (latch & 8 ? main[1] : main[0]) : (latch & 4 ? expand[1] : expand[0]);
  }
  function watchedWrite(address, value) {
    if (hasFailure) throw primaryFailure;
    if (!token || status === 'IDLE' || released) return originalWrite.call(this, address, value);
    const a = address & 65535, v = value & 255, latch = m.sysCtrl;
    const row = { sequence: writes.length + 1, address: a, value: v,
      pc: m.pc, cycle: m.cycles, latch, before: m.read(a), after: null };
    overflowWrite = row;
    // Preserve the existing Machine guard
    // and the actual write before failing.
    let result;
    try { result = originalWrite.call(this, address, value); }
    catch (error) { overflowWrite = row; fail(error, 'original-memory-write'); throw error; }
    return guard('observed-memory-write', () => {
      row.after = m.read(a);
      const length = Buffer.byteLength(JSON.stringify(row)) + 1;
      if (writes.length >= LIMITS.writeRows || writeBytes + length > LIMITS.writeBytes) {
        overflowWrite = row;
        need(false, 'XR02_LEASE_WRITE_TRACE_BOUND');
      }
      writeBytes += length; writes.push(row); overflowWrite = null;
      if (a >= 256 && a < token.top && selectedPhysical(a, latch) === selectedPhysical(a, token.config.latch))
        need(a >= symbols.TRAFCB && a < symbols.TRAFCB + 36,
          'XR02_LEASE_PROTECTED_GUEST_WRITE');
      return result;
    });
  }
  hardware.memWrite = watchedWrite;
  function nativeBytes(address, count) {
    need(address >= 256 && address + count <= 256 + image.length, 'XR02_LEASE_NATIVE_IMAGE_RANGE');
    return Array.from(image.subarray(address - 256, address - 256 + count));
  }
  function codeJoin(address, expected) {
    need(equal(nativeBytes(address, expected.length), expected) && equal(bytes(address, expected.length), expected),
      'XR02_LEASE_ACTUAL_NATIVE_CODE');
  }
  function noPending(snapshot) {
    need(snapshot.stopped === false && !snapshot.firstFailureLatched && !snapshot.pending && !snapshot.front &&
      !snapshot.queued && !snapshot.tickOverflow && snapshot.tickCaptureError === null,
      'XR02_LEASE_PENDING_OBSERVATION');
  }
  function protectedEqual(allowBorrow) {
    for (let address = 256; address < token.top; address++) {
      if (allowBorrow && ((address >= token.stack - 2 && address < token.stack) ||
        (address >= symbols.TRAFCB && address < symbols.TRAFCB + 36))) continue;
      need(m.read(address) === token.mapped[address - 256], 'XR02_LEASE_PROTECTED_BYTE');
    }
  }
  function continuity(snapshot) {
    bounded(); noPending(snapshot); safeCpu();
    need(equal(config(), token.config) && m.tec1g.state.system.shadowEnabled === false,
      'XR02_LEASE_DRIVE_USER_DMA_LATCH');
    need(m.violations.length === token.violationCount && m.expand1Writes.length === token.expandWriteCount,
      'XR02_LEASE_MACHINE_MEMORY_GUARD');
    need(snapshot.keyCount === token.keyCount && snapshot.interrupts.length === token.interruptCount &&
      m.cycles >= token.lastCycle && tecCycle() >= token.lastTecCycle,
      'XR02_LEASE_INPUT_INTERRUPT_TIME_CONTINUITY');
  }
  function hostWrite(address, value, purpose) {
    need(hostWrites.length < LIMITS.hostWrites &&
      ((address >= token.stack - 2 && address < token.stack) ||
       (address >= symbols.TRAFCB && address < symbols.TRAFCB + 36)), 'XR02_LEASE_HOST_WRITE_SCOPE');
    const row = { sequence: hostWrites.length + 1, address, before: m.read(address), value,
      purpose, cycle: m.cycles, after: null };
    hostWrites.push(row);
    m.write(address, value);
    row.after = m.read(address);
    need(row.after === value, 'XR02_LEASE_HOST_WRITE_READBACK');
  }
  function acquire(readOnly) {
    bounded(); need(status === 'IDLE' && token === null, 'XR02_LEASE_ONE_TOKEN');
    need(typeof readOnly === 'boolean', 'XR02_LEASE_ATTRIBUTE_SELECTOR');
    const snapshot = monitor.capture(); noPending(snapshot);
    const idle = monitor.assertSerialIdle(), state = safeCpu(), current = config();
    need(Array.isArray(m.violations) && m.violations.length === 0 &&
      Array.isArray(m.expand1Writes) && m.expand1Writes.length === 0, 'XR02_LEASE_PRIOR_MEMORY_VIOLATION');
    need(current.drive === 0 && current.defaultDrive === 0 && current.user === 0 && current.errorMode === 0 &&
      m.tec1g.state.system.shadowEnabled === false, 'XR02_LEASE_A_USER0_DEFAULT_ERROR');
    const top = word(6), stack = top - 2;
    need(top >= 256 && top < FIRMWARE.OLDSP && top - 256 - symbols.TEXTBASE >= symbols.TEXMIN &&
      state.sp === stack && state.pc === symbols.MAINLOOP && m.read(5) === 195 &&
      m.read(top) === 195 && word(top + 1) === FIRMWARE.BENTRY, 'XR02_LEASE_TOP_SP_VENEER');
    codeJoin(symbols.MAINLOOP, [205, symbols.READBYTE & 255, symbols.READBYTE >> 8]);
    codeJoin(symbols.COMREN, [205, symbols.PRESENT & 255, symbols.PRESENT >> 8,
      195, symbols.MAINLOOP & 255, symbols.MAINLOOP >> 8]);
    const previous = snapshot.lastStep;
    need(previous && previous.pc === symbols.COMREN + 3 && previous.nextPc === symbols.MAINLOOP &&
      previous.sp === stack && previous.nextSp === stack && previous.opcode === 195 &&
      equal(previous.instructionBytes, [195, symbols.MAINLOOP & 255, symbols.MAINLOOP >> 8]),
      'XR02_LEASE_GENUINE_COMREN_TRANSFER');
    need(symbols.ENTRY < symbols.ENTMEM && symbols.ENTMEM - symbols.ENTRY <= 64,
      'XR02_LEASE_ENTRY_NATIVE_RANGE');
    const callSites = [];
    for (let a = symbols.ENTRY; a + 2 < symbols.ENTMEM; a++) {
      if (nativeBytes(a, 3)[0] === 205 && nativeBytes(a, 3)[1] === (symbols.RUN & 255) &&
        nativeBytes(a, 3)[2] === symbols.RUN >> 8) callSites.push(a);
    }
    need(callSites.length === 1 && word(stack) === callSites[0] + 3, 'XR02_LEASE_LIVE_RUN_FRAME');
    codeJoin(callSites[0], [205, symbols.RUN & 255, symbols.RUN >> 8]);
    const capacity = top - 256 - symbols.TEXTBASE;
    const gapStart = word(symbols.DOCGAPST), gapEnd = word(symbols.DOCGAPEN), length = word(symbols.LENGTH);
    need(word(symbols.TEXLIM) === top - 256 && word(symbols.TEXCAP) === capacity &&
      gapStart <= gapEnd && gapEnd <= capacity && length === capacity - (gapEnd - gapStart) &&
      word(symbols.CURSOR) <= length, 'XR02_LEASE_DOCUMENT_ARENA');
    const selected = bytes(symbols.FCB, 36);
    need([0, 1].includes(selected[0]) &&
      equal(selected.slice(1, 12).map(x => x & 127), Array.from(Buffer.from('KEEP    TXT', 'ascii'))) &&
      (!readOnly || (selected[9] & 128) === 0) &&
      (m.read(symbols.FLAGS) & symbols.FLADIR) !== 0 && (m.read(symbols.FLAGS) & symbols.FLAGNEW) === 0,
      'XR02_LEASE_EXISTING_DIRTY_KEEP');
    token = { top, stack, readOnly, config: current, cpu: state,
      mapped: bytes(256, top - 256), scratch: bytes(symbols.TRAFCB, 36),
      borrowedStack: bytes(stack - 2, 2), selected, serialIdle: idle, predecessor: previous,
      acquisitionCalls: snapshot.callCount, keyCount: snapshot.keyCount,
      interruptCount: snapshot.interrupts.length, violationCount: m.violations.length,
      expandWriteCount: m.expand1Writes.length, startCycle: m.cycles, lastCycle: m.cycles,
      startTecCycle: tecCycle(), lastTecCycle: tecCycle(), runReturnAddress: callSites[0] + 3,
      document: { capacity, gapStart, gapEnd, length, cursor: word(symbols.CURSOR) } };
    status = 'HELD';
  }
  function service(service, index) {
    bounded(); need(status === 'HELD' && stages.length === index && [30, 48, 15][index] === service,
      'XR02_LEASE_CLOSED_SERVICE_ORDER');
    let snapshot = monitor.capture(); continuity(snapshot); protectedEqual(false);
    need(equal(runtime.captureCpuState(), token.cpu) &&
      snapshot.callCount === token.acquisitionCalls + index, 'XR02_LEASE_BETWEEN_CALL_CONTEXT');
    if (index > 0) need(stages[index - 1].restored === true &&
      equal(snapshot.lastStep, stages[index - 1].returnStep), 'XR02_LEASE_SAME_RETURN_PREDECESSOR');
    const scratch = token.selected.slice(0, 12).concat(Array(24).fill(0));
    scratch[9] = service === 30 && token.readOnly ? scratch[9] | 128 : scratch[9] & 127;
    for (let i = 0; i < 36; i++) hostWrite(symbols.TRAFCB + i, scratch[i], 'scratch-input');
    hostWrite(token.stack - 2, symbols.MAINLOOP & 255, 'synthetic-return');
    hostWrite(token.stack - 1, symbols.MAINLOOP >> 8, 'synthetic-return');
    const setup = clone(token.cpu);
    setup.sp = token.stack - 2; setup.c = service; setup.d = symbols.TRAFCB >> 8;
    setup.e = symbols.TRAFCB & 255; setup.pc = 5;
    runtime.restoreCpuState(setup);
    need(equal(runtime.captureCpuState(), setup), 'XR02_LEASE_SETUP_CONTEXT_READBACK');
    const startCycle = m.cycles, startTecCycle = tecCycle();
    m.runUntil(() => m.pc === symbols.MAINLOOP, LIMITS.callCycles, 'closed XR02 synthetic return');
    snapshot = monitor.capture(); continuity(snapshot); protectedEqual(true);
    const call = snapshot.calls[token.acquisitionCalls + index];
    const actual = runtime.captureCpuState();
    need(actual.i === token.cpu.i && actual.imode === token.cpu.imode &&
      actual.iff1 === token.cpu.iff1 && actual.iff2 === token.cpu.iff2,
      'XR02_LEASE_INTERRUPT_CONTEXT_CHANGED');
    need(snapshot.callCount === token.acquisitionCalls + index + 1 && call?.id === snapshot.callCount &&
      call.service === service && call.parameter === symbols.TRAFCB && call.fixture === true &&
      call.front?.pc === 5 && call.front.startCycles === startCycle && call.front.visitedVeneer === true &&
      call.entrySp === token.stack - 2 && call.returnPc === symbols.MAINLOOP && call.returnSp === token.stack &&
      call.functionEntry && call.retwordSeen && call.outcome?.kind === 'matched-retword' &&
      call.outcome.pc === symbols.MAINLOOP && call.outcome.sp === token.stack &&
      snapshot.lastStep.pc === FIRMWARE.RETWORD + 6 && snapshot.lastStep.opcode === 201 &&
      snapshot.lastStep.nextPc === symbols.MAINLOOP && snapshot.lastStep.nextSp === token.stack &&
      actual.pc === symbols.MAINLOOP && actual.sp === token.stack && m.cycles - startCycle <= LIMITS.callCycles,
      'XR02_LEASE_ACTUAL_NATIVE_RETURN');
    need(service === 15 ? call.outcome.a >= 0 && call.outcome.a <= 3 : call.outcome.a === 0,
      'XR02_LEASE_SERVICE_STATUS');
    const output = bytes(symbols.TRAFCB, 36);
    if (service !== 48) need(call.fcbBefore && equal(call.fcbBefore.bytes, scratch) &&
      call.outcome.fcb && equal(call.outcome.fcb.bytes, output), 'XR02_LEASE_RAW_FCB_JOIN');
    if (service === 15) need((output[9] & 128) === (token.readOnly ? 128 : 0) &&
      (call.fcbBefore.bytes[9] & 128) === 0, 'XR02_LEASE_FRESH_OPEN_ATTRIBUTE');
    const stage = { index, service, input: scratch, output, call: clone(call),
      actualCpu: actual, returnStep: snapshot.lastStep, startCycle, endCycle: m.cycles,
      startTecCycle, endTecCycle: tecCycle(), restored: false };
    stages.push(stage);
    for (let i = 0; i < 2; i++) hostWrite(token.stack - 2 + i, token.borrowedStack[i], 'stack-restoration');
    for (let i = 0; i < 36; i++) hostWrite(symbols.TRAFCB + i, token.scratch[i], 'scratch-restoration');
    protectedEqual(false);
    runtime.restoreCpuState(token.cpu);
    need(equal(runtime.captureCpuState(), token.cpu), 'XR02_LEASE_COMPLETE_CPU_RESTORATION');
    continuity(monitor.capture());
    stage.restored = true; token.lastCycle = m.cycles; token.lastTecCycle = tecCycle();
  }
  return Object.freeze({
    limits: LIMITS,
    active() { return token !== null && !released; },
    runSequence(readOnly) {
      return guard('continuous-sequence', () => {
        acquire(readOnly);
        for (const [index, value] of [30, 48, 15].entries()) service(value, index);
        status = 'HELD_PENDING_CARD_PROOF';
        return { state: status, fixtureQualified: false, tokenReleased: false,
          genericNativeComplete: false, stages: clone(stages) };
      });
    },
    release(proof) {
      return guard('closed-card-release', () => {
        bounded();
        need(status === 'HELD_PENDING_CARD_PROOF' && token && !released &&
          stages.length === 3 && stages.every(stage => stage.restored === true),
          'XR02_LEASE_RELEASE_STATE');
        const observed = monitor.capture();
        continuity(observed); protectedEqual(false);
        need(equal(runtime.captureCpuState(), token.cpu) &&
          observed.callCount === token.acquisitionCalls + 3 &&
          equal(observed.lastStep, stages[2].returnStep), 'XR02_LEASE_RELEASE_NATIVE_CONTEXT');
        const cardReceipt = consumeCardProof(proof, m, token);
        released = true; status = 'RELEASED';
        return { state: status, fixtureQualified: false, tokenReleased: true,
          nativeComplete: false, cardReceipt, cycle: m.cycles, tecCycle: tecCycle() };
      });
    },
    capture() {
      return guard('lease-capture', () => {
        bounded();
        return clone({ status, fixtureQualified: false, tokenReleased: released,
          nativeComplete: false, token, stages, writes, writeBytes, hostWrites,
          originalNativeComSha256: hash(image), symbols });
      });
    },
    failureSnapshot() {
      return clone({ status, fixtureQualified: false, tokenReleased: released, nativeComplete: false,
        failure, token, stages, writes, writeBytes, overflowWrite, hostWrites });
    },
  });
}
