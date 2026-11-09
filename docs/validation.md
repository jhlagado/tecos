# Compact source validation

## Current SAVE source and images

The SAVE repair is qualified in emulation only. Three source states matter:

| Source | TED.COM (11925 bytes) | Meaning |
| --- | --- | --- |
| `6241276` | `6f0e259b2674fe6092e2ef93c073d94f0e61c8b2089859a990b378247db2aa1f` | KD-249 SAVE repair. Historical baseline only. |
| `216eed0` | `ab02170cce73e2706b6bd37ebf77c9289cb41b8bc10f68c8e10eb4f1ae0a900c` | Adds the read-only refusal. Superseded. |
| current | `75fd6c64d8e07f6733f3ecd94d2dcaf19f6080fa8ef8c20b37e2fa54fcbc269a` | Read-only status `16h` and no rollback after install |

The current image `75fd6c64…` is the release 1 TED. `build.json` and
`dist/TED.COM` record it, built and checked against desktop Atom by
`tools/build-ted.sh --atom --record`. It is evidenced in emulation: Origo
P2 `saveos01` runs it on TEC-OS, and TEC-OS's `test/ted.test.mjs` passes on
its starter card, which pins this image. It has no physical-hardware or
native-gate qualification. The same toolchain rebuilds `6f0e…` from
`6241276` and `ab02170c…` from `216eed0`.
`ted/test/fixtures/ted-native.json` and the `c5native` packet name `6f0e…`
as the historical baseline only.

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
Byte equality is established separately (Origo P2 `mainident01`): TAS is
unchanged, and TED and TDB differ from Thorium `main`'s images only by the
SAVE and DBE-53 repairs. Historical results retain their original inputs.

The current source also includes the independently reviewed TAS/TED sentence
revision. All 49 source identities have a complete application readback, with
42 files changed and seven unchanged. The exact source-format catalogs were
rebound without changing rules, protected text or exceptions. Fresh TAS22 and
TED27 static checks pass. The combined72-file check still reports exactly the
five generated TDB inputs above and no other faults.

The separate DBE-53 listing fix adds `jr stPast` after the one-byte fallback.
Its four native cases ran once against the historical TEC-OS `814bc44` ROM
(Origo P5 `dbe53native01`); the tracked `tdb/test/dbe53/bundle.dat` stays
inactive. TDB is outside release 1, and `build.json` still records its
pre-repair image `adce6242`.

In source83.tsv, current hashes and byte counts include the wording revision
and the DBE-53 listing repair. The origin columns retain their historical input
identities. They do not assert that current source equals the original bytes.
