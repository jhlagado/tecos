# Reading the TDB source

TDB runs a program under a debugger from the CP/M command line. Its source has
two entry paths: a loader that places the debugger in memory and a resident
body that loads the program, handles commands and restores control after a stop.
Understanding that boundary makes the register-saving code easier to follow.

## Program shape

The maintained assembly is in [tdb/src](../tdb/src/). The root
[tdb.asm](../tdb/src/tdb.asm) gives the body's include order.
[file.asm](../tdb/src/file.asm) and [list.asm](../tdb/src/list.asm) are short
include roots for their numbered parts. Those numbered files continue the same
subsystem rather than defining independent programs.

The loader starts as a COM at `0100h`. It relocates the body towards the top of
the available program area and reserves a debug arena below it. The program
being debugged starts at `0100h` below that arena. The body uses the arena for
debug-file indexes, cached records and temporary symbol data. Its own variables
follow the body and are cleared by the loader.

## Recommended reading order

1. [loader.asm](../tdb/src/loader.asm), then
   [reloc.asm](../tdb/src/reloc.asm). Follow the option scan, body placement and
   transfer into the body. `TRELOC` copies the body and adds a page difference
   only to bytes marked by the relocation bitmap. The loader also patches the
   selected breakpoint vector and arena size.
2. [main.asm](../tdb/src/main.asm), with [data.asm](../tdb/src/data.asm) beside it.
   `tdbBody` receives the arena base in HL, saves the original vectors and sets
   up the debugger's BDOS filter. `tdbOnce` loads the program and reaches
   `cmdLoop`. `cmdTab` maps command letters to routines. The initial entry code
   is later reused as the command-line buffer, so `tdbOnce` is a storage boundary
   as well as a code label. `cmdQ` restores the saved state before warm boot.
3. [cmds.asm](../tdb/src/cmds.asm), [expr.asm](../tdb/src/expr.asm) and
   [con.asm](../tdb/src/con.asm). These connect user commands to the rest of the
   program. `showStop` displays registers and a listing at PC. Argument routines
   accept addresses and symbols. Console routines use the real BDOS and provide
   the listing window's video-output path. Command handlers also live in
   `main.asm`, `run.asm` and `list1.asm`, so use `cmdTab` to find each one.
4. [run.asm](../tdb/src/run.asm). Follow `cmdGo` to `goNow`, then the return paths
   through `tdbBrk`, `tdbRet` and `tdbBoot`. The saved register image describes
   the debugged program while TDB itself is running. Going installs active
   breakpoints and the warm-boot handler. Stopping saves the registers, removes
   those breakpoints and restores the warm-boot entry. `stopTo` determines
   whether the stop returns to the command display or the stepper.
5. [decode.asm](../tdb/src/decode.asm), then
   [succ.asm](../tdb/src/succ.asm). `TDECODE` converts instruction bytes into a
   17-byte record. `TSUCC` combines that record with the saved register image to
   produce possible next addresses and a step-over address. Return to `cmdT`
   and `cmdU` in `run.asm` to follow how those addresses become temporary
   breakpoints. The decoder is also used by the listing code.
6. [file1.asm](../tdb/src/file1.asm), [file2.asm](../tdb/src/file2.asm) and
   [file3.asm](../tdb/src/file3.asm). `ldAll` loads the COM and establishes its
   initial page-zero state. `dfLoad` checks the debug file against the image.
   `dfScan` builds indexes in the arena. `rdRec` and `cRec` provide record reads,
   while `sByte`, `sSave`, `sRest` and `sSeek` maintain a position in the debug
   stream. A cache refill can invalidate a saved byte pointer, so the generation
   fields are part of that interface.
7. [syms.asm](../tdb/src/syms.asm). Read `gFind`, `gBelow` and `scopeOf` before
   `scGet` and the name-packing routines. This establishes global lookup and
   private scope before expressions such as `Owner.private`. `bpNames` and
   `bpPlace` connect symbol lookup to reloading a program with its breakpoints.
8. [list1.asm](../tdb/src/list1.asm), [list2.asm](../tdb/src/list2.asm) and
   [oper.asm](../tdb/src/oper.asm). Start at `cmdL`, then follow `listN` to
   `lsLine`. The listing combines memory bytes, region kinds, labels, operand
   hints and source comments. `stCode` uses `TDECODE`, while `opPrint` formats an
   operand using names or numeric values. Source-part checks in `oper.asm`
   determine whether a recorded source comment can be displayed.

[data.asm](../tdb/src/data.asm) is the reference throughout this route. Its
register image, arena pointers, cache state and listing cursors connect calls
that would otherwise appear unrelated. The interface descriptions in
[tdb.md](tdb.md) supplement the code, especially the decoder and successor records.

## Symbols, labels and private owners

A symbol is a named value. A label is a symbol marked as a label in its debug
record. An `EQU` value is not automatically a code location merely because its
number falls inside the image. In `syms.asm`, `isLabel` tests bit `10h` in the
record's flags byte. Private and alias flags occupy separate bits.

`gBelow` searches backwards for the greatest global **label** at or below an
address. `scopeOf` uses that label's value as the private scope's owner.
`scGet` loads the matching private group when it fits in the available scratch
space. This distinction explains why an arbitrary global constant must not
be treated as the owner of nearby private symbols. The symbol record and stream
formats are described in [format-1.md](format-1.md).

The current `dfLoad` compares the signature with `dbgSig`, defined as `TDBG`
followed by version `1` in `file1.asm`. The current TAS format2 writer and its
host global-symbol decoder are separate code. Their existence does not make
this TDB reader accept version2.

## Name families

These meanings come from the routines and workspace definitions. They describe
local families, not a rule for expanding every abbreviated identifier.

| Family and examples | Context |
| --- | --- |
| `tdbBody`, `tdbFilt`, `tdbBrk` | Body entry, BDOS filter and debugger stop paths |
| `cmdLoop`, `cmdGo`, `cmdL` | Command dispatch and handlers |
| `ldStart`, `ldArena` | Loader entry and loader data in `loader.asm` |
| `ldAll` | Program loading in `file1.asm`, distinct from the loader's entry |
| `dfLoad`, `dfScan`, `hdOrg` | Debug-file loading, scanning and retained header fields |
| `gFind`, `gPtr`, `gIndex` | Global-symbol lookup and its index |
| `scGet`, `scVal`, `scBase` | The currently held private scope and its records |
| `sByte`, `sRec`, `sOff` | Debug-stream byte access and record position |
| `lsLine`, `lsAt`, `lsNext` | Listing construction and its address cursors |
| `rgStep`, `rgTab` | Region kinds that distinguish code and data |
| `hFind`, `hClr`, `hWant` | Operand hints used while rebuilding a statement |
| `opPrint`, `opKind` | Operand presentation and formatting state |
| `bpWalk`, `bpTab`, `actList` | Permanent breakpoint handling and active patched addresses |
| `rPC`, `rSP`, `rImg` | The debugged program's saved registers |
| `wnPut`, `wnRows`, `wnBuf` | Listing-window output and its buffer |

A single letter is not enough to infer a meaning. `cRec` reads a cached record,
whereas `cText` reads a source comment. `M_` entries in `decode.asm` are mnemonic
numbers, `O_` entries are decoder operand codes and `K_` entries in `oper.asm`
are formatting flags. Their tables give the exact meanings and values.

## Generated build inputs

[tools/build-tdb.mjs](../tools/build-tdb.mjs) copies maintained sources into
a stage under `build/tdb` for each origin and writes `bodyorg.asm` for it. It
assembles each with `TAS`, compares the assemblies at different pages, builds
the relocation bitmap and writes `sizes.asm`, `body.bin`, `bitmap.bin` and
`patches.bin`. It appends `reloc.asm` to the staged loader, whose `INCBIN`
lines `tools/tas.mjs --incbin` takes as `DB` lines.

Those five files belong to the build stage. They are not maintained files in
`tdb/src`, and a bare source-include check needs a mapping to the actual generated
stage. An isolated build has its own `build/tdb` beneath that snapshot's root.
The `vPat` markers identify vector operands for the build and loader to patch.
`aPat1` and `aPat2` mark arena-related operands. They are addresses of patchable
instruction fields, not extra entry routines.

This guide describes the source relationships. Build results and qualification
records establish which artifacts and interfaces have actually been checked.
