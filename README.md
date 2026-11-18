# Thorium

Assembly tools for TEC-OS on the TEC-1G: assemble, run and debug Z80
programs on the machine itself, from the CCP.

| Program | What it is |
| --- | --- |
| `TAS.COM` | A one-pass Z80 assembler, with a writer for debug files |
| `TDB.COM` | A debugger that loads a `.COM` and its debug file and lists the program rebuilt from its bytes |
| `TED.COM` | Edit with a line argument, a project file and keys that build, run and come back, for `.ASM` and `.BAS` |

## TED

```
A>TED [NAME.EXT [LINE]]
```

opens `NAME.EXT` at `LINE`, or with no name the project's file: the last build's error at its line
and column if it failed, else the file being worked on at its place, else `MAIN`, else the area's
only `.ASM`. It is Edit, and its keys are Edit's, with `^T` and a letter for the cycle: `B` builds
and comes back to the error or the place, `R` builds and runs the program and comes back after a
key, `D` debugs, `O` opens another file and `F` flips back. Each is a line the CCP could take,
chained by TEC-OS's function 47.

A file ends at its first `^Z`, or at a run of `00h` that fills the rest of its last record, as a
file copied without a `^Z` is padded. A byte TED refuses stops TED with `EDIT error 03` and the
byte's line and column, as `EDIT error 03 L3 C5`. It refuses a control other than tab, LF and a CR
before LF, a byte from `7Fh` up, a `00h` with anything but `00h` after it to the file's end, and
padding before the last record. After a CR with no LF the place is the byte after the CR. Each
byte counts as one column, a tab too, unlike the status row's `C`.

The source's type picks the tools, from a table in TED:

| Type | `^T B` and `^T R` build with | `^T D` |
| --- | --- | --- |
| `.ASM` | `TAS NAME.ASM` | `TDB NAME` |
| `.BAS` | `BAZA NAME.BAS` | `No debugger`, nothing chained |

Any other type is plain text: the keys build the project's source if there is one, else they say
`No source`. Editing is the same for every type. The tools go on the drive TED was loaded from;
`BAZA` finds `BAZA.RTL` on the current drive, or else on that drive.

`THOR.PRJ`, optional, plain text, in the drive and user area:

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
`TED` keeps its place and the build's result in `THOR.SES`; the build tool writes its diagnostic
to `THOR.ERR`, as `NAME.EXT:line:col: text`, when a session is there, and TED opens that file
at that place. From Baza `ae6a00d`, `BAZA` writes and deletes `THOR.ERR` as `TAS` does; under
`BAZA` 1.0.0 a build reads as `build did not finish`.

## TAS

While assembling, TAS turns `|`, `/`, `-` and `\\` on the console, once
per eight source records (1 KiB), starting at the first record. It clears
the mark before completion or a diagnostic. No mark enters `THOR.ERR`
or the generated files. See [the review and validation](docs/tas-review.md).

```
A>TAS NAME [OUT.TYP]
```

assembles `NAME.ASM` to `NAME.COM`, or to `OUT.TYP`: a type of `SVC` makes a
TEC-OS driver, `HEX` writes Intel HEX with logical addresses and reserved gaps,
and other types make flat images, except `DBG` and types starting with `$`, which are refused.
`NAME.DBG` goes on the source's drive under the source's name, in the format of
[docs/format.md](docs/format.md). `TAS` is a one-pass assembler of about
10K with the image in memory, for the documented Z80 instructions; its language
is [docs/language.md](docs/language.md). A failed build
normally keeps earlier outputs and leaves no work file. Its known limits are in
[docs/language.md](docs/language.md): with `THOR.SES` present, a failure replaces
an output named `THOR.ERR`; a read-only work file stops the build at the BDOS and
can leave `NAME.$$D`; and a full disk or directory can lose the error record.

- **Limits:** names of 8 characters, 9 include levels,
  images to the top of memory, 65,279 bytes from `0100h`, with old records on disk
  once the arena fills, and about 2,750 symbols alone on the full TPA.
- **Refused:** `IN A,n`, `OUT n,A`, `LD BC,DE` and undocumented
  instructions, `INCBIN`, `%DEFINE`, `%LINE` and a backward `ORG`.
  `%INCLUDE` is taken at any line start and `%IF` with any known expression and an
  optional `==`.
- **Several statements on a line:** `ld a,1 \ inc b \ ret`, a backslash between
  each two; a line's code is at most 128 characters. [demo/chain](demo/chain/)
  is an example.
- **A driver's width:** a root file of a few `EQU`s and an `%INCLUDE` of the driver,
  one for each build, stands in for a command-line definition.
- **`DEPS`:** a label after the image; what follows it, whole 9-byte entries, is
  the driver's dependency list.

[docs/language.md](docs/language.md) has all of it.

## TDB

```
A>TDB NAME [tail]
```

loads `NAME.COM` at `0100h` and `NAME.DBG`, gives the program `tail` as its
command tail and default FCBs, and stops at `0100h`. `TDB` reads format 1 and
refuses the format 2 that `TAS` now writes, until its own move to format 2.

| Command | Action |
| --- | --- |
| `G [addr] [,bp...]` | Run from PC or addr, with temporary breakpoints |
| `T [n]`, `U [n]` | Step n instructions, into or over calls |
| `B addr`, `B -addr`, `B` | Set, clear, list breakpoints |
| `L [addr] [,n]` | The rebuilt listing, with labels, operand names and source comments |
| `D [addr] [,n]` | Memory in hex and ASCII |
| `S addr` | Substitute memory |
| `X [rr=value]` | Show the registers, or set a pair |
| `F name`, `F addr` | A symbol's value, or the symbols with a value |
| `R` | Reload the program and its debug file, keeping breakpoints by label |
| `Q` | Leave, restoring page zero and the BIOS table |

Addresses are names, `.private` and `Owner.private`, `$hex` or decimal, and
one `+` or `-` constant. Before the name, `/Vnn` takes `RST nnh` (one of
`08h`-`30h`) as the breakpoint vector in place of `30h`, and `/Ahhhh` sizes
the debug arena below `TDB` (default `1000h`). [docs/tdb.md](docs/tdb.md)
is how `TDB` is built.

## Build

The compact lowercase sources build the same TAS bytes as before, and the
same TED and TDB bytes apart from the reviewed SAVE and DBE-53 repairs (Origo
P2 `mainident01`) and TED's language table (Origo P3 KD-262). Historical
results stay at their own inputs.


Node 20 or later and git. `npm ci` installs the one dependency, the Z80 core
`@jhlagado/debug80-runtime`.

`TAS` builds `TAS`, `TED` and `TDB`: [dist/TAS.COM](dist/TAS.COM), the committed
build, runs on the host under [tools/tas.mjs](tools/tas.mjs), a plain CP/M BDOS
served from a folder.

1. `tools/build-tas.sh` builds `build/tas/TAS.COM` from `tas/src` and checks the
   fixed point: the new `TAS.COM`, run on a small CP/M, assembles its own source to
   its own bytes. It copies the result to `dist/TAS.COM`.
2. `tools/build-ted.sh` copies the 27 local source/include files in `ted/src/`
   into a fresh, retained private `build/ted-src.*` stage and builds `ted.asm`
   there. It produces `build/ted/TED.COM` and `build/ted/ted.sym` from `TAS`'s
   debug file ([tools/dbg-sym.mjs](tools/dbg-sym.mjs)). Frozen Edit at the
   [build.json](build.json) pin is derivation provenance; this build never resets,
   cleans or overlays an upstream Edit checkout. `TECOS_ABI` overrides only the
   staged copy. `ted/test/fixtures/` is Edit-derived and kept as the
   historical baseline. `ted/test/saveos.mjs` runs TED's SAVE
   cases on TEC-OS, `ted/test/langos.mjs` its build, run and debug keys
   for `.ASM`, `.BAS` and text, with a stand-in `BAZA.COM`, and
   `ted/test/loados.mjs` where its loader ends a file and places a bad byte.
3. `node tools/build-tdb.mjs` builds `build/tdb/TDB.COM`: the body at two pages,
   the relocation bitmap between them, and the loader, as
   [docs/tdb.md](docs/tdb.md) describes.

Each checks its COM against the SHA-256 in [build.json](build.json); `--record`
writes new figures after a change to the source. `npm run build` runs steps 1
and 3.

## Layout

Separate reading guides explain the file order, call paths and label prefixes
for [TAS](docs/readtas.md), [TED](docs/readted.md) and [TDB](docs/readtdb.md).

| Path | Holds |
| --- | --- |
| `tas/src/` | The assembler's source; `tas.asm` is the root |
| `tdb/src/` | The debugger's source |
| `ted/src/` | The editor: 27 local source/include files, root `ted.asm`, with frozen Edit derivation provenance. Owned tests are in `ted/test/` |
| `tools/` | The build |
| `docs/` | The language, the debug-file format, the source style and how `TDB` is built |
| `upstream/` | Edit's clone, provenance only (not tracked); the build uses none |

Current CP/M source payload basenames are lowercase 8.3 on the host. Runtime CP/M
FCB/map keys and commands remain uppercase (for example `THOR.PRJ`). The host demo
descriptor is `demo/project/thor.prj`. Static manifests in `tools/fmtdata/` resolve
relative to this clone; they need no Origo checkout or preview directory. See
[the current source style](docs/source-style.md) for declaration columns and the
separate legacy-checker scope. Missing generated TDB inputs remain unresolved
until their reviewed build produces them; they are not replaced with placeholders.
