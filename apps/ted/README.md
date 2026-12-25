# TED

TED, the editor for Tecos on the TEC-1G: edit, build and run programs on the
machine itself, from the CCP. It is Edit with a line argument, a remembered
root file and keys that build it with `TAS`, run it and come back.

The assembler, TAS, is in [apps/tas](../tas/README.md).

## TED

```
A>TED [NAME.EXT [LINE]]
```

opens `NAME.EXT` at `LINE`, or with no name the session's file: the last build's error at its line
and column if it failed, else the file being worked on at its place, else the root, else the area's
only `.ASM`. It is Edit, and its keys are Edit's, with function keys for the cycle:

| Key | Does |
| --- | --- |
| F1 | Open the command screen. Up and Down scroll, Left and Right page, Esc or F1 returns to the edit |
| F3 | Open another file. The prompt offers the previous file's name: Enter flips back to it at its place, or type another name |
| F5 | Run: build the root, then run the program |
| F9 | Build the root, and come back to the error or the place |
| `^S` `^Q` | Save, quit |
| `^F` `^R` | Find, replace |
| Ctrl+Down, Ctrl+Up | The next and previous match of the last query. Each goes past the end or start to the other, and says `Wrapped`. They need a Tecos whose matrix keyboard sends `ESC [ 1 ; 5` for Ctrl with an arrow |
| `^L` | Go to a line by its number; past the end, the last |
| `^Y` | Delete the cursor's line |
| Enter | A new line with the indent of the line it splits |
| Tab, Shift-Tab | Two spaces; with a selection, indent or outdent its lines by two. Shift-Tab alone outdents the cursor's line |
| Fn+Up, Fn+Down | Page Up, Page Down: the view and the cursor move a screen less a row |
| Fn+Left, Fn+Right | Home, End: the line's start and end |
| Shift with a move key | Select, shown reversed. A plain move or ESC drops the selection; typing, Enter, Backspace and Delete replace it |
| `^C` `^X` `^V` | Copy, cut, paste, through `TED.CLP`, plain text on TED's load drive |

Ctrl+Q asks whether to save a changed buffer. Y saves and quits, N discards
and quits, and Esc stays. A failed or cancelled save leaves the buffer open.
The TEC-1G's matrix keyboard has no Delete key, so a forward delete there is
Right, then Backspace.

Cut removes the selection after TED has written and closed the clipboard.
A read or write failure during the copy rings the bell and keeps the selected
text. Paste reads one record at a time. If the first read fails, the selection
stays. If a later read fails, TED rings and keeps the text already pasted.

Build, Run and Open save the buffer before chaining through Tecos's function 47. TED writes `RST 1` to `RST 5` at its start, as the running program's; the warm boot it ends
with sweeps them. `RST 6`, the debugger's, and `RST 7` are left alone. After a program runs, TED waits for a key so its output can be
read. TED reads the keys as a terminal sends them: F1 as `ESC O P` or `ESC [ 11 ~` and F3 as `ESC O R`, F5 and
F9 as `ESC [ 15 ~` and `ESC [ 20 ~`. On the TEC-1G's matrix keyboard they are Fn with the digit.
F5 and F9 follow Visual Studio's run and build, F1 is help as in most programs, and TBUG keeps
F6 to F8 for stepping, so F7 rings in TED. Other function keys ring and change nothing, and so
does `^T`, whose letters drove these commands before the function keys.

F9 and F5 build the root, one source file that TED remembers in `TED.SES`. When the buffer is
the root and its file opens, the key builds at once. Otherwise the status row asks `Build:` for F9
or `Run:` for F5, before anything is saved, filled in with the root if its file opens, else with
the buffer's name if it is an `.ASM`, else with nothing. The first character typed replaces the
whole name, and Backspace or DEL edits it instead. Enter takes the name, a name with no type takes
`.ASM`, and a name of any other type shows `No source` and changes nothing. Esc saves, builds and
remembers nothing. The key then saves the buffer, asking `Save as:` for an unnamed one, and only
after a good save does the name become the root and `TAS` build it. The root is a name with no
drive. It is on the session's drive, the drive named with the file on TED's command line, and a
start with a name keeps it.

F5 always builds, then after a good build runs the program as `NAME`, with no tail, and TED comes
back after a key. After a failed build F5 runs nothing. An error opens its own file at its line
and column, whichever file was open, and a good build reopens the file being worked on at its
place.

A file ends at its first `^Z`, or at a run of `00h` that fills the rest of its last record, as a
file copied without a `^Z` is padded. A byte TED refuses stops TED with `EDIT error 03` and the
byte's line and column, as `EDIT error 03 L3 C5`. It refuses a control other than tab, LF and a CR
before LF, a byte from `7Fh` up, a `00h` with anything but `00h` after it to the file's end, and
padding before the last record. After a CR with no LF the place is the byte after the CR. Each
byte counts as one column, a tab too, unlike the status row's `C`.

The root's type picks the tool, from a table in TED with one row:

| Type | F9 builds with | F5 runs |
| --- | --- | --- |
| `.ASM` | `TAS NAME.ASM` | `NAME`, after the build |

Debugging is TBUG's, outside TED.

Any other type, `.BAS` among them, is plain text. Editing is the same for every type. The tool
goes on the drive TED was loaded from. A name that would split TED's chained line, with a `!` in
it or an `&` straight after the tool's blank, as `&X.ASM`, is not chained and shows `No source`.

`TED` keeps the root, its place and the build's result in `TED.SES`, one 128-byte record of
version 4 on the current drive. A record of another version reads as a fresh one, so the root
is asked for again. The build tool writes its diagnostic to `TED.ERR`, as `NAME.EXT:line:col:
text`, when a session is there, and TED opens that file at that place. A `TED.PRJ` from an
earlier TED is ignored.

TED keeps its document on the card: it reads the file in place and keeps
only the edits in RAM, so a file can be up to 65,535 bytes, past the RAM
the shell leaves. See [docs/document.md](docs/document.md).

On Tecos ABI 6.11 and later TED can write whole display rows, leaving
1,920 more bytes for edits than the same build using byte output.
ABI 6.12 adds direct cursor positioning. Earlier versions keep byte output.

## TAS and TBG

TAS builds TED and is the `.ASM` tool on the card. It is in
[apps/tas](../tas/README.md), with its language and its
`.TBG` symbol file format. This folder keeps the older TAS that TED builds with,
`dist/TAS.COM`, and the host runner `tools/tas.mjs`, to build TED. TBG reads
the `.TBG` files TAS writes. TDB, the earlier console debugger, is retired.

## Build

`npm run media` at the top of the repository builds TED from `src/` and puts
it on the starter card. The steps below build it here for work on TED. Run
them in this folder.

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

1. `tools/build-ted.sh` copies the 30 local source/include files in `src/`
   into a fresh, retained private `build/ted-src.*` stage and builds `ted.asm`
   there. It produces `build/ted/TED.COM` and `build/ted/ted.sym` from `TAS`'s
   debug file ([tools/dbg-sym.mjs](tools/dbg-sym.mjs)). Frozen Edit at the
   [build.json](build.json) pin is derivation provenance; this build never resets,
   cleans or overlays an upstream Edit checkout. `TECOS_ABI` overrides only the
   staged copy. `test/fixtures/` is Edit-derived and kept as the
   historical baseline. `test/saveos.mjs` runs TED's SAVE
   cases on Tecos, `test/langos.mjs` its function keys, the remembered root
   and that `^T` is retired, with a stand-in `TAS.COM` for one case, and
   `test/loados.mjs` where its loader ends a file and places a bad byte.
Each checks its COM against the SHA-256 in [build.json](build.json); `--record`
writes new figures after a change to the source. `npm run build` runs it.

## Layout

A reading guide explains TED's file order, call paths and label prefixes:
[docs/readted.md](docs/readted.md).

| Path | Holds |
| --- | --- |
| `src/` | The editor: 30 local source/include files, root `ted.asm`, with frozen Edit derivation provenance. Owned tests are in `test/` |
| `tools/` | The build |
| `dist/` | The pinned `TAS.COM` that builds TED, and `TED.COM` and `ted.sym` once built |
| `docs/` | TED's reading guide, the source style and design notes |
| `upstream/` | Edit's clone, provenance only (not tracked); the build uses none |

Current CP/M source payload basenames are lowercase 8.3 on the host. Runtime CP/M
FCB/map keys and commands remain uppercase (for example `TED.SES`). The host demo
descriptor is `demo/project/thor.prj`. Static manifests in `tools/fmtdata/` resolve
relative to this clone; they need no Origo checkout or preview directory. See
[the current source style](docs/source-style.md) for declaration columns and the
separate legacy-checker scope.
