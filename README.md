# TED

TED, the editor for TEC-OS on the TEC-1G: edit, build and run programs on the
machine itself, from the CCP. It is Edit with a line argument, a project file
and keys that build, run and come back, for `.ASM` and `.BAS`.

The assembler, TAS, is in its own repository,
[jhlagado/tas](https://github.com/jhlagado/tas), and the TBG debugger in
[jhlagado/tbg](https://github.com/jhlagado/tbg). This repository was Thorium,
which held both; the name is retired.

## TED

```
A>TED [NAME.EXT [LINE]]
```

opens `NAME.EXT` at `LINE`, or with no name the project's file: the last build's error at its line
and column if it failed, else the file being worked on at its place, else `MAIN`, else the area's
only `.ASM`. It is Edit, and its keys are Edit's, with `^T` and a letter for the cycle: `B` builds
and comes back to the error or the place, `R` builds and runs the program and comes back after a
key, `O` opens another file and `F` flips back. Each is a line the CCP could take,
chained by TEC-OS's function 47.

**F5** builds and runs and **F7** builds, as `^T R` and `^T B` do: Visual Studio's keys, with F5
also QuickBASIC's and Visual Basic's run. TED reads them as a terminal sends them, `ESC [ 15 ~`
and `ESC [ 18 ~`; on the TEC-1G's matrix keyboard they are Fn 5 and Fn 7, once TEC-OS sends
those keys that way. Other function keys ring and change nothing. F5 skips the build when it is current: the buffer has no unsaved
edits, the last build of the same source was good, no source has been saved since, and
`NAME.COM` is there. TED then runs the program at once. CP/M keeps no file dates, so a source
changed by another program is not noticed: F7 always builds.

A file ends at its first `^Z`, or at a run of `00h` that fills the rest of its last record, as a
file copied without a `^Z` is padded. A byte TED refuses stops TED with `EDIT error 03` and the
byte's line and column, as `EDIT error 03 L3 C5`. It refuses a control other than tab, LF and a CR
before LF, a byte from `7Fh` up, a `00h` with anything but `00h` after it to the file's end, and
padding before the last record. After a CR with no LF the place is the byte after the CR. Each
byte counts as one column, a tab too, unlike the status row's `C`.

The source's type picks the tools, from a table in TED:

| Type | `^T B` and `^T R` build with |
| --- | --- |
| `.ASM` | `TAS NAME.ASM` |
| `.BAS` | `BAZA NAME.BAS` |

`^T D`, which chained the retired TDB, is gone; it rings as any other unsupported key does.
Debugging is TBG's, outside TED.

Any other type is plain text: the keys build the project's source if there is one, else they say
`No source`. Editing is the same for every type. The tools go on the drive TED was loaded from;
`BAZA` finds `BAZA.RTL` on the current drive, or else on that drive.

`TED.PRJ`, optional, plain text, in the drive and user area:

```
MAIN   GAME.ASM
ARGS   LEVEL1.DAT
```

`MAIN` is what `^T B` builds, with a drive if it is on another, and `ARGS` the tail `^T R` gives
the program. `ARGS` ends at a `;` comment, at a tab, at the line's end, or where TEC-OS's shell
would split TED's line: at a `!`, or at an `&` after a blank, so `ARGS X &Y` gives the tail ` X`.
An `&` inside a word, as in `/M:&HE000`, is kept. A name that would split the line, with a `!` in
it or an `&` straight after the tool's blank, as `&X.ASM`, is not chained. `MAIN` may be a `.BAS`;
one project is in one language. `MAIN` must be one of the table's types: any other, such as
`GAME.Z80`, gives `No source`, where TED before the table chained `TAS`. Any other key is an
error, shown with its line, `OUT` and `DEBUG` among them. `MAIN` is learned from the first good
build when the file lacks it, with a comment naming the tool.
`TED` keeps its place and the build's result in `TED.SES`; the build tool writes its diagnostic
to `TED.ERR`, as `NAME.EXT:line:col: text`, when a session is there, and TED opens that file
at that place. From Baza `ae6a00d`, `BAZA` writes and deletes `TED.ERR` as `TAS` does; under
`BAZA` 1.0.0 a build reads as `build did not finish`.

## TAS and TBG

TAS builds TED and is the `.ASM` tool on the card. It lives in
[jhlagado/tas](https://github.com/jhlagado/tas), with its language and its
`.TBG` symbol file format. This repository keeps a pinned copy,
`dist/TAS.COM`, and the host runner `tools/tas.mjs`, to build TED. TBG reads
the `.TBG` files TAS writes. TDB, the earlier console debugger, is retired.

## Build

The compact lowercase sources build the same TED bytes as before, apart from
the reviewed SAVE repair (Origo P2 `mainident01`), TED's language table (Origo
P3 KD-262) and later recorded changes. Historical results stay at their own
inputs.


Node 20 or later and git. `npm ci` installs the one dependency, the Z80 core
`@jhlagado/debug80-runtime`.

`TAS` builds TED: [dist/TAS.COM](dist/TAS.COM), pinned from
[jhlagado/tas](https://github.com/jhlagado/tas) as [build.json](build.json)
records, runs on the host under [tools/tas.mjs](tools/tas.mjs), a plain CP/M
BDOS served from a folder.

1. `tools/build-ted.sh` copies the 27 local source/include files in `ted/src/`
   into a fresh, retained private `build/ted-src.*` stage and builds `ted.asm`
   there. It produces `build/ted/TED.COM` and `build/ted/ted.sym` from `TAS`'s
   debug file ([tools/dbg-sym.mjs](tools/dbg-sym.mjs)). Frozen Edit at the
   [build.json](build.json) pin is derivation provenance; this build never resets,
   cleans or overlays an upstream Edit checkout. `TECOS_ABI` overrides only the
   staged copy. `ted/test/fixtures/` is Edit-derived and kept as the
   historical baseline. `ted/test/saveos.mjs` runs TED's SAVE
   cases on TEC-OS, `ted/test/langos.mjs` its build and run keys, and that `^T D` is gone,
   for `.ASM`, `.BAS` and text, with a stand-in `BAZA.COM`, and
   `ted/test/loados.mjs` where its loader ends a file and places a bad byte.
Each checks its COM against the SHA-256 in [build.json](build.json); `--record`
writes new figures after a change to the source. `npm run build` runs it.

## Layout

A reading guide explains TED's file order, call paths and label prefixes:
[docs/readted.md](docs/readted.md).

| Path | Holds |
| --- | --- |
| `ted/src/` | The editor: 27 local source/include files, root `ted.asm`, with frozen Edit derivation provenance. Owned tests are in `ted/test/` |
| `tools/` | The build |
| `dist/` | `TED.COM`, built here, and the pinned `TAS.COM` that builds it |
| `docs/` | TED's reading guide, the source style and design notes |
| `experimental/ted-paged/` | The disk-backed successor in progress |
| `upstream/` | Edit's clone, provenance only (not tracked); the build uses none |

Current CP/M source payload basenames are lowercase 8.3 on the host. Runtime CP/M
FCB/map keys and commands remain uppercase (for example `TED.PRJ`). The host demo
descriptor is `demo/project/thor.prj`. Static manifests in `tools/fmtdata/` resolve
relative to this clone; they need no Origo checkout or preview directory. See
[the current source style](docs/source-style.md) for declaration columns and the
separate legacy-checker scope.
