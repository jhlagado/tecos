// Capture real public-entry boundaries
// before stepping. The monitor retains
// the complete BDOS call ledger.
import { createHash } from 'node:crypto';
import { PUBLIC_SYMBOLS, requirePublicSymbols } from './pubend.mjs';

const need = (ok, code) => { if (!ok) throw new Error(code); };
const clone = value => JSON.parse(JSON.stringify(value));
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const RETURNS = new Set([201, 192, 200, 208, 216, 224, 232, 240, 248]);
const REQUIRED = ['ENTRY', 'ENTMEM', 'RUN', 'MAINLOOP', 'READBYTE', 'REABYTLO', 'TRMFLU',
  'COMSAV', 'COMCOM', 'COMEXI', 'SAVE', 'FCB', 'LENGTH', 'CURSOR', 'FLAGS', 'STATUS',
  'SAVSTA', 'SESDRV', 'SESREC', 'SESPMN'];

export function installPublicObserver(m, monitor, { tedSymbols, nativeCom, deadline, emit, loaded }) {
  need(m && typeof m.step === 'function' && typeof m.read === 'function' &&
    typeof m.cpu?.captureCpuState === 'function' && typeof monitor?.capture === 'function' &&
    typeof monitor?.failureSnapshot === 'function' && typeof monitor?.sendSerialByte === 'function' &&
    typeof monitor?.stop === 'function' && tedSymbols instanceof Map &&
    nativeCom instanceof Uint8Array && typeof emit === 'function' && typeof loaded === 'function' &&
    Number.isFinite(deadline) && m.pc === 0 && m.cycles === 0, 'PUBLIC_OBSERVER_INTERFACE');
  requirePublicSymbols(m.symbols);
  const S = {};
  for (const name of REQUIRED) {
    const value = tedSymbols.get(name);
    need(Number.isInteger(value) && value >= 0 && value <= 65535, 'PUBLIC_OBSERVER_TED_SYMBOL');
    S[name] = value;
  }
  const image = Uint8Array.from(nativeCom), runtime = m.cpu, cpu = runtime.cpu;
  const hardware = runtime.hardware, originalStep = m.step;
  const word = a => m.read(a) | m.read(a + 1) << 8;
  const memory = (a, n) => Array.from({ length: n }, (_, i) => m.read(a + i));
  function native(a, n) {
    need(a >= 256 && a + n <= 256 + image.length, 'PUBLIC_OBSERVER_NATIVE_RANGE');
    return Array.from(image.subarray(a - 256, a - 256 + n));
  }
  need(equal(native(S.MAINLOOP, 3), [205, S.READBYTE & 255, S.READBYTE >> 8]) &&
    equal(native(S.READBYTE, 3), [205, S.TRMFLU & 255, S.TRMFLU >> 8]) &&
    S.REABYTLO === S.READBYTE + 3 &&
    equal(native(S.COMSAV, 3), [205, S.SAVE & 255, S.SAVE >> 8]), 'PUBLIC_OBSERVER_NATIVE_CALLS');
  const jr = native(S.COMSAV + 3, 2);
  need(jr[0] === 24 && S.COMSAV + 5 + (jr[1] < 128 ? jr[1] : jr[1] - 256) === S.COMCOM,
    'PUBLIC_OBSERVER_SAVE_BRANCH');
  need(S.ENTRY < S.ENTMEM && S.ENTMEM - S.ENTRY <= 64, 'PUBLIC_OBSERVER_ENTRY_RANGE');
  const runCalls = [];
  for (let a = S.ENTRY; a + 2 < S.ENTMEM; a++)
    if (equal(native(a, 3), [205, S.RUN & 255, S.RUN >> 8])) runCalls.push(a);
  need(runCalls.length === 1, 'PUBLIC_OBSERVER_RUN_CALL');
  const warmJump = runCalls[0] + 3;
  need(equal(native(warmJump, 3), [195, 0, 0]), 'PUBLIC_OBSERVER_NATIVE_WARM_JUMP');
  let steps = 0, events = 0, eventBytes = 0, stopped = false, hasFailure = false, primaryFailure;
  let failure = null, lastStep = null, lastEvent = null, inputReady = false, inputBoundary = null;
  let insideEditor = false, mainLoops = 0, expectedLoad = null, saveArm = null, quitArm = null;
  const fnlines = new Map(), entries = [], saves = [], quits = [];
  const startCycle = m.cycles, startTecCycle = m.tec1g.state.timing.cycleClock.now();
  function bounded() {
    if (hasFailure) throw primaryFailure;
    need(!stopped, 'PUBLIC_OBSERVER_STOPPED');
    need(performance.now() < deadline, 'PUBLIC_OBSERVER_DEADLINE');
    need(m.cpu === runtime && runtime.cpu === cpu && runtime.hardware === hardware &&
      cpu.hardware === hardware && hardware.cpu === cpu && m.step === watchedStep,
      'PUBLIC_OBSERVER_RUNTIME_IDENTITY');
    need(Number.isSafeInteger(m.cycles) && m.cycles >= startCycle &&
      m.cycles - startCycle <= 150000000 && steps <= 50000000,
      'PUBLIC_OBSERVER_WHOLE_BOUND');
    for (const [name, value] of Object.entries(S))
      need(tedSymbols.get(name) === value, 'PUBLIC_OBSERVER_SYMBOL_IDENTITY');
  }
  const errorText = value => { try { return String(value); } catch { return 'unprintable exception'; } };
  function fail(error, phase, prior = null) {
    stopped = true;
    if (hasFailure) return;
    hasFailure = true; primaryFailure = error;
    failure = { phase, error: errorText(error), contextFailures: [] };
    for (const [name, get] of [
      ['prior', () => prior], ['cpu', () => runtime.captureCpuState()],
      ['cycle', () => m.cycles], ['tecCycle', () => m.tec1g.state.timing.cycleClock.now()],
      ['monitor', () => monitor.failureSnapshot()], ['lastStep', () => lastStep],
      ['lastEvent', () => lastEvent], ['expectedLoad', () => expectedLoad],
      ['saveArm', () => saveArm], ['quitArm', () => quitArm],
    ]) {
      try { failure[name] = clone(get()); }
      catch (secondary) { failure.contextFailures.push({ name, error: errorText(secondary) }); }
    }
    try { monitor.stop(); }
    catch (secondary) { failure.contextFailures.push({ name: 'monitor.stop', error: errorText(secondary) }); }
  }
  function guard(phase, action) {
    if (hasFailure) throw primaryFailure;
    try { bounded(); return action(); }
    catch (error) { fail(error, phase); throw error; }
  }
  function event(row) {
    const complete = { sequence: events + 1, ...row };
    const length = Buffer.byteLength(JSON.stringify(complete)) + 1;
    need(eventBytes + length <= 2000000, 'PUBLIC_OBSERVER_EVENT_BOUND');
    eventBytes += length; lastEvent = { row: complete, complete: false };
    emit(complete); events++; lastEvent.complete = true;
  }
  function editorState() {
    return { pc: m.pc, sp: cpu.sp, cycle: m.cycles, cpu: runtime.captureCpuState(),
      fcb: memory(S.FCB, 36), length: word(S.LENGTH), cursor: word(S.CURSOR),
      flags: m.read(S.FLAGS), status: m.read(S.STATUS), saveState: m.read(S.SAVSTA),
      projectDrive: m.read(S.SESDRV), session: memory(S.SESREC, 128), pendingMain: memory(S.SESPMN, 11) };
  }
  function before() {
    bounded();
    const pc = m.pc, sp = cpu.sp;
    if (pc === PUBLIC_SYMBOLS.FNLINE) {
      const snapshot = monitor.capture(), pending = snapshot.pending;
      need(pending && pending.service === 10 && pending.parameter === PUBLIC_SYMBOLS.CMDBUF &&
        pending.fixture === false && !fnlines.has(pending.id) && fnlines.size < 4096,
        'PUBLIC_OBSERVER_FNLINE_CONTEXT');
      const row = { callId: pending.id, pc, sp, service: pending.service,
        parameter: pending.parameter, cycle: m.cycles, cpu: runtime.captureCpuState() };
      fnlines.set(pending.id, row); event({ stage: 'actual-fnline', ...row });
    }
    if (pc === 256) {
      need(expectedLoad && entries.length < 2 && expectedLoad.index === entries.length + 1,
        'PUBLIC_OBSERVER_UNEXPECTED_ENTRY');
      const snapshot = monitor.capture();
      need(!snapshot.pending && !snapshot.front && !snapshot.queued, 'PUBLIC_OBSERVER_LOAD_PENDING');
      const actual = Buffer.from(memory(256, image.length));
      need(actual.equals(Buffer.from(image)), 'PUBLIC_OBSERVER_ACTUAL_LOADED_COM');
      const row = { index: expectedLoad.index, phase: expectedLoad.phase, pc, sp,
        cycle: m.cycles, sha256: sha(actual), bytes: actual.length, outputComplete: false };
      entries.push(row); expectedLoad = null; insideEditor = true; inputReady = false;
      loaded('loaded' + row.index + '.bin', actual);
      row.outputComplete = true; event({ stage: 'actual-loaded-com', ...row });
    }
    if (insideEditor && pc === S.MAINLOOP) {
      mainLoops++; inputReady = false;
      event({ stage: 'editor-mainloop', number: mainLoops, pc, sp, cycle: m.cycles });
    }
    if (insideEditor && [S.READBYTE, S.MAINLOOP + 3].includes(pc)) inputReady = false;
    if (insideEditor && pc === S.REABYTLO) {
      inputReady = true;
      inputBoundary = { pc, sp, cycle: m.cycles, step: steps + 1 };
    }
    if (saveArm && pc === S.SAVE) {
      need(!saveArm.entry && lastStep?.pc === S.COMSAV && lastStep.nextPc === S.SAVE &&
        equal(lastStep.instructionBytes, native(S.COMSAV, 3)) && word(sp) === S.COMSAV + 3,
        'PUBLIC_OBSERVER_REAL_SAVE_ENTRY');
      saveArm.entry = { pc, sp, returnPc: word(sp), cycle: m.cycles, cpu: runtime.captureCpuState() };
      event({ stage: 'actual-save-entry', ...saveArm.entry });
    }
    if (saveArm && pc === S.COMSAV + 3) {
      need(saveArm.entry && !saveArm.returned && lastStep && RETURNS.has(lastStep.opcode) &&
        lastStep.sp === saveArm.entry.sp && lastStep.nextSp === saveArm.entry.sp + 2 &&
        lastStep.nextPc === S.COMSAV + 3, 'PUBLIC_OBSERVER_REAL_SAVE_RETURN');
      saveArm.returned = { ...editorState(), lastInstruction: clone(lastStep) };
      event({ stage: 'actual-save-return', state: saveArm.returned });
    }
    if (saveArm && pc === S.COMCOM) {
      need(saveArm.returned && lastStep?.pc === S.COMSAV + 3 && lastStep.nextPc === S.COMCOM &&
        lastStep.opcode === 24, 'PUBLIC_OBSERVER_SAVE_COMCOM_PATH');
      const row = { entry: saveArm.entry, returned: saveArm.returned, complete: editorState() };
      saves.push(row); saveArm = null; event({ stage: 'actual-save-complete', state: row.complete });
    }
    if (quitArm && pc === S.COMEXI) {
      need(!quitArm.exit, 'PUBLIC_OBSERVER_DUPLICATE_EXIT');
      quitArm.exit = editorState(); event({ stage: 'actual-editor-exit', index: quitArm.index, state: quitArm.exit });
    }
    if (insideEditor && pc === warmJump) {
      need(quitArm?.exit && !saveArm && equal(memory(pc, 3), [195, 0, 0]),
        'PUBLIC_OBSERVER_UNEXPECTED_EDITOR_WARM');
      const observed = monitor.capture();
      need(!observed.pending && !observed.front && !observed.queued, 'PUBLIC_OBSERVER_QUIT_PENDING');
      quitArm.jump = { pc, sp, cycle: m.cycles, bytes: memory(pc, 3) };
    }
    if (insideEditor && pc === 0) need(false, 'PUBLIC_OBSERVER_UNOBSERVED_WARM');
    return { pc, sp, opcode: m.read(pc), instructionBytes: memory(pc, 3),
      cycle: m.cycles, tecCycle: m.tec1g.state.timing.cycleClock.now() };
  }
  function watchedStep(...args) {
    let prior = null, phase = 'before-public-step';
    try {
      prior = before(); phase = 'original-monitored-step';
      const result = originalStep.apply(m, args);
      phase = 'after-public-step'; steps++;
      lastStep = { ...prior, nextPc: m.pc, nextSp: cpu.sp, nextCycle: m.cycles,
        nextTecCycle: m.tec1g.state.timing.cycleClock.now() };
      bounded();
      need(result.halted === false, 'PUBLIC_OBSERVER_GUEST_HALT');
      need(m.cycles >= prior.cycle && lastStep.nextTecCycle >= prior.tecCycle,
        'PUBLIC_OBSERVER_MONOTONIC_TIME');
      if (quitArm?.jump && prior.pc === warmJump) {
        need(prior.opcode === 195 && m.pc === 0 && cpu.sp === prior.sp,
          'PUBLIC_OBSERVER_ACTUAL_WARM_TRANSFER');
        const row = { index: quitArm.index, exit: quitArm.exit, jump: quitArm.jump,
          actualNextPc: m.pc, actualNextSp: cpu.sp, cycle: m.cycles, bdosFunction0Invented: false };
        quits.push(row); quitArm = null; insideEditor = false; inputReady = false;
        event({ stage: 'actual-public-warm-transfer', ...row });
      }
      return result;
    } catch (error) { fail(error, phase, prior); throw error; }
  }
  m.step = watchedStep;
  return Object.freeze({
    expectLoad(index) {
      return guard('arm-public-load', () => {
        need(!insideEditor && !expectedLoad && !saveArm && !quitArm &&
          [1, 2].includes(index) && index === entries.length + 1, 'PUBLIC_OBSERVER_LOAD_ORDER');
        expectedLoad = { index, phase: index === 1 ? 'load' : 'reopen', cycle: m.cycles };
      });
    },
    beginSave() {
      return guard('arm-public-save', () => {
        need(insideEditor && inputReady && !expectedLoad && !saveArm && !quitArm && saves.length === 0,
          'PUBLIC_OBSERVER_SAVE_ORDER');
        saveArm = { cycle: m.cycles, entry: null, returned: null };
      });
    },
    beginQuit(index) {
      return guard('arm-public-quit', () => {
        need(insideEditor && inputReady && !expectedLoad && !saveArm && !quitArm &&
          [1, 2].includes(index) && index === quits.length + 1, 'PUBLIC_OBSERVER_QUIT_ORDER');
        quitArm = { index, cycle: m.cycles, exit: null, jump: null };
      });
    },
    sendByte(value) { return guard('public-serial-byte', () => monitor.sendSerialByte(value)); },
    inputReady() { return guard('public-input-readiness', () => insideEditor && inputReady && m.waitingForInput()); },
    fnlineFor(id) { return guard('public-fnline-record', () => fnlines.has(id) ? clone(fnlines.get(id)) : null); },
    position() {
      return guard('public-position', () => ({ mainLoops, entries: entries.length,
        saves: saves.length, quits: quits.length, insideEditor }));
    },
    snapshot() {
      return guard('public-observation-snapshot', () => clone({ state: 'PUBLIC_OBSERVATION_PENDING_RESULT_REVIEW',
        nativeComplete: false, steps, events, eventBytesReserved: eventBytes, startCycle, startTecCycle,
        cycle: m.cycles, tecCycle: m.tec1g.state.timing.cycleClock.now(), mainLoops, inputReady,
        inputBoundary, insideEditor, expectedLoad, saveArm, quitArm, entries, saves, quits,
        fnlines: Array.from(fnlines.values()), lastStep, lastEvent }));
    },
    hold(error, phase) { fail(error, phase); },
    failureSnapshot() {
      return clone({ stopped, hasFailure, failure, steps, events, eventBytesReserved: eventBytes,
        mainLoops, inputReady, inputBoundary, insideEditor, expectedLoad, saveArm, quitArm,
        entries, saves, quits, fnlines: Array.from(fnlines.values()), lastStep, lastEvent });
    },
  });
}
