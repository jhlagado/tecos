# TED

TED, the editor for Tecos on the TEC-1G: edit, build and run programs on the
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
only `.ASM`. It is Edit, and its keys are Edit's, with function keys for the cycle:

| Key | Does |
| --- | --- |
| F1 | Help on the status row: ten pages in turn, then none. Any other key clears it |
| F3 | Open another file. The prompt offers the previous file's name: Enter flips back to it at its place, or type another name |
| F5 | Run. A `.BAS` runs under `BAZ`, the interpreter. An `.ASM` builds if it needs to, then runs |
| F9 | Build, and come back to the error or the place |
| `^S` `^Q` | Save, quit |
| `^F` `^N` `^P` `^R` | Find, find next, find previous, replace. `^N` and `^P` go past the end or start to the other, and say `Wrapped` |
| `^L` | Go to a line by its number; past the end, the last |
| `^Y` | Delete the cursor's line |
| Enter | A new line with the indent of the line it splits |
| Tab, Shift-Tab | Two spaces; with a selection, indent or outdent its lines by two. Shift-Tab alone outdents the cursor's line |
| Fn+Up, Fn+Down | Page Up, Page Down: the view and the cursor move a screen less a row |
| Fn+Left, Fn+Right | Home, End: the line's start and end |
| Shift with a move key | Select, shown reversed. A plain move or ESC drops the selection; typing, Enter, Backspace and Delete replace it |
| `^C` `^X` `^V` | Copy, cut, paste, through `TED.CLP`, plain text on TED's load drive |

Cut removes the selection after TED has written and closed the clipboard.
A read or write failure during the copy rings the bell and keeps the selected
text. Paste reads one record at a time. If the first read fails, the selection
stays. If a later read fails, TED rings and keeps the text already pasted.

Each key that leaves TED saves the buffer first, then chains a line the CCP could take, by
Tecos's function 47. TED writes `RST 1` to `RST 5` at its start, as the running program's; the warm boot it ends
with sweeps them. `RST 6`, the debugger's, and `RST 7` are left alone. After a program or `BAZ` runs, TED waits for a key so its output can be
read. TED reads the keys as a terminal sends them: F1 and F3 as `ESC O P` and `ESC O R`, F5 and
F9 as `ESC [ 15 ~` and `ESC [ 20 ~`. On the TEC-1G's matrix keyboard they are Fn with the digit.
F5 and F9 follow Visual Studio's run and build, F1 is help as in most programs, and TBUG keeps
F6 to F8 for stepping, so F7 rings in TED. Other function keys ring and change nothing, and so
does `^T`, whose letters drove these commands before the function keys.

F5 skips the build when it is current: the buffer has no unsaved edits, the last build of the
same source was good, no source has been saved since, and `NAME.COM` is there. TED then runs the
program at once. CP/M keeps no file dates, so a source changed by another program is not noticed:
F9 always builds. F5 never runs a compiled `.BAS`; F9 compiles one with `BAZC`, and the program
then runs from the CCP.

A file ends at its first `^Z`, or at a run of `00h` that fills the rest of its last record, as a
file copied without a `^Z` is padded. A byte TED refuses stops TED with `EDIT error 03` and the
byte's line and column, as `EDIT error 03 L3 C5`. It refuses a control other than tab, LF and a CR
before LF, a byte from `7Fh` up, a `00h` with anything but `00h` after it to the file's end, and
padding before the last record. After a CR with no LF the place is the byte after the CR. Each
byte counts as one column, a tab too, unlike the status row's `C`.

The source's type picks the tools, from a table in TED:

| Type | F9 builds with | F5 runs |
| --- | --- | --- |
| `.ASM` | `TAS NAME.ASM` | `NAME`, after the build |
| `.BAS` | `BAZC NAME.BAS` | `BAZ NAME.BAS` |

Debugging is TBUG's, outside TED.

Any other type is plain text: the keys build the project's source if there is one, else they say
`No source`. Editing is the same for every type. The tools go on the drive TED was loaded from;
`BAZC` finds `BAZC.RTL` on the current drive, or else on that drive.

`TED.PRJ`, optional, plain text, in the drive and user area:

```
MAIN   GAME.ASM
ARGS   LEVEL1.DAT
```

`MAIN` is what F9 builds and F5 runs, with a drive if it is on another, and `ARGS` the tail F5
gives a built program. `ARGS` ends at a `;` comment, at a tab, at the line's end, or where Tecos's shell
would split TED's line: at a `!`, or at an `&` after a blank, so `ARGS X &Y` gives the tail ` X`.
An `&` inside a word, as in `/M:&HE000`, is kept. A name that would split the line, with a `!` in
it or an `&` straight after the tool's blank, as `&X.ASM`, is not chained. `MAIN` may be a `.BAS`;
one project is in one language. `MAIN` must be one of the table's types: any other, such as
`GAME.Z80`, gives `No source`, where TED before the table chained `TAS`. Any other key is an
error, shown with its line, `OUT` and `DEBUG` among them. `MAIN` is learned from the first good
build when the file lacks it, with a comment naming the tool.
`TED` keeps its place and the build's result in `TED.SES`; the build tool writes its diagnostic
to `TED.ERR`, as `NAME.EXT:line:col: text`, when a session is there, and TED opens that file
at that place. `BAZC`, the compiler (named `BAZA` before Baza `3f31488`), writes and deletes
`TED.ERR` as `TAS` does; under `BAZA` 1.0.0 a build reads as `build did not finish`.

TED keeps its document on the card: it reads the file in place and keeps
only the edits in RAM, so a file can be up to 65,535 bytes, past the RAM
the shell leaves. See [docs/document.md](docs/document.md).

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
   cases on Tecos, `ted/test/langos.mjs` its function keys and that `^T` is retired,
   for `.ASM`, `.BAS` and text, with stand-in `BAZC.COM` and `BAZ.COM`, and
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
