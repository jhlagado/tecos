# Formal corpus qualification

The 260 frozen definitions in `test/cases.json` remain unchanged. The approved
portable-channel profile supersedes 27 prior-D1 fixtures, leaving 233 active
cases. Qualification records live separately from fixture definitions.

`test/oracles-control.json` qualifies 49 expected observations against the pinned
historical reference audit. It preserves the reference bytes and records the
approved target error framing. Numeric-output projections concern the registered exact integer observations;
they do not qualify general floating-point output.

`test/native-control-evidence.json` retains the actual pinned-emulator run.
All49 cases compiled natively and matched their qualified observations in
fresh executions without compiler or source present. Numeric LET and TYPE
MISMATCH (T88-positive/boundary) are now implemented; no qualified case remains
blocked. This is49/233 active cases (21.03%), not project-effort completion.
The other184 active definitions remain unqualified. Earlier22/2 evidence remains
in repository/study history; no frozen definition or oracle was weakened.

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
