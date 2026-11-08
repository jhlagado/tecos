# Compact source validation

The current branch also contains an unqualified SAVE repair candidate at
`6241276`. Its modern source is the exact reviewed projection; the selected
legacy fixture and ledger are predetermined reference data. The expected
TED image is11925 bytes/SHA256 `6f0e259b2674fe6092e2ef93c073d94f0e61c8b2089859a990b378247db2aa1f`.
No new native image or full repair qualification is claimed. The static passes
below predate that functional patch; its refreshed formatter bindings still
need their own reviewed check. Existing build/dist outputs are not adopted
repair artifacts. Main and downstream firmware pins remain unchanged.

The source folders are `tas/src/`, `ted/src/` and `tdb/src/`. The 71 assembly
and include files use lowercase 8.3 names. `source83.tsv` records their origins
and current identities, including the renamed demo project descriptor.

The static checker passed all 55 positive and negative controls. The actual
TAS manifest passed for 22 files and the TED manifest passed for 27 files.
The complete source manifest reported five missing generated TDB inputs:
`bodyorg.asm`, `sizes.asm`, `patches.bin`, `body.bin` and `bitmap.bin`.
It reported no other faults. The TDB build must produce those inputs before
the complete input check can pass.

These checks cover text layout, names, recorded declarations and include links.
They do not establish assembled-byte or symbol equality. Native preservation,
fresh build outputs and semantic comment corrections remain separate work.
Historical results retain their original inputs.

The current source also includes the independently reviewed TAS/TED sentence
revision. All 49 source identities have a complete application readback, with
42 files changed and seven unchanged. The exact source-format catalogs were
rebound without changing rules, protected text or exceptions. Fresh TAS22 and
TED27 static checks pass. The combined72-file check still reports exactly the
five generated TDB inputs above and no other faults.

The separate DBE-53 listing fix adds `jr stPast` after the one-byte fallback.
Its native build and behaviour remain unqualified. The test source is under
`tdb/test/dbe53/`; its input bundle is inactive pending exact historical ROM,
debug-map, build and runtime bindings. Product main has not adopted this work.

In source83.tsv, current hashes and byte counts include the wording revision
and pending listing repair. The origin columns retain their historical input
identities. They do not assert that current source equals the original bytes.
