// Root tool sequence. The actual terminal
// is followed by capture closure at once.
const context = load('rpkRootAllocation');
if (context === null || typeof context !== 'object' ||
    Object.keys(context).sort().join(',') !==
      'allocationCommit,issuedByRoot,kind,packetCommit,readySha256,runtimeAuthority' ||
    context.kind !== 'ROMPRICE_ROOT_OPERATOR_ALLOCATION' ||
    context.issuedByRoot !== true || context.runtimeAuthority !== true ||
    !/^[0-9a-f]{40}$/.test(context.allocationCommit) ||
    !/^[0-9a-f]{40}$/.test(context.packetCommit) ||
    !/^[0-9a-f]{64}$/.test(context.readySha256)) {
  throw new Error('separate exact root context required');
}
const python = '/opt/tool/runtime/dependencies/python/bin/python3.12';
const base = '/workspace/thorium/tools/qualification/rompeak/';
const cleared = '/usr/bin/env -i PATH=/usr/bin:/bin LANG=C.UTF-8 LC_ALL=C.UTF-8 TMPDIR=/tmp ';
const quote = value => "'" + value.replaceAll("'", "'\\''") + "'";
const utf8 = value => {
  let count = 0;
  for (const character of value) {
    const point = character.codePointAt(0);
    count += point <= 0x7f ? 1 : point <= 0x7ff ? 2 : point <= 0xffff ? 3 : 4;
  }
  return count;
};
const preflightCommand = cleared + python + ' -I -S -B ' + base + 'ops/pre.py ' + quote(JSON.stringify(context));
const runtimeCommand = 'set -o noclobber\numask 077\nexec ' + cleared + python +
  ' -I -S -B ' + base + 'peak.py /workspace/scratch/r814pk01/grant.dat' +
  ' > /workspace/scratch/rpktool1.out 2> /workspace/scratch/rpktool1.err';
const state = {
  kind: 'ROMPRICE_AUTOMATIC_ROOT_SEQUENCE_REVIEW_REQUIRED', rootContext: context,
  acceptance: false, logicalSlotReleased: false, nativeQualification: false,
  preflightCommand, runtimeCommand, preflight: [], runtime: [], closure: []
};
store('rpkAutomaticActual', state);
async function terminal(history, command) {
  let response = await tools.exec_command({cmd: command, workdir: '/workspace/thorium',
    login: false, yield_time_ms: 1000, max_output_tokens: 8000});
  history.push(response);
  store('rpkAutomaticActual', state);
  while (response.session_id !== undefined && response.exit_code === undefined) {
    response = await tools.write_stdin({session_id: response.session_id, chars: '',
      yield_time_ms: 1000, max_output_tokens: 8000});
    history.push(response);
    store('rpkAutomaticActual', state);
  }
  if (!Number.isInteger(response.exit_code)) throw new Error('actual terminal remains unknown');
  return response.exit_code;
}
state.externalRootStartUtcMs = Date.now();
try {
  const preflightCode = await terminal(state.preflight, preflightCommand);
  state.preflightTerminalUtcMs = Date.now();
  let summary = null;
  try { summary = JSON.parse(state.preflight.map(row => row.output).join('').trim()); }
  catch (error) { state.preflightSummaryError = String(error); }
  state.preflightSummary = summary;
  const rowOK = (row, path) => row !== null && typeof row === 'object' &&
    row.path === path && row.realpath === path && row.mode === '0o600' &&
    Number.isSafeInteger(row.bytes) && row.bytes > 0 && /^[0-9a-f]{64}$/.test(row.sha256);
  const admitted = preflightCode === 0 && summary !== null &&
    summary.kind === 'ROMPRICE_ORIGINAL_PREFLIGHT_COMPLETE' && summary.subjectExecuted === false &&
    summary.nativeQualification === false && summary.readyFrameSha256 === context.readySha256 &&
    Number.isSafeInteger(summary.members) && summary.members >= 1307 &&
    rowOK(summary.preflight, '/workspace/scratch/r814pk01/pre.dat') && summary.preflight.bytes <= 2097152 &&
    rowOK(summary.grant, '/workspace/scratch/r814pk01/grant.dat') && summary.grant.bytes <= 16384 &&
    /^[1-9][0-9]*$/.test(summary.originalEntryMonotonicNs) &&
    Number.isSafeInteger(summary.finalDataSelfPeakBytes) && summary.finalDataSelfPeakBytes > 0 &&
    summary.finalDataSelfPlusTailBytes === summary.finalDataSelfPeakBytes + 8388608 &&
    summary.finalDataSelfPlusTailBytes <= 629145600 &&
    state.preflightTerminalUtcMs - state.externalRootStartUtcMs < 5000;
  if (admitted) {
    state.runtimeStartUtcMs = Date.now();
    state.runtimeExitCode = await terminal(state.runtime, runtimeCommand);
    state.runtimeTerminalUtcMs = Date.now();
    state.actualOwnerElapsedMs = state.runtimeTerminalUtcMs - state.runtimeStartUtcMs;
    state.actualOwnerWithin118Seconds = state.actualOwnerElapsedMs >= 0 && state.actualOwnerElapsedMs < 118000;
    state.phase = 'SUBJECT_TERMINAL';
  } else {
    state.phase = 'PREFLIGHT_FAILED';
    state.subjectStarted = false;
  }
  let argument = JSON.stringify(state);
  const fullHistoryBytes = utf8(argument);
  if (fullHistoryBytes > 65536) {
    state.historyInterfaceExceeded = true;
    state.historyRetentionExceeded = fullHistoryBytes > 1048576;
    state.fullHistoryBytesBeforeClosure = fullHistoryBytes;
    store('rpkAutomaticActual', state);
    const source = state.phase === 'SUBJECT_TERMINAL' ? state.runtime : state.preflight;
    argument = JSON.stringify({
      kind: 'ROMPRICE_FAILURE_CLOSURE_REFERENCE', historyInline: false,
      fullHistoryRootStore: 'rpkAutomaticActual', fullHistoryBytes,
      historyRetentionExceeded: state.historyRetentionExceeded,
      terminalWitness: {exit_code: source.at(-1).exit_code,
        provenance: 'root projection of known actual terminal; full response retained separately'},
      phase: state.phase, rootContext: context, preflightSummary: summary,
      runtimeExitCode: state.runtimeExitCode,
      externalRootStartUtcMs: state.externalRootStartUtcMs,
      runtimeStartUtcMs: state.runtimeStartUtcMs, runtimeTerminalUtcMs: state.runtimeTerminalUtcMs,
      acceptance: false, logicalSlotReleased: false, nativeQualification: false
    });
    if (utf8(argument) > 65536) throw new Error('failure-only closure envelope exceeds bound');
  }
  const command = cleared + python + ' -I -S -B ' + base + 'ops/close.py ' + quote(argument);
  state.closureExitCode = await terminal(state.closure, command);
  state.externalRootEndUtcMs = Date.now();
  state.externalElapsedMs = state.externalRootEndUtcMs - state.externalRootStartUtcMs;
  state.withinOriginal120Seconds = state.externalElapsedMs >= 0 && state.externalElapsedMs <= 120000;
  state.closureSummary = JSON.parse(state.closure.map(row => row.output).join('').trim());
  state.captureClosureObserved = state.closureExitCode === 0 &&
    state.closureSummary.state === 'ROMPRICE_CAPTURES_CLOSED_REVIEW_REQUIRED' &&
    state.closureSummary.errors === 0;
  state.normalCandidate = state.captureClosureObserved && state.withinOriginal120Seconds &&
    state.runtimeExitCode === 0 && state.actualOwnerWithin118Seconds === true &&
    !state.historyInterfaceExceeded && state.closureSummary.normalCandidate === true;
} catch (error) {
  state.rootError = String(error);
  state.externalRootErrorUtcMs = Date.now();
  state.captureClosureObserved = false;
  state.normalCandidate = false;
}
store('rpkAutomaticActual', state);
text(state);
