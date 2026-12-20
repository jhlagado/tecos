# Smaller linked runtimes

BAZC selects separate runtime modules for random numbers and for string-only
console input. A program using RND no longer links the trigonometry, logarithm,
exponential, power and square-root routines. A program with only string INPUT
no longer links the decimal input parser or its 400-byte workspace.

| Selected feature | Linked module | Bytes |
| --- | --- | ---: |
| RND / seeded RANDOMIZE | RN | 389 |
| Other maths functions | MF | 1,946 |
| String-only INPUT, or GET | IS | 607 |
| Any numeric INPUT | IN | 632 |
| Numeric parsing for INPUT or VAL | DV plus workspace | 1,212 + 400 |

The compiler scans the whole source in pass 1. If any INPUT target is numeric,
all INPUT calls use the numeric-capable variant. Both input variants have the
same four public entry offsets, so an early string INPUT and a later numeric
INPUT cannot disagree about a call target. GET of a numeric variable needs no
decimal parser; VAL independently selects it even with string-only INPUT.
The RND module retains the previous xorshift32 algorithm, negative seeding,
zero-argument refresh mixing and Level II bounded-integer form. RANDOMIZE uses
that same module and shared context seed. Programs using other maths alongside
RND select both modules.

These modules are native TAS outputs, with their relocation classes derived
from repeat assemblies at moved origins and imports. `prepare-logic-binding.mjs`
regenerates their checked manifests; `build-rtl.mjs` packages the library and
its directory. The generated-program verifier checks the selected variant byte
for byte after relocation. Library identity checks still reject mismatched
compiler/library pairs.

The full library stores both input variants and is 12,800 bytes, up from 12,032.
That file is a compile-time catalogue. Generated executables contain only the
selected modules; the library is not loaded beside a running executable.
The packed compiler remains 13,184 bytes.

## Measured applications

With the same initial Caverns BASIC source, the COM decreased from 42,240 to
38,912 bytes. It compiles and runs with the normal Tecos shell resident.
BOUNCE.BAS decreased from 20,736 to 18,944 bytes and retains its sprite controls.
TIMES.BAS stays within its previous 9,600-byte record-padded file size.
The subsequent Caverns BASIC table caching and gameplay trial is 38,272 bytes;
that trial's gameplay choices are separate from these compiler changes.

Caverns' table caching avoids repeated DATA scans and uses integer array
indexing in separate simple operations. Before those source changes, the
same newly linked runtime took approximately 3.04 million cycles for the first
NORTH command; the table-cached trial took 1.81 million. LOOK fell from 1.36 to
0.88 million. These are emulator samples, not physical-board measurements.

Source error-location records are preserved, including line and statement
numbers. No diagnostic information was removed to reach the size target.
Finer expression generation, compact location records and splitting additional
maths/input operations remain possible follow-up optimizations.

## Verification

The revised binary passed all 704 existing native regression cases, including
542 successful native compilations and expected compile/runtime refusals.
Separate runs passed the 49 independently qualified control/arithmetic oracles
and seven added link-selection cases (plus their common HELLO control).
The new selection cases cover RND alone, RND plus trigonometry, string INPUT,
string then numeric INPUT, numeric then string INPUT, numeric GET and string
INPUT plus VAL. Their ordinary execution checks are accompanied by positive
and negative assertions about which modules were actually linked.

The native harness runs real CCP, BDOS, BIOS and SD file operations. It removes
BAZC.COM, BAZC.RTL and the source before executing each generated program, and
checks register contracts, memory bounds, errors and artifact identity. These
checks establish the tested behaviour; they do not claim complete Microsoft
BASIC compatibility or physical hardware qualification.

Reproduce the build using the pinned harness in `docs/native-harness.md`, then:

```
node tools/prepare-logic-binding.mjs TECOS_ROOT PACKET_OUTPUT test/logic-binding.json
node tools/build-rtl.mjs build/BAZC.RTL src/generated/rtl.inc
node tools/build-native.mjs TECOS_ROOT PACKET_OUTPUT build/BAZC.COM build/runtime-build.json
node tools/qualify-native-slice.mjs TECOS_ROOT PACKET_OUTPUT build/BAZC.COM build/runtime-build.json build/native-all.json all
node tools/qualify-native-slice.mjs TECOS_ROOT PACKET_OUTPUT build/BAZC.COM build/runtime-build.json build/native-linking.json linking
```

## Source metadata and REM

The statement scanner skips REM before emitting a source-context record or
statement code (`src/compiler/scan.asm`, STATEMEN). Numbered comment lines still take
four-byte entries in the compiler's line table (`src/compiler/lines.asm`, LNOTE), and
source-line length and compilation capacity limits still apply.

The author-refined Tecos Caverns source expanded its compact copyright,
provenance and recovery header from three to seven REM lines. Native rebuilding
with this compiler produced the identical 39,680-byte executable (SHA-256
`b18a568223a9862117db8c815504e1a43038a9765c0e815a5c59d940874dbf8d`).
The remarks themselves are therefore not a reason to omit essential credits
from a distributed BASIC source. Longer commentary can remain in accompanying
documentation so the source stays comfortable to edit on the target machine.

## Compact source-location emission, 16 November 2026

The current recorder uses a seven-byte CALL/inline-word prefix rather than
nine caller-side instruction bytes. It adds ten bytes to the selected console
module and removes two bytes at every statement. The qualified source used for
the current investigation has 669 sites: the Caverns logical image decreases
by 1,328 bytes and its COM file by 1,408 bytes, to 38,272. The BASIC source and
game rules are unchanged. These numbers belong to the current rewritten game,
not the earlier 38,272-byte historical trial above.

The complete RTL file crosses a CP/M record boundary and becomes 12,928 bytes;
the generated game only pays the ten-byte helper increase, not that record
padding or the whole library. See [compact emission](compact-emission.md) for
behaviour, memory, speed and collection evidence.
