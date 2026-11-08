// A usable CCP prompt still has a live
// counted-input call. Preserve both
// actual stacks and that continuation.
export const PUBLIC_SYMBOLS = Object.freeze({
  BENTRY: 59189, CINLP: 52131, CINRX: 52141, CINWE: 52138, CMDBUF: 48437,
  CMDLEN: 48438, CMDTXT: 48439, CONMOD: 48324, CSTKTOP: 48758, CSTRX: 52044,
  CURDRV: 48773, DEFDRV: 48774, ERRMODE: 48760, FNLINE: 59426, GETCHAR: 62794,
  HFLAG: 48771, LINCNT: 48770, LINLOOP: 59449, LINMAX: 48769, LINPTR: 48767,
  MLGOT: 56754, OLDSP: 48758, PARAM: 48761, PENDING: 48765, RETWORD: 59281,
  RXFULL: 49125, STKTOP: 48896, STPOS: 48995, USERNO: 48779, BCONIN: 52061,
  BIOSBAS: 49163, CINME: 52085, CINMX: 52082, CSTGOT: 52041, CSTMX: 52020,
  CSTMXE: 52023, KBDELIV: 52453, KBPOLL: 52308, RAMBIOS: 48896,
});
const need = (ok, code) => { if (!ok) throw new Error(code); };
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const copy = value => JSON.parse(JSON.stringify(value));

export function requirePublicSymbols(symbols) {
  need(symbols instanceof Map, 'PUBLIC_SYMBOL_MAP');
  for (const [name, value] of Object.entries(PUBLIC_SYMBOLS))
    need(symbols.get(name) === value, 'PUBLIC_REQUIRED_SYMBOL_' + name);
}

export function publicEndCandidate(m, outputStart) {
  need(Number.isInteger(outputStart) && outputStart >= 0 && Array.isArray(m?.output) &&
    outputStart <= m.output.length, 'PUBLIC_OUTPUT_MARK');
  return m.pc === PUBLIC_SYMBOLS.CINLP && m.output.length - outputStart >= 4 &&
    equal(m.output.slice(-4), [13, 10, 65, 62]);
}

export function assertPublicEnd(m, monitor, observer, { outputStart, boot = false, deadline }) {
  const S = PUBLIC_SYMBOLS;
  need(Number.isFinite(deadline) && performance.now() < deadline, 'PUBLIC_END_DEADLINE');
  need(m && typeof m.read === 'function' && typeof m.ready === 'function' &&
    typeof m.waitingForInput === 'function' && typeof m.videoConsole === 'function' &&
    typeof m.cpu?.captureCpuState === 'function' && typeof monitor?.capture === 'function' &&
    typeof monitor?.assertSerialIdle === 'function' && typeof observer?.fnlineFor === 'function',
    'PUBLIC_END_INTERFACE');
  requirePublicSymbols(m.symbols);
  need(m.pc === S.CINLP, 'PUBLIC_END_NATIVE_PC');
  need(publicEndCandidate(m, outputStart), 'PUBLIC_END_FRESH_OUTPUT');
  const word = a => m.read(a) | m.read(a + 1) << 8;
  const bytes = (a, n) => Array.from({ length: n }, (_, i) => m.read(a + i));
  need(equal(bytes(S.CINLP, 7), [219, 0, 219, 3, 7, 56, 249]) &&
    equal(bytes(S.MLGOT - 3, 3), [205, 5, 0]) &&
    equal(bytes(S.LINLOOP, 3), [205, 74, 245]), 'PUBLIC_END_ROM_BYTES');
  need(equal(bytes(S.RAMBIOS + 9, 3), [195, 93, 203]) &&
    equal(bytes(S.BIOSBAS + 9, 3), [195, 93, 203]), 'PUBLIC_END_BIOCIN_VECTOR');
  need(m.read(S.CONMOD) === 0 && m.videoConsole() === false &&
    m.read(S.CURDRV) === 0 && m.read(S.DEFDRV) === 0 && m.read(S.USERNO) === 0 &&
    m.read(S.ERRMODE) === 0, 'PUBLIC_END_SERIAL_USER_DRIVE');
  need(m.read(S.HFLAG) === 255 && m.read(S.STPOS) >= 128 &&
    m.read(S.CMDLEN) === 0 && m.read(S.LINCNT) === 0 &&
    word(S.LINPTR) === S.CMDTXT && m.read(S.CMDBUF) > 0 &&
    m.read(S.LINMAX) === m.read(S.CMDBUF) && m.read(S.PENDING) === 0 &&
    m.read(S.RXFULL) === 0, 'PUBLIC_END_EMPTY_CCP_LINE');
  need(m.ready() === true && m.waitingForInput() === true, 'PUBLIC_END_READY_STATE');
  const cpu = m.cpu.captureCpuState();
  need(cpu.pc === S.CINLP && cpu.sp === S.STKTOP - 2 && word(cpu.sp) === S.LINLOOP + 3,
    'PUBLIC_END_CURRENT_BDOS_STACK');
  need(cpu.cycle_counter === 0 && cpu.halted === false &&
    cpu.do_delayed_di === false && cpu.do_delayed_ei === false &&
    m.tec1g.state.input.nmiPending === false &&
    m.tec1g.state.display.tms9918.stateSnapshot().active === false &&
    m.tec1g.state.timing.clockHz === 4000000, 'PUBLIC_END_CPU_INPUT_STATE');
  const observed = monitor.capture(), pending = observed.pending;
  need(observed.stopped === false && observed.firstFailureLatched === false &&
    !observed.front && !observed.queued && !observed.tickOverflow && observed.tickCaptureError === null,
    'PUBLIC_END_ACTIVE_FRONT_OR_INPUT');
  need(pending && observed.callCount === observed.calls.length && observed.callCount >= 1 &&
    pending.id === observed.callCount && equal(pending, observed.calls.at(-1)),
    'PUBLIC_END_PENDING_LEDGER_JOIN');
  need(pending.service === 10 && pending.parameter === S.CMDBUF && pending.fixture === false &&
    pending.outcome === null && pending.retwordSeen === false, 'PUBLIC_END_COUNTED_CONTINUATION');
  need(pending.entry.pc === S.BENTRY && pending.entrySp === S.CSTKTOP - 2 &&
    pending.returnPc === S.MLGOT && pending.returnSp === S.CSTKTOP &&
    word(S.OLDSP) === pending.entrySp && word(pending.entrySp) === S.MLGOT &&
    word(S.PARAM) === S.CMDBUF, 'PUBLIC_END_CCP_CALLER_STACK');
  const front = pending.front;
  need(front && front.pc === 5 && front.service === 10 && front.parameter === S.CMDBUF &&
    front.sp === pending.entrySp && front.returnPc === S.MLGOT && front.returnSp === S.CSTKTOP &&
    front.visitedVeneer === true && front.veneer === word(6) && m.read(5) === 195 &&
    m.read(front.veneer) === 195 && word(front.veneer + 1) === S.BENTRY,
    'PUBLIC_END_GENUINE_BDOS_FRONT');
  const fnline = observer.fnlineFor(pending.id);
  need(fnline && fnline.callId === pending.id && fnline.pc === S.FNLINE &&
    fnline.sp === S.STKTOP && fnline.service === 10 && fnline.parameter === S.CMDBUF &&
    fnline.cycle >= pending.entry.cycle && fnline.cycle <= m.cycles,
    'PUBLIC_END_ACTUAL_FNLINE_ENTRY');
  need(observed.calls.slice(0, -1).every(call => call.fixture === false &&
    call.outcome?.kind === 'matched-retword'), 'PUBLIC_END_PRIOR_RETURN');
  need(typeof boot === 'boolean' && (boot ? observed.keyCount === 0 : observed.keyCount > 0),
    'PUBLIC_END_BOOT_KEY_SCOPE');
  const idle = boot ? null : monitor.assertSerialIdle();
  return copy({ classification: 'UNRETURNED_CCP_CONSOLE_CONTINUATION',
    matchedReturn: false, fixtureLease: false, outputStart, outputEnd: m.output.length,
    suffixBytes: m.output.slice(-4), pc: m.pc, cpu, pending, fnline, serialIdle: idle,
    cycle: m.cycles, tecCycle: m.tec1g.state.timing.cycleClock.now(),
    completedPriorCalls: observed.callCount - 1, keyCount: observed.keyCount,
    line: { history: m.read(S.HFLAG), startup: m.read(S.STPOS), count: m.read(S.LINCNT),
      pointer: word(S.LINPTR), maximum: m.read(S.LINMAX), pendingCharacter: m.read(S.PENDING),
      rxFull: m.read(S.RXFULL), mode: m.read(S.CONMOD), user: m.read(S.USERNO) } });
}
