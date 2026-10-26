# Thorium

Assembly tools for TEC-OS on the TEC-1G: assemble, run and debug Z80
programs on the machine itself, from the CCP.

| Program | What it is |
| --- | --- |
| `TAS.COM` | Atom's CP/M assembler, whole, with a writer for debug files |
| `TDB.COM` | A debugger that loads a `.COM` and its debug file and lists the program rebuilt from its bytes |

## TAS

`TAS NAME` assembles `NAME.ASM` as Atom does and also writes `NAME.DBG`:
the program's regions, symbols, operand hints and pointers to its source
comments. [docs/format.md](docs/format.md) is the file's format.

## TDB

```
A>TDB NAME [tail]
```

loads `NAME.COM` at `0100h` and `NAME.DBG`, gives the program `tail` as its
command tail and default FCBs, and stops at `0100h`.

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

Node 20 or later, git, and two clones beside the build:

1. `upstream/atom`: Atom at the commit [build.json](build.json) names, with
   [patches/atom-tas.patch](patches/atom-tas.patch) applied, and its
   dependencies installed (`npm ci` in the clone).
2. `tools/prepare-atom.sh` extracts desktop Atom at that commit into
   `build/atom-pinned`.
3. `tools/build-tas.sh` builds `build/tas/TAS.COM`; `node
   tools/build-tdb.mjs` builds `build/tdb/TDB.COM`.

The artifacts' SHA-256 are in [build.json](build.json).

Atom comes from the clone only, at the one commit: its sources, patched,
are `TAS`, and its desktop assembler, extracted unpatched, builds `TAS.COM`
and `TDB.COM`. Nothing comes from npm; the published `atom-z80` 0.3.7
cannot assemble `TAS`'s source within its execution budget.

## Layout

| Path | Holds |
| --- | --- |
| `tdb/` | The debugger's source |
| `patches/` | The change to Atom that makes `TAS` |
| `tools/` | The build |
| `docs/` | The debug-file format and how `TDB` is built |
| `upstream/` | The clones the build uses (not tracked) |
