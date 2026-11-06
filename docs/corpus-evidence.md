# Formal corpus qualification

The 260 frozen definitions in `test/cases.json` remain unchanged. The approved
portable-channel profile supersedes 27 prior-D1 fixtures, leaving 233 active
cases. Qualification records live separately from fixture definitions.

`test/oracles-control.json` qualifies 24 expected observations against the pinned
historical reference audit. It preserves the reference bytes and records the
approved target error framing. The one numeric-output projection concerns the
exact integer 2; it does not qualify general floating-point output.

`test/native-control-evidence.json` retains the actual pinned-emulator run.
Nineteen cases compiled natively and matched their qualified observations in a
fresh execution without compiler or source present. Five were refused as
unimplemented: T80-negative, T88-positive, T88-negative, T88-boundary and
T99-negative. Those refusals are blocked cases, never compatibility passes.
This is 19/233 active inventory cases (8.15%), not an estimate of project effort.

The validator checks physical source bytes, compiler identity at entry, actual
BDOS reads/writes/rename, generated and loaded executable hashes, fresh-program
output and termination, and memory guards. Fault injection is forbidden in both accepted compiler and
fresh-program observations. It recomputes the coverage summary.
`npm test` validates this retained evidence and rejection controls; it does not
perform new native executions. Changing the distributed compiler invalidates
this evidence until it is rerun.

To produce fresh evidence, use the documented pinned harness and bounded runner
with `tools/qualify-native-slice.mjs` and group `corpus`. This includes the normal
HELLO baseline, then all 24 qualified fixtures. Keep unimplemented refusals in
the report. Additional oracle families require their own reference qualification
before their native results can contribute to formal coverage.
