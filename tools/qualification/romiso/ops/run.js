// Root orchestrates one complete control.
// Close captures as soon as the outer ends.
const root = load('romisoRootAllocation');
const fields = ['kind', 'runtimeAuthority', 'rootAllocationCommit', 'packetCommit',
  'offerSha256', 'sourceAdmissionAccepted', 'combinedCommandAccepted'];
if (root === null || typeof root !== 'object' ||
    Object.keys(root).sort().join(',') !== fields.sort().join(',') ||
    root.kind !== 'ROMISO_ROOT_OPERATOR_CONTEXT' || root.runtimeAuthority !== true ||
    root.sourceAdmissionAccepted !== true || root.combinedCommandAccepted !== true ||
    !/^[0-9a-f]{40}$/.test(root.rootAllocationCommit) ||
    !/^[0-9a-f]{40}$/.test(root.packetCommit) || !/^[0-9a-f]{64}$/.test(root.offerSha256)) {
  throw new Error('separate exact root allocation context required');
}
const python = '/opt/tool/runtime/dependencies/python/bin/python3.12';
const source = '/workspace/thorium/tools/qualification/romiso/';
const cleared = '/usr/bin/env -i PATH=/usr/bin:/bin LANG=C.UTF-8 LC_ALL=C.UTF-8 TMPDIR=/tmp ';
const quote = value => "'" + value.replaceAll("'", "'\\''") + "'";
const utf8 = value => {
  let count = 0;
  for (const character of value) {
    const p = character.codePointAt(0);
    count += p <= 0x7f ? 1 : p <= 0x7ff ? 2 : p <= 0xffff ? 3 : 4;
  }
  return count;
};
const runtimeCommand = 'set -o noclobber\numask 077\nexec ' + cleared + python +
  ' -I -S -B ' + source + 'launch.py /workspace/scratch/r814iso1.alc' +
  ' > /workspace/scratch/r814iso1.out 2> /workspace/scratch/r814iso1.err';
const state = {kind: 'ROMISO_AUTOMATIC_ROOT_SEQUENCE_REVIEW_REQUIRED',
  acceptance: false, logicalSlotReleased: false, nativeQualification: false,
  runtimeCommand, preflight: [], runtime: [], closure: []};
async function terminal(history, command) {
  let response = await tools.exec_command({cmd: command, workdir: '/workspace/thorium',
    shell: '/usr/bin/dash', login: false, yield_time_ms: 1000, max_output_tokens: 8000});
  history.push(response); store('romisoAutomaticActual', state);
  while (response.session_id !== undefined && response.exit_code === undefined) {
    response = await tools.write_stdin({session_id: response.session_id, chars: '',
      yield_time_ms: 1000, max_output_tokens: 8000});
    history.push(response); store('romisoAutomaticActual', state);
  }
  if (!Number.isInteger(response.exit_code)) throw new Error('actual terminal remains unknown');
  return response.exit_code;
}
state.externalRootStartUtcMs = Date.now();
state.rootContext = {...root, externalRootStartUtcMs: state.externalRootStartUtcMs};
state.preflightCommand = cleared + python + ' -I -S -B ' + source +
  'ops/pref.py ' + quote(JSON.stringify(state.rootContext));
store('romisoAutomaticActual', state);
try {
  const code = await terminal(state.preflight, state.preflightCommand);
  state.preflightTerminalUtcMs = Date.now();
  let summary = null;
  try { summary = JSON.parse(state.preflight.map(row => row.output).join('').trim()); }
  catch (error) { state.preflightSummaryError = String(error); }
  state.preflightSummary = summary;
  const rowOK = (row, suffix, maximum) => row !== null && typeof row === 'object' &&
    row.path === '/workspace/scratch/r814iso1.' + suffix && row.realpath === row.path &&
    row.mode === '0o600' && Number.isSafeInteger(row.bytes) && row.bytes > 0 &&
    row.bytes <= maximum && /^[0-9a-f]{64}$/.test(row.sha256);
  const admitted = code === 0 && summary !== null &&
    summary.kind === 'ROMISO_ROOT_PREFLIGHT_COMPLETE' && summary.complete === true &&
    summary.subjectExecuted === false && summary.nativeQualification === false &&
    summary.offerSha256 === root.offerSha256 && summary.packetCommit === root.packetCommit &&
    summary.rootAllocationCommit === root.rootAllocationCommit &&
    summary.originalRootUtcMs === state.externalRootStartUtcMs &&
    rowOK(summary.preflight, 'pre', 32768) && rowOK(summary.allocation, 'alc', 16384) &&
    rowOK(summary.observation, 'obs', 2097152) &&
    Number.isSafeInteger(summary.distinctInputs) && summary.distinctInputs >= 1042 &&
    Number.isSafeInteger(summary.externalDeadlineBootNs) && summary.externalDeadlineBootNs > 0 &&
    Number.isSafeInteger(summary.finalSelfBytes) && summary.finalSelfBytes > 0 &&
    summary.finalSelfPlusTailBytes === summary.finalSelfBytes + 8388608 &&
    summary.finalSelfPlusTailBytes <= 629145600 &&
    state.preflightTerminalUtcMs >= state.externalRootStartUtcMs &&
    state.preflightTerminalUtcMs - state.externalRootStartUtcMs < 120000;
  if (admitted) {
    state.subjectStarted = true;
    state.runtimeStartUtcMs = Date.now();
    state.runtimeExitCode = await terminal(state.runtime, runtimeCommand);
    state.runtimeTerminalUtcMs = Date.now();
    state.actualOuterElapsedMs = state.runtimeTerminalUtcMs - state.runtimeStartUtcMs;
    state.actualOuterWithin118Seconds = state.actualOuterElapsedMs >= 0 && state.actualOuterElapsedMs < 118000;
    state.phase = 'SUBJECT_TERMINAL';
  } else {
    state.subjectStarted = false; state.phase = 'PREFLIGHT_FAILED';
  }
  let argument = JSON.stringify(state);
  const fullHistoryBytes = utf8(argument);
  if (fullHistoryBytes > 65536) {
    state.historyInterfaceExceeded = true;
    state.historyRetentionExceeded = fullHistoryBytes > 8388608;
    state.fullHistoryBytesBeforeClosure = fullHistoryBytes;
    store('romisoAutomaticActual', state);
    const history = state.phase === 'SUBJECT_TERMINAL' ? state.runtime : state.preflight;
    argument = JSON.stringify({kind: 'ROMISO_FAILURE_CLOSURE_REFERENCE', historyInline: false,
      fullHistoryRootStore: 'romisoAutomaticActual', fullHistoryBytes,
      historyRetentionExceeded: state.historyRetentionExceeded,
      terminalWitness: {exit_code: history.at(-1).exit_code,
        provenance: 'root projection of known actual terminal; full response retained separately'},
      phase: state.phase, rootContext: state.rootContext, preflightSummary: summary,
      runtimeExitCode: state.runtimeExitCode, externalRootStartUtcMs: state.externalRootStartUtcMs,
      runtimeStartUtcMs: state.runtimeStartUtcMs, runtimeTerminalUtcMs: state.runtimeTerminalUtcMs,
      acceptance: false, logicalSlotReleased: false, nativeQualification: false});
    if (utf8(argument) > 65536) throw new Error('failure-only closure envelope exceeds bound');
  }
  state.closureExitCode = await terminal(state.closure,
    cleared + python + ' -I -S -B ' + source + 'ops/close.py ' + quote(argument));
  state.externalRootEndUtcMs = Date.now();
  state.externalElapsedMs = state.externalRootEndUtcMs - state.externalRootStartUtcMs;
  state.withinOriginal120Seconds = state.externalElapsedMs >= 0 && state.externalElapsedMs <= 120000;
  state.closureSummary = JSON.parse(state.closure.map(row => row.output).join('').trim());
  state.captureClosureObserved = state.closureExitCode === 0 &&
    state.closureSummary.state === 'ROMISO_CAPTURES_CLOSED_REVIEW_REQUIRED' && state.closureSummary.errors === 0;
  state.normalCandidate = state.captureClosureObserved && state.withinOriginal120Seconds &&
    state.actualOuterWithin118Seconds === true && state.runtimeExitCode === 0 &&
    !state.historyInterfaceExceeded && state.closureSummary.normalCandidate === true;
} catch (error) {
  state.rootError = String(error); state.rootErrorUtcMs = Date.now();
  state.captureClosureObserved = false; state.normalCandidate = false;
}
store('romisoAutomaticActual', state);
text(state);
