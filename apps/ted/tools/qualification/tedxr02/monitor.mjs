// Guest observation only. Lease checks
// and a reviewed worker are separate.
import { createHash } from 'node:crypto';

export const FIRMWARE = Object.freeze({
  sha256: 'a3dd9ee9763d94efff6b7a93a2cc8f9d7300f04a3e57f5cd0a5f24868f8ed6bb',
  BENTRY: 59189, RETWORD: 59281, BIOWBT: 48899, BDERR: 62729, CHDROP: 59182,
  BIOSBAS: 49163, RAMBIOS: 48896, OLDSP: 48758, CURDMA: 48785, CURDRV: 48773, DEFDRV: 48774,
  ERRMODE: 48760, FCBMAP: 49414, CINRX: 52141, CSTRX: 52044,
  FNATTR: 60352, FNOPEN: 60006, FNFLSH: 59297,
});
const SERVICE_ENTRY = Object.freeze({ 15: FIRMWARE.FNOPEN, 30: FIRMWARE.FNATTR, 48: FIRMWARE.FNFLSH });
const LIMITS = Object.freeze({ calls: 4096, keys: 512, steps: 50000000,
  wholeCycles: 150000000, fixtureCallCycles: 50000000,
  events: 32768, eventBytes: 16000000 });
const need = (ok, code) => { if (!ok) throw new Error(code); };
const serialize = value => JSON.stringify(value, (_key, item) => {
  need(!['bigint', 'function', 'symbol'].includes(typeof item) &&
    (typeof item !== 'number' || Number.isFinite(item)), 'XR02_GUEST_SERIALIZABLE_VALUE');
  return item;
});
const clone = value => JSON.parse(serialize(value));

export function installMonitor(m, { osSymbols, deadline, emit, fixtureActive = () => false }) {
  need(m && typeof m.step === 'function' && typeof m.read === 'function' &&
    typeof m.type === 'function' && typeof m.videoConsole === 'function' &&
    typeof m.runUntil === 'function' && typeof m.waitingForInput === 'function' &&
    typeof m.cpu?.captureCpuState === 'function' &&
    typeof m.cpu?.restoreCpuState === 'function' &&
    typeof m.cpu?.hardware?.ioTick === 'function' &&
    typeof m.tec1g?.queueSerial === 'function' && osSymbols instanceof Map && m.symbols === osSymbols &&
    typeof emit === 'function' && typeof fixtureActive === 'function' &&
    Number.isFinite(deadline), 'XR02_MONITOR_INTERFACE');
  for (const [name, value] of Object.entries(FIRMWARE))
    if (name !== 'sha256') need(osSymbols.get(name) === value, 'XR02_MONITOR_FIRMWARE_SYMBOL');
  const bytes = (address, count) => Array.from({ length: count },
    (_, index) => m.read((address + index) & 65535));
  const word = address => m.read(address) | m.read((address + 1) & 65535) << 8;
  need(createHash('sha256').update(Uint8Array.from(bytes(0xc000, 16384))).digest('hex') ===
    FIRMWARE.sha256, 'XR02_MONITOR_ACTUAL_ROM');
  need(JSON.stringify(bytes(FIRMWARE.RETWORD, 7)) === JSON.stringify([125, 68, 237, 123, 118, 190, 201]),
    'XR02_MONITOR_RETWORD_BYTES');
  const cpu = m.cpu.cpu, hardware = m.cpu.hardware;
  const originalStep = m.step, originalTick = hardware.ioTick, originalType = m.type;
  const originalQueue = m.tec1g.queueSerial;
  need(m.cycles === 0 && m.pc === 0, 'XR02_MONITOR_BEFORE_BOOT');
  const startCycles = m.cycles;
  const startTecCycles = m.tec1g.state.timing.cycleClock.now();
  const calls = [], keys = [], interrupts = [];
  let events = 0, eventBytes = 0, steps = 0, ticks = 0;
  let pending = null, front = null, lastStep = null, queued = null;
  let tickBuffer = [], tickOverflow = false, tickCaptureError = null, tickFailedResult = null;
  let stepping = false, activeInStep = false;
  let lastReception = null, lastWarm = null, stopped = false, lastStepFailure = null;
  let hasFailure = false, primaryFailure;
  let queueAttempt = null;
  const clock = () => need(performance.now() < deadline, 'XR02_GUEST_HOST_DEADLINE');
  function bounded() {
    if (stopped) {
      if (hasFailure) throw primaryFailure;
      need(false, 'XR02_GUEST_MONITOR_STOPPED');
    }
    clock();
    need(Number.isSafeInteger(m.cycles) && m.cycles >= startCycles &&
      m.cycles - startCycles <= LIMITS.wholeCycles && steps <= LIMITS.steps,
      'XR02_GUEST_WHOLE_BOUND');
  }
  const flags = () => ({ ...cpu.flags });
  const state = () => ({ pc: m.pc, sp: cpu.sp & 65535, cycle: m.cycles,
    tecCycle: m.tec1g.state.timing.cycleClock.now(),
    sysCtrl: m.sysCtrl, drive: m.read(FIRMWARE.CURDRV),
    defaultDrive: m.read(FIRMWARE.DEFDRV), dma: word(FIRMWARE.CURDMA),
    errorMode: m.read(FIRMWARE.ERRMODE) });
  function failureText(error) {
    try { return String(error); } catch { return 'unprintable exception'; }
  }
  function latchFailure(error, phase, prior = null) {
    stopped = true;
    if (hasFailure) return;
    hasFailure = true; primaryFailure = error;
    const record = { phase, error: failureText(error), contextFailures: [] };
    lastStepFailure = record;
    const retain = (name, get) => {
      try { record[name] = clone(get()); }
      catch (secondary) {
        record.contextFailures.push({ name, error: failureText(secondary) });
      }
    };
    retain('prior', () => prior);
    retain('endpoint', state);
    retain('cpu', () => m.cpu.captureCpuState());
    retain('lastStep', () => lastStep);
    retain('pending', () => pending);
    retain('front', () => front);
    retain('queued', () => queued);
    retain('queueAttempt', () => queueAttempt);
    retain('lastReception', () => lastReception);
    retain('tickResults', () => tickBuffer);
    retain('tickFailedResult', () => tickFailedResult);
    retain('tickCaptureError', () => tickCaptureError === null ? null : failureText(tickCaptureError));
    retain('counters', () => ({ steps, ticks, events, eventBytes, tickOverflow,
      calls: calls.length, keys: keys.length, interrupts: interrupts.length }));
  }
  function observe(phase, action) {
    try { return action(); }
    catch (error) { latchFailure(error, phase); throw error; }
  }
  function send(event) {
    const row = { sequence: events + 1, ...event };
    const length = Buffer.byteLength(serialize(row)) + 1;
    need(events < LIMITS.events && eventBytes + length <= LIMITS.eventBytes,
      'XR02_GUEST_TRACE_BOUND');
    eventBytes += length;
    try { emit(row); } catch (error) { stopped = true; throw error; }
    events++;
  }
  function fcb(service, parameter) {
    if (service >= 41 || !(m.read(FIRMWARE.FCBMAP + Math.floor(service / 8)) & (1 << (service % 8))))
      return undefined;
    return { address: parameter, wrapped: parameter + 36 > 65536, bytes: bytes(parameter, 36) };
  }
  const dmaRecord = service => [20, 21, 33, 34, 40].includes(service)
    ? { address: word(FIRMWARE.CURDMA), bytes: bytes(word(FIRMWARE.CURDMA), 128) } : undefined;
  const receiver = pc => pc === FIRMWARE.CINRX || pc === FIRMWARE.CSTRX;
  function before() {
    bounded();
    need(!stopped && !stepping, 'XR02_GUEST_STEP_LIFETIME');
    need(m.cpu.cpu === cpu && m.cpu.hardware === hardware && cpu.hardware === hardware &&
      hardware.cpu === cpu, 'XR02_GUEST_RUNTIME_IDENTITY');
    activeInStep = fixtureActive();
    need(typeof activeInStep === 'boolean', 'XR02_GUEST_FIXTURE_FLAG');
    const pc = m.pc, sp = cpu.sp & 65535;
    if (activeInStep) need(![FIRMWARE.BDERR, FIRMWARE.CHDROP, FIRMWARE.BIOWBT, 0].includes(pc),
      'XR02_FIXTURE_FORBIDDEN_ERROR_WARM');
    if (front) need([5, front.veneer, FIRMWARE.BENTRY].includes(pc), 'XR02_BDOS_FRONT_PATH');
    if (pc === 5) {
      need(!front && !pending && m.read(5) === 0xc3, 'XR02_BDOS_FRONT_REENTRANT');
      front = { pc, sp, service: cpu.c, parameter: cpu.d << 8 | cpu.e,
        returnPc: word(sp), returnSp: (sp + 2) & 65535,
        veneer: word(6), startCycles: m.cycles, visitedVeneer: false };
      send({ stage: 'bdos-page-zero', ...front });
    }
    if (front && pc === front.veneer) {
      need(m.read(pc) === 0xc3 && word(pc + 1) === FIRMWARE.BENTRY &&
        sp === front.sp, 'XR02_BDOS_RAM_VENEER');
      front.visitedVeneer = true;
      send({ stage: 'bdos-veneer', pc, sp, target: word(pc + 1), cycle: m.cycles });
    }
    if (pc === FIRMWARE.BENTRY) {
      need(!pending && calls.length < LIMITS.calls, 'XR02_BDOS_CALL_BOUND_OR_REENTRANT');
      if (front) need(front.visitedVeneer && front.service === cpu.c &&
        front.parameter === (cpu.d << 8 | cpu.e) && front.sp === sp &&
        front.returnPc === word(sp), 'XR02_BDOS_FRONT_ENTRY_JOIN');
      const service = cpu.c, parameter = cpu.d << 8 | cpu.e;
      if (activeInStep) need(front && [30, 48, 15].includes(service), 'XR02_FIXTURE_CLOSED_SERVICE');
      pending = { id: calls.length + 1, service, parameter, entry: state(),
        entrySp: sp, returnPc: word(sp), returnSp: (sp + 2) & 65535,
        front: front ? { ...front } : null, fcbBefore: fcb(service, parameter),
        dmaBefore: dmaRecord(service), entryFlags: flags(),
        fixture: activeInStep, functionEntry: null, retwordSeen: false, outcome: null };
      calls.push(pending); front = null;
      send({ stage: 'bdos-entry', call: pending.id, service, parameter,
        returnPc: pending.returnPc, returnSp: pending.returnSp,
        state: pending.entry, fcb: pending.fcbBefore, dma: pending.dmaBefore,
        flags: pending.entryFlags, front: pending.front });
    }
    if (pending) {
      if (pc === SERVICE_ENTRY[pending.service]) {
        need(pending.functionEntry === null, 'XR02_BDOS_DUPLICATE_FUNCTION_ENTRY');
        pending.functionEntry = { pc, sp, cycle: m.cycles };
        send({ stage: 'bdos-function', call: pending.id, ...pending.functionEntry });
      }
      if (pc === FIRMWARE.RETWORD) {
        pending.retwordSeen = true;
        send({ stage: 'bdos-retword', call: pending.id, pc, sp, oldSp: word(FIRMWARE.OLDSP), cycle: m.cycles });
      }
      if (pc === FIRMWARE.BDERR)
        send({ stage: 'bdos-error-entry', call: pending.id, service: pending.service, state: state() });
      if (pc === FIRMWARE.BIOWBT) {
        need(!activeInStep, 'XR02_FIXTURE_NONRETURNING_WARM');
        need(JSON.stringify(bytes(FIRMWARE.BIOWBT, 3)) ===
          JSON.stringify(bytes(FIRMWARE.BIOSBAS + 3, 3)), 'XR02_ACTUAL_WARM_VECTOR');
        pending.warmEntry = { state: state(), vectorBytes: bytes(FIRMWARE.BIOWBT, 3),
          expectedTarget: word(FIRMWARE.BIOSBAS + 4) };
        send({ stage: 'bdos-warm-vector', call: pending.id, ...pending.warmEntry });
      }
      if (pending?.fixture)
        need(m.cycles - (pending.front?.startCycles ?? pending.entry.cycle) <= LIMITS.fixtureCallCycles,
          'XR02_FIXTURE_CALL_CYCLE_BOUND');
    }
    tickBuffer = []; tickOverflow = false; tickCaptureError = null; tickFailedResult = null;
    return { pc, sp, opcode: m.read(pc), instructionBytes: bytes(pc, 3),
      cycle: m.cycles, tecCycle: m.tec1g.state.timing.cycleClock.now() };
  }

  // The returned object is forwarded
  // unchanged before any observer error.
  hardware.ioTick = function (...args) {
    const result = originalTick.apply(this, args);
    try {
      ticks++;
      if (result !== undefined) {
        if (tickBuffer.length < 4) tickBuffer.push(result);
        else tickOverflow = true;
      }
    } catch (error) {
      tickCaptureError = error;
      tickFailedResult = result;
    }
    return result;
  };
  m.step = function (...args) {
    let prior = null, phase = 'before-step';
    try {
      prior = before();
      stepping = true;
      let result;
      phase = 'original-step';
      try { result = originalStep.apply(m, args); }
      finally { stepping = false; }
      phase = 'after-step';
      steps++;
      lastStep = { ...prior, nextPc: m.pc, nextSp: cpu.sp & 65535,
        nextCycle: m.cycles, nextTecCycle: m.tec1g.state.timing.cycleClock.now() };
      bounded();
      need(m.cycles >= prior.cycle && lastStep.nextTecCycle >= prior.tecCycle,
        'XR02_GUEST_MONOTONIC_TIME');
      for (const value of tickBuffer) {
        const row = { step: steps, beforePc: prior.pc, afterPc: m.pc,
          cycle: m.cycles, value };
        interrupts.push(row); send({ stage: 'io-tick-result', ...row });
      }
      if (tickCaptureError !== null) { stopped = true; throw tickCaptureError; }
      need(!tickOverflow, 'XR02_GUEST_TICK_CAPTURE_OVERFLOW');
      if (activeInStep) need(tickBuffer.length === 0 && !result.halted, 'XR02_FIXTURE_INTERRUPT_OR_HALT');
      if (pending && prior.pc === FIRMWARE.BIOWBT) {
        need(!activeInStep && pending.warmEntry && prior.opcode === 0xc3 &&
          m.pc === pending.warmEntry.expectedTarget && (cpu.sp & 65535) === prior.sp,
          'XR02_BDOS_ACTUAL_WARM_TRANSFER');
        // This actual JP is not a matched
        // return or an accepted outcome.
        pending.outcome = { kind: 'nonreturning-warm-transfer', state: state(),
          vector: pending.warmEntry, returnMatched: false };
        send({ stage: 'bdos-nonreturning-transfer', call: pending.id, outcome: pending.outcome });
        lastWarm = { call: pending.id, service: pending.service, outcome: pending.outcome };
        pending = null;
      }
      if (pending && prior.pc === FIRMWARE.RETWORD + 6) {
        need(prior.opcode === 0xc9 && pending.retwordSeen &&
          word(FIRMWARE.OLDSP) === pending.entrySp && prior.sp === pending.entrySp &&
          m.pc === pending.returnPc && (cpu.sp & 65535) === pending.returnSp,
          'XR02_BDOS_TRUE_RETURN_PAIR');
        if (pending.fixture) need(pending.functionEntry &&
          m.cycles - pending.front.startCycles <= LIMITS.fixtureCallCycles,
          'XR02_FIXTURE_FUNCTION_RETURN_BOUND');
        pending.outcome = { kind: 'matched-retword', pc: m.pc, sp: cpu.sp & 65535,
          a: cpu.a, b: cpu.b, h: cpu.h, l: cpu.l, flags: flags(),
          fcb: fcb(pending.service, pending.parameter), dma: dmaRecord(pending.service), state: state() };
        send({ stage: 'bdos-return', call: pending.id, service: pending.service, outcome: pending.outcome });
        pending = null;
      } else if (prior.pc === FIRMWARE.RETWORD + 6) {
        need(false, 'XR02_BDOS_UNOWNED_RETWORD');
      }
      if (queued && receiver(m.pc) && (cpu.a & 127) === (queued.byte & 127) &&
        prior.pc !== m.pc && steps > queued.enqueueStep) {
        queued.reception = { pc: m.pc, a: cpu.a, cycle: m.cycles, step: steps };
        lastReception = queued;
        send({ stage: 'serial-reception', key: queued.id, byte: queued.byte,
          ...queued.reception, staleAtEnqueue: queued.staleAtEnqueue });
        queued = null;
      }
      return result;
    } catch (error) {
      latchFailure(error, phase, prior);
      throw error;
    }
  };
  m.tec1g.queueSerial = function (values) {
    return observe('serial-queue', () => {
      bounded();
      need(fixtureActive() === false && !queued && keys.length < LIMITS.keys &&
        values?.length === 1 && Number.isInteger(values[0]) && values[0] >= 0 && values[0] <= 255,
        'XR02_SERIAL_CLOSED_INPUT');
      const row = { id: keys.length + 1, byte: values[0], enqueuePc: m.pc,
        enqueueCycle: m.cycles, enqueueStep: steps, staleAtEnqueue: receiver(m.pc), reception: null };
      queueAttempt = { ...row, forwardReturned: false };
      const result = originalQueue.call(this, values);
      queueAttempt.forwardReturned = true;
      queued = row; keys.push(row);
      send({ stage: 'serial-enqueue', ...row });
      return result;
    });
  };
  function snapshot(failed) {
    return clone({ state: failed ? 'FAILED_OBSERVATION_NO_NORMAL_PRICE' : 'OBSERVATION_PENDING_REVIEW',
      nativeComplete: false, startCycles, startTecCycles, cycles: m.cycles,
      tecCycles: m.tec1g.state.timing.cycleClock.now(), steps, ticks,
      completedEvents: events, eventBytesReserved: eventBytes,
      pending, front, lastStep, lastStepFailure, queued, queueAttempt, lastReception, lastWarm,
      pendingTickResults: tickBuffer, tickOverflow, tickFailedResult,
      tickCaptureError: tickCaptureError === null ? null : String(tickCaptureError), stopped,
      firstFailureLatched: hasFailure,
      callCount: calls.length, keyCount: keys.length, calls, keys, interrupts,
      cpu: m.cpu.captureCpuState(), inputNmiPending: m.tec1g.state.input.nmiPending,
      tmsActive: m.tec1g.state.display.tms9918.stateSnapshot().active,
      clockHz: m.tec1g.state.timing.clockHz });
  }
  return Object.freeze({
    limits: LIMITS,
    sendSerialByte(value) {
      return observe('serial-delivery', () => {
        bounded();
        need(Number.isInteger(value) && value >= 1 && value <= 127 && fixtureActive() === false &&
          !queued && m.videoConsole() === false,
          'XR02_SERIAL_ASCII_BYTE');
        bounded();
        const keysBefore = keys.length;
        const remaining = LIMITS.wholeCycles - (m.cycles - startCycles);
        need(remaining > 0, 'XR02_SERIAL_REMAINING_BOUND');
        m.runUntil(() => m.waitingForInput() && !receiver(m.pc), remaining, 'fresh serial receiver boundary');
        const afterWait = LIMITS.wholeCycles - (m.cycles - startCycles);
        need(afterWait > 0, 'XR02_SERIAL_REMAINING_AFTER_WAIT');
        originalType.call(m, String.fromCharCode(value), afterWait);
        need(!queued && keys.length === keysBefore + 1 && lastReception?.id === keys.length &&
          lastReception.byte === value && !lastReception.staleAtEnqueue,
          'XR02_SERIAL_REAL_RECEPTION');
        bounded();
      });
    },
    capture() { return observe('capture', () => { bounded(); return snapshot(false); }); },
    failureSnapshot() { return snapshot(true); },
    assertSerialIdle() {
      return observe('serial-idle', () => {
        bounded();
        need(!queued && lastReception && lastReception.byte >= 1 && lastReception.byte <= 127 &&
          !lastReception.staleAtEnqueue && lastReception.reception &&
          m.cycles - lastReception.reception.cycle >= 10834 &&
          m.tec1g.state.timing.clockHz === 4000000,
          'XR02_SERIAL_IDLE_WITNESS');
        return clone(lastReception);
      });
    },
    stop() { need(!stepping, 'XR02_MONITOR_STOP_DURING_STEP'); stopped = true; },
  });
}
