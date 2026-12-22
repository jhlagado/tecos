# Compact source validation

## Current SAVE source and images

The SAVE repair is qualified in emulation only. These source states matter:

| Source | TED.COM | Meaning |
| --- | --- | --- |
| `6241276` | `6f0e259b2674fe6092e2ef93c073d94f0e61c8b2089859a990b378247db2aa1f` (11925 bytes) | KD-249 SAVE repair. Historical baseline only. |
| `216eed0` | `ab02170cce73e2706b6bd37ebf77c9289cb41b8bc10f68c8e10eb4f1ae0a900c` (11925 bytes) | Adds the read-only refusal. Superseded. |
| `1529cfd` | `75fd6c64d8e07f6733f3ecd94d2dcaf19f6080fa8ef8c20b37e2fa54fcbc269a` (11925 bytes) | Read-only status `16h` and no rollback after install. Superseded. |
| `967678c` | `150a19bd3a63f818de5519432de25b08c5463d7f6d458b0e1169c7c72f2cac42` (12154 bytes) | KD-262 language table: `.BAS` builds with `BAZA`, with no debugger. Superseded. |
| `73f6122` | `4f62239086e63c8dcf8c4b574f4998891fb38568181b83defb07d8cf0526fc69` (12334 bytes) | `00h` padding in the last record ends a file, and error 03 gives the bad byte's line and column. Superseded. |
| current | `c6c8374a8f3499e974503083e543738db4ad13aff96a7ae3c52c717d220a5573` (12335 bytes) | A name or `ARGS` stops at an `&` after a blank, as at a `!`, where TEC-OS's shell would split the build line |

`4f622390…` (`73f6122`) is the release 1 TED candidate. The current image
`c6c8374a…` adds the `&` stop. `build.json` and `dist/TED.COM` record the
current image; `tools/build-ted.sh` builds it with `TAS` and fails on any
other bytes. It is evidenced in emulation only, on
TEC-OS: `ted/test/saveos.mjs` passes 7 cases, `ted/test/loados.mjs` 20, and
`ted/test/langos.mjs` 15 with a stand-in `BAZA.COM` and one more that records
a real BAZA. With Baza `ae6a00d`'s `dist/` that one builds and runs under
`^T R`. `150a19bd…` fails `loados.mjs`'s first six `00h` cases with a bare
`EDIT error 03` and passes its three `^Z` cases; its 11 edge cases were added
after that comparison. These scripts are development evidence: no gate, pin
or qualification. TEC-OS's starter card still pins `75fd6c64…` until its
repin. It has no physical-hardware or native-gate qualification. The same
toolchain rebuilds `6f0e…` from `6241276` and `ab02170c…` from `216eed0`.

The language table moved the loader, `load.asm`, from the resident code into
the startup overlay, which it alone uses: the resident part had one byte left
below the workspace at `2400h`. The resident code ends at `239Ah`, 102 bytes
short of `2400h`; the loader's `00h` rule and error place added nothing to it,
and the `&` stop 13 bytes. The overlay ends at `312Fh`, and THOR.PRJ's
1,024-byte room after it at `352Fh`, 187 bytes below the text at `35EAh`.
The function keys (F1 help pages, F3's offered name, F5 under `BAZ`) did not
fit: retiring `^T` freed about 60 bytes, and the resident code came to `24ADh`.
The code limit and the workspace moved up 256 bytes, to `2500h` and `2784h`,
so the resident part has 83 bytes spare and the text starts at `36EAh`, 256
bytes later.
TED then took `RST 1` to `RST 5` (`0008h` to `002Fh`) for its five most
called routines, `trmRaw`, `staByt`, `TRACAL`, `docReaBy` and `layBou1`:
77 resident calls became one-byte `RST`s, as in BAZA. Under Origo KD-434
as I relaxed it, these five are the running program's: TED writes them in
`entry`, before any code that uses them, and saves nothing, since every
program on TEC-OS starts after a warm boot with them at their defaults and
the warm boot it ends with sweeps them. Each slot holds its routine's first
instructions, all of `TRACAL`, then a jump on, so those bytes leave the
resident part too, and the start-up overlay's `TRACAL` calls are `RST 3`
as well. The resident code ends at `23FFh`, one byte below `2400h`, so the
code limit and the workspace are back at `2400h` to `2684h`, and the text
at `35EAh`, as before the function keys. The extra jump costs under one
percent: opening a 400-line file 0.03%, 60 lines of scrolling 0.76%, 40
typed keys 0.61%, in guest cycles.
`runError` prints the place from `LoaWhr` in the overlay, which is intact when
a start fails.
The workspace, and so `Cursor` and the text's room, did not move then.

The tidied layout of December 2026 changed three of these facts. `RST 5`
now holds the 16-bit compare, `or a`, `sbc hl,de` and `ret`, which most
compares outside the hot loops and the document checks reach in one byte,
and `layBou1` is an ordinary call. `RST 4` enters
`docReaBy` with `Length` in DE, and `docReaBy` keeps HL on every exit.
`rstIn` still writes all five slots, 40 bytes, so no byte of `0008h` to
`002Fh` keeps what RAM held. The image now holds only code and initialised
data, end to end from `0100h`: the resident and document code, then the
start-up overlay, which runs once from the space used for the wanted screen
afterwards. The workspace and zero-initialised variables follow that screen,
and `entry` clears them before anything reads them. `LENGTH`, `CURSOR` and
`TEXCAP` keep their offsets from the workspace base, `WORBAS`, and the tests
read their addresses from the `ted.sym` beside the image. Every byte of
resident or document code saved now shrinks the file by one byte and raises
`TexCap` by one.
`tools/check-build.mjs TED` reads `build/ted/ted.sym` and fails the build,
before any record, if `StaEnd`, the end of the start-up's variables, passes
the first shadow-state byte `TrmSha`, if the workspace's end `WOREND` passes
`TEXTBASE`, if the image's length is not `IMGEND` less `CODEBASE`, or if a
source in `ted/src` holds a `DS` fill other than an RST slot's
`DS rstImg+N-$`.
The remembered root of December 2026 took `TED.PRJ`, `ARGS`, BASIC's row
and F5's skip of a current build out of TED. The start-up no longer reads
`TED.PRJ`, so its 1,025-byte room after the overlay went with it, and the
check above reads `StaEnd` where it read `StPlim`. `ted/test/langos.mjs`
now covers `.ASM` and text only, with the root's prompt, a stand-in
`TAS.COM` for the diagnostic's control bytes and no `BAZC` option.
`ted/test/fixtures/ted-native.json` and the `c5native` packet name `6f0e…`
as the historical baseline only.

The source folders are `tas/src/`, `ted/src/` and `tdb/src/`. The 71 assembly
and include files use lowercase 8.3 names. `source83.tsv` records their origins
and current identities, including the renamed demo project descriptor.

The static checker passed all 55 positive and negative controls. The actual
TAS manifest passed for 22 files and the TED manifest passed for 27 files.
After KD-262 the TED manifest passes again with its rows rebound: 136
exceptions used, and the complete manifest reports only the five generated
TDB inputs.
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
inactive. TDB is outside release 1. `build.json` records its image after the repair,
`5fce23d5…`, which `TAS` builds; the record before it was the pre-repair
`adce6242`.

In source83.tsv, current hashes and byte counts include the wording revision
and the DBE-53 listing repair. The origin columns retain their historical input
identities. They do not assert that current source equals the original bytes.

## Display rows

Run `TECOS=/path/to/tecos node ted/test/rowos.mjs dist/TED.COM` with a
built Tecos checkout. The test counts calls to `TN_ROW` and checks cursor
position, editing room, saving and reopening after a power cycle. It runs
on the 80, 40 and 32-column VDP, the GLCD and the LCD. A sixth case
disables probing in a private copy of the image to exercise byte output.
The expected calls depend on the ABI version in the loaded ROM.
