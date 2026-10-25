# Design brief: Thorium, assembly tools for TEC-OS

Proposed 26 October 2026 and revised three times the same day. Nothing
described here is built. Thorium is the code name.

Two earlier designs integrated an editor, the assembler and a debugger: the
first resident in one program, the second as chained programs sharing a
workspace in memory. Review closed the first by estimate (about 41 KB
resident, leaving about 4 KB to work in), and the second traded a usable
document against Atom's symbols for very little gain. Both are dropped.
Decided 2026-10-26: Thorium is a set of ordinary CP/M programs run from the
CCP, with no integration between them beyond the files they share.

## Objective

Assemble, run and debug Z80 programs on the TEC-1G under TEC-OS, from the
command line, with no desktop involved:

```
A>EDIT HELLO.ASM
A>THORIUM HELLO
HELLO.ASM:12:9: undefined symbol BUFER
A>EDIT HELLO.ASM 12
A>THORIUM HELLO
HELLO.COM written
A>TDB HELLO
```

Three programs:

| Program | What it is |
| --- | --- |
| `EDIT.COM` | Edit, as it is, with one addition: open at a line |
| `THORIUM.COM` | Atom's CP/M assembler, whole, with a writer for debug files |
| `TDB.COM` | A debugger that loads a `.COM` and its debug files and shows a listing rebuilt from the bytes |

The study's objective is a debugger worth using, built from a compact debug
file, with every program it debugs keeping most of the TPA, and with Atom's
output unchanged.

## Why this shape

- **Each program has the whole TPA.** Atom keeps its 1,422 symbols and 344
  pending references at TEC-OS's BDOS. Edit keeps its 33,184-byte document.
  Nothing has to share memory with anything else except the debugger and
  the program it debugs, which is the one pairing that cannot be avoided.
- **Nothing is cut from Atom.** Every directive, every output, the spool and
  replay, and the publication by rename that keeps the old output when a
  build fails, all stay.
- **The CCP is the shell.** TEC-OS's CCP has no SUBMIT, so each step is a
  typed command. That is the whole integration.
- **What it costs.** Each step loads a program from the card, and saving and
  assembling write to it. In the Debug80 TEC-1G model a 512-byte block read
  takes about 330,000 T-states (82 ms), and TEC-OS writes a whole block for
  every 128-byte record. Loading `THORIUM.COM` takes about 3.7 seconds.
- **Atom's own time dominates.** Stock `ATOM.COM` in TEC-OS's test machine
  (measured during review, 2026-10-26):

  | Source | Bytes | Model time |
  | --- | ---: | ---: |
  | 2 lines | 15 | 7.3 s |
  | 300 lines, no comments | 5,766 | 17.0 s |
  | 300 lines with comments | 13,872 | 20.4 s |
  | 600 lines with comments | 27,615 | 34.5 s |

  Reading the source is at most 2.3 seconds of that; assembly itself is
  about 8–10 seconds per 300 lines (estimated from the differences), and
  the fixed cost of a run, the 2-line case, is 7.3 seconds. A faster disk
  cannot bring a 300-line build under 10 seconds. Atom's CPU time is the
  lever, and that is where Thorium uses Origo's method on Atom: stage T5
  profiles Atom by routine and regenerates its hottest routines as holes,
  with Atom's own routines as incumbents and the whole corpus as the
  oracle.

## `THORIUM.COM`

Atom's `cpm22` build with one addition: it writes the debug files described
below as it assembles, when asked. Every part of Atom's language, output and
behaviour is otherwise unchanged:

```
A>THORIUM HELLO                     HELLO.COM, HELLO.DBG, HELLO.DBC
A>THORIUM HELLO HELLO.COM           HELLO.COM only
A>THORIUM HELLO HELLO.HEX HELLO.SYM as Atom
```

With no output names, `THORIUM` writes the `.COM` and the debug files.
Given output names, it behaves exactly as `ATOM` does, and writes the debug
files only when a name with type `.DBG` is among them. Whether the writer
lands in Atom itself, making `THORIUM.COM` simply Atom's build with debug
output on by default, is open decision TH-4.

Its size is `ATOM.COM`'s 22,680 bytes plus the writer. Atom's image has
1,128 bytes of headroom below its fixed workspace at `5E00h`; a writer
larger than that moves the workspace up and takes the excess from the
symbol arenas, as do the writer's buffers. H1 limits the loss.

## The debug files

The debugger never needs the source. It shows the disassembly with labels,
symbolic operands and comments put back, which reads like the source and is
always true to the bytes in memory, patched or self-modifying code
included.

### `NAME.DBG`

1. **Header.** Signature, format version, part counts and offsets, and the
   image's load address, length and checksum, so that a stale debug file is
   refused.
2. **Symbols.** Atom's 8-byte symbol record (three RADIX-40 words with flags
   in byte 5, and the value) for every defined symbol, with a
   label-or-equate bit, or a 9th byte if no bit is spare. Atom drops private
   labels at each new global label; the writer emits them at that moment,
   so they cost no arena. Globals are emitted at the end, as `.SYM` is. A
   private label's owner is the global emitted after its group. Atom does no
   sorting; the debugger sorts the records by value when it loads them.
3. **Region map.** One entry per region, start address and kind: code,
   bytes, words, text. Atom knows the kind from the statement that emitted
   the bytes. Atom has no directive that separates load and run addresses,
   so the map needs none.
4. **Operand hints.** One entry for each operand whose value came from a
   symbol, in address order: a one-byte address delta from the previous
   hint (`FFh` escapes to an absolute address), a flags byte and a two-byte
   symbol index, with a two-byte addend when the flags say so. The flags
   name the operand (8-bit immediate, 16-bit immediate or address, index
   displacement, relative target) and its form: symbol, symbol plus addend,
   character literal, binary, decimal. A plain literal's form costs two
   bytes. Expressions that are not a symbol plus a constant get no hint and
   show as values. A symbol's record exists from its first use, before it
   has a value, so a hint can name it in one pass.

   A hint is needed only where rule 5 below would print something other
   than the source. The writer omits a hint when it can show, at the moment
   it encodes the operand, that rule 5 gives the same text: the symbol is a
   label already defined and the first label with its value. Forward
   references and equates always get a hint. Even so, hints are estimated
   at well over the image's own size: about six symbolic operands in a
   27-byte routine, at two to six bytes each.

**What is resident.** The debugger loads the header, the symbols and the
region map, because it looks symbols up by value from anywhere. Hints are
in address order and are needed only for the lines being listed, so they
stay on disk: the hint part begins with a sparse index of one address per
128-byte record, and a 20-line listing reads one or two records of hints.

### `NAME.DBC`

Every comment, keyed by the address of the instruction it belongs to:
line-end comments on that instruction, full-line comments before the
instruction that follows them. It begins with a sparse index of one address
per 128-byte record, so that the debugger finds a line's comments with at
most two record reads. It is never loaded whole.

### Rebuilding rules

The contract between the writer, the host-side reference rebuilder and the
debugger. Fixed at T2 and versioned with the format.

1. The region map decides code or data. Data prints as `DB`, `DW` or quoted
   `DB` text, at most 16 items a line.
2. A label prints at the start of the line whose address equals its value.
   Equates never print as labels.
3. A private label prints as `.name` inside its owner's scope and as
   `Owner.name` elsewhere.
4. An operand with a hint prints as its hint says.
5. An operand without a hint: a jump, call, `JR` or `DJNZ` target equal to a
   label's value prints as that label; any other 16-bit value equal to a
   label's value prints as that label; everything else prints in hex in
   Atom's `$` form.
6. Two symbols with one value: the hint decides; without a hint, a label
   wins over an equate, and among labels the first in Atom's order wins.
7. For reassembly, the rebuilder emits an `EQU` line for every equate a hint
   names, and an `ORG` at each discontinuity.
8. One debug file and one image give one text.

### The oracles

- **Bytes.** Rebuild every corpus program from its image and debug file,
  assemble the text with desktop Atom, and compare the bytes.
- **Text.** For every operand, compare the rebuilt operand text with the
  source's: symbol names exactly, plain literals by value. The byte check
  cannot see a wrong symbol with the right value, or a literal printed as a
  label because a label happens to share its value; this one can.
- **Exhaustive.** Every encoding Atom accepts, every prefix combination,
  every displacement and immediate boundary, disassembled and reassembled,
  and every successor set (below) checked against an independent host
  implementation.

## `TDB.COM`, the debugger

```
A>TDB HELLO
```

loads `HELLO.COM` at `0100h` and `HELLO.DBG`, and stops at `0100h`. A
command tail after the program's name becomes the program's own command
tail and default FCBs, as the CCP would build them.

### Placement

`TDB.COM` loads at `0100h` like any program, moves its body to the top of
the TPA below the BDOS using a relocation bitmap of one bit per byte (built
on the desktop by assembling the body at two page origins and comparing),
and lowers the word at `0006h` to its own base, where a filter passes every
call on to `B406h` except function 0. ZSID works the same way. Its debug
arena sits between its body and the program's memory, sized at load
(default 4,096 bytes). Symbols and regions are kept there when they fit and
paged from `NAME.DBG` through a sorted index when they do not; hints and
comments are always read from disk for the lines being listed. Atom's own
symbols will not fit, so paging is required.

### Exits

| Exit | Path | Result |
| --- | --- | --- |
| `RET` from the program | A return address `TDB` pushed | Back to the `TDB` prompt |
| `JP 0` | The RAM BIOS table's WBOOT entry, pointed at `TDB` while the program runs | Back to the prompt |
| BDOS function 0 | The filter at the lowered `0006h` | Back to the prompt |
| `^C`, a BDOS disk error | The ROM warm boot, which rebuilds page zero, `0006h` and the RAM BIOS table and enters the CCP | The CCP; the debug session is lost |
| `Q` | `TDB` restores `0006h`, the RAM BIOS table and `0066h`, then warm boots | The CCP |

Losing a debug session to `^C` costs nothing but retyping `TDB HELLO`. A
TEC-OS warm-boot hook would close the gap (open decision TH-6).

### Breakpoints

A breakpoint is a one-byte `RST` patched over the first byte of an
instruction. The default vector is `RST 30h`, configurable among
`08h`–`30h`; `00h` and `38h` are never used. Breakpoint bytes are present
only while the program runs, and every stop restores the original bytes
first. Breakpoints are refused everywhere outside the program's memory:
ROM from `C000h`, page zero, `0005h`, TEC-OS's RAM from `B400h`, and
`TDB` itself.

### Stepping

The Z80 has no trace facility. A step decodes the instruction at PC, finds
every address control can reach next, places temporary breakpoints there
and runs:

| Instruction class | Successors |
| --- | --- |
| Sequential | PC + length |
| `JP nn`, `JR e` | The target |
| `JP cc`, `JR cc`, `DJNZ`, `CALL cc` | The target and PC + length |
| `CALL nn`, `RST n` | The target; step over uses PC + length |
| `RET`, `RETI`, `RETN` | The word at SP |
| `RET cc` | The word at SP and PC + length |
| `JP (HL)`, `JP (IX)`, `JP (IY)` | The register's value |
| `HALT` | None: stop and report |

A successor outside the program's memory is never patched: a `CALL` or `JP`
there, including `CALL 5` and a tail jump to `0005h`, is stepped over by
breaking at the return address on the stack. A successor equal to PC, as in
`DJNZ $` or `JR $`, cannot carry a breakpoint while that instruction runs,
so `TDB` executes that one instruction itself. A step of `RST n` on the
breakpoint vector is reported, not taken.

### State

The handler switches to `TDB`'s stack at once. It saves AF, BC, DE, HL, IX,
IY, SP, the alternate set, I and IFF2 (read through `LD A,I`); R is
reported as unreliable. A breakpoint costs the program two bytes of its own
stack.

### Break key

The keypad NMI could stop a runaway program, but `0066h` is the second
character of the default FCB's type, and patching it breaks any program
that opens a file named on its command line. A one-byte `RST` at `0066h`
costs that one character, and the handler can tell an NMI from a breakpoint
by the return address `0067h`. Whether to install it by default is open
decision TH-1.

### Commands

The interface is line-oriented and shares the console with the program, so
it works on the serial terminal, at 32 columns and on the GLCD.

| Command | Action |
| --- | --- |
| `G [addr] [,bp…]` | Run from PC or addr, with temporary breakpoints |
| `T [n]` | Step n instructions, into calls |
| `U [n]` | Step n instructions, over calls |
| `B [addr]`, `B -addr`, `B` | Set, clear, list breakpoints |
| `L [addr] [,n]` | Rebuilt listing |
| `D [addr] [,n]` | Memory dump with ASCII |
| `S addr` | Substitute memory |
| `X [reg=value]` | Show or set registers |
| `F name`, `F addr` | Look up a symbol either way |
| `R` | Reload the program and its debug file, keeping breakpoints by label |
| `Q` | Leave |

Addresses accept symbols, `Owner.private` names, `$hex` and decimal, and
`+`/`-` one constant. A stop:

```
PC=0100  AF=0044 BC=0000 DE=0000 HL=0000 IX=0000 IY=0000 SP=83FE  Z  DI
Main:   LD   HL,Buffer        ; start of line buffer
.loop:  LD   A,(HL)
        CP   'A'
        JR   C,.done
        LD   (IX+NAME_LEN),A
        INC  HL
        DJNZ .loop
>
```

### Size (projected, measured at T3)

| Part | Bytes |
| --- | ---: |
| Disassembler, every form Atom accepts, `CB`/`ED`/`DD`/`FD`/`DDCB`/`FDCB` | 2,500–3,500 |
| Successor decoder and stepping | 500–1,000 |
| Rebuilding: labels, hints, regions | 400–700 |
| Commands, views, address reader | 1,500–2,500 |
| Debug-file access, paging, sorting | 600–1,000 |
| **Total** | **5,500–8,700** |

The disassembler and the successor decoder share one decoding table.

## Edit

One addition, in Edit's own repository: an optional line number after the
file name, `EDIT HELLO.ASM 12`, opening with the cursor on that line. Edit
today rejects any argument after the name. Nothing else in Edit changes.

It is not free. `EDIT.COM` must end below its fixed workspace at `2000h`,
and 7,924 of its 7,936 bytes there are used, so the argument needs Edit's
workspace moved. How is Edit's decision, in Edit's repository.

## Gates

Each gate's figures are provisional until T0 has measured the baseline; T0
may move a figure once, with the reason recorded, and never afterwards to
rescue a result. A row closes the study when its close column is reached.

| | Hypothesis | Gate | Close |
| --- | --- | --- | --- |
| H1 | The writer leaves Atom's output exactly as it was | Every output format byte for byte the same as desktop Atom on the whole corpus, with debug files on and off; `THORIUM.COM` at most 1,536 bytes larger than `ATOM.COM`; symbol capacity at TEC-OS's BDOS at least 1,350 | Any output difference that cannot be fixed |
| H2 | The resident part of a debug file is compact, and the file loses nothing that matters | Symbols and regions at most 9 bytes a symbol plus 3 a region, on every corpus program; the byte and text oracles pass on every corpus program; hint bytes against image bytes reported, not gated | Either oracle fails after T2's second round |
| H3 | The debugger is small | At most 8,192 bytes resident, bitmap excluded | Above 10,240 |
| H4 | The program keeps most of the TPA | At least 32,768 bytes from `0100h` with `TDB` and its default arena loaded | Below 28,672 |
| H5 | Listings are quick enough to read | 20 rebuilt lines, with their hints and comments read from disk, in at most 1.5 seconds with the symbols resident and 4 seconds with them paged, in the Debug80 TEC-1G model at 4 MHz | Above 4 and 10 seconds |
| H6 | Every exit is handled | Every exit in the debugger suite reaches the `TDB` prompt or, for `^C` and disk errors, a working CCP | Any exit that hangs or leaves TEC-OS damaged |
| H7 | Atom's hot routines can be made faster without changing its output | T5's landings cut the model time of the 300-line build with comments by at least 20 percent, with H1 holding on every landing | No landing after two rounds |

H3 and H4 carry the study. If either closes, Thorium closes. H7 closes only
T5.

## Fixed constraints

### The machine

- TEC-1G, 4 MHz Z80, TEC-OS classic profile. ROM at `C000h–FFFFh`,
  including the BDOS and the CCP.
- Classic TPA `0100h–B405h`, 45,830 bytes. The BDOS entry is `B406h`. The
  RAM BIOS jump table is at `B500h`, and `JP 0` goes through it. TEC-OS's
  resident workspace is `B400h–BFFFh`.
- BDOS function 0, `^C` and BDOS disk errors go to the ROM warm boot, not
  through the RAM BIOS table.
- Page zero: `0038h` holds `EI; RETI`; interrupts stay disabled under
  `IM 1`. `0040h–004Fh` is TEC-OS fixed state. `0066h`, the NMI vector, is
  inside the default FCB at `005Ch`, and warm boot rewrites it. A keypad
  press raises an NMI.
- Consoles: 80 × 24 PICO9918, 40- and 32-column modes, the GLCD, and a
  serial ANSI terminal. `FF09h` holds a pointer to the console size.
- Everything has run only in the Debug80 TEC-1G model. SD timing on the
  physical board is unmeasured; this study's times are model times.

### The pins

Every pin is recorded at T0 by commit, artifact and SHA-256:

| Component | Pin | Role |
| --- | --- | --- |
| Atom | atom `505cee1` | The base of `THORIUM.COM`; the reassembly oracle on Node |
| Edit | edit `8414b18a`, with `EDIT.COM` rebuilt and hashed (the checked-out binary is a gitignored 0.2.0-dev build by an older Atom) | The editor |
| TEC-OS | tec-os `7029f57`, its ROM built by the npm `atom-z80` 0.3.7 it names | The operating system |
| The TEC-1G model | `debug80-runtime` 0.2.0, as tec-os's `package.json` names | The machine the gates are measured on |
| cpm-recipes | its commit at T0 | Small corpus programs |

### Atom as it stands

`ATOM.COM` is 22,680 bytes and needs a TPA of at least 30,660 (BDOS at
`78C4h` or higher). At TEC-OS's BDOS it has room for 1,422 symbols and 344
pending references. Its census (`proofs/cpm22-census.json`) gives a native
core of 15,612 bytes, an adapter of 4,614 and a spool of 2,454. Atom drops
private labels at each new global label and writes `.SYM` with globals
only, at the end.

## The corpus

Pinned at T0, before any stage it gates:

- Atom's own source (69 parts);
- Edit's source;
- the TEC-OS ROM, built as its own build builds it: two assemblies, at
  `C000h` and `FF00h`, with its host definitions;
- the programs in cpm-recipes;
- the debugger suite: one program for each successor class including
  `DJNZ $`; BDOS calls and tail jumps to `0005h`; each exit in the Exits
  table; a program that enables interrupts; one that modifies its own code;
  one with its stack two bytes from full; one that uses `RST 30h`; one that
  opens a file named on its command line; one that ignores `0006h`.

Programs too large to assemble on the machine are assembled for the oracles
on the desktop and recorded as such.

## How Origo runs it

Thorium is a study of its own. It shares Origo's method and nothing else:
no pin, incumbent, corpus program or schedule of any other study. Its parts
are of two kinds:

- **Holes, run by the loop.** The disassembler's decoding table, the
  successor decoder, the relocator and the rebuilder, each with an
  exhaustive oracle and a second implementation to probe against: desktop
  Atom for encodings, and a host-side reference for decoding and
  successors. And at T5, Atom's hottest routines, with Atom's own bodies as
  the incumbents in the differential set and the corpus's output identity
  as the system gate.
- **Engineering under gates.** The debug-file writer in Atom, the
  debugger's commands and paging, and Edit's line argument. These are built
  and measured against the gates, with contracts for every file format and
  interface, but they have no incumbent to regenerate against.

It needs a **TEC-OS binding**: a driver that runs the pinned Debug80 TEC-1G
model with the pinned ROM and card image, measures T-states per command and
per disk access, and is shown to fail on a known-bad case before it gates
anything. Origo's present harness, a forgiving BDOS at `E406h`, cannot
measure H4, H5 or H6.

**Its Atom and Edit work happens in its own clones.** The shared checkouts
under `~/projects` are never changed by the study, because other work pins
them. Changes are offered to Atom's and Edit's repositories as commits only
after their gates. When the study starts is open decision TH-7.

## Stages

| Stage | Work | Exit |
| --- | --- | --- |
| T0 | The binding and its failing case; the pins, hashed; the census; the corpus and the debugger suite, pinned; load, save and assembly times in the model; Atom's profile by routine | Baseline report; gate figures confirmed or moved once |
| T1 | `THORIUM.COM`: the debug-file writer in a clone of Atom; the format drafted | H1 |
| T2 | The format fixed; the host-side rebuilder; the oracles | H2 |
| T3 | `TDB.COM`, with its decoding table, successor decoder and relocator as holes | H3, H4, H5, H6; the suite passes |
| T4 | Edit's line argument, in a clone of Edit | Edit's own tests pass; opens at the line on the corpus files |
| T5 | Atom's speed: profile `THORIUM.COM` by routine on the corpus in the model; regenerate the hottest routines as holes, Atom's bodies as incumbents | H7 |

T0 includes the profile, so T5's holes are chosen by measurement. T4 and T5
are independent of T1–T3 and can run at any point after T0. T2 can begin as
soon as T1 drafts the format. The debugger is the result after T3; T5 is
what makes the cycle shorter.

Each stage ends with a report in Origo's form: what was measured, against
which pin, the gate, the result and the decision.

## Ways this fails

- **Paging is too slow.** A listing needs a symbol lookup for every
  operand. At 82 ms a block, a paged lookup per operand makes 20 lines take
  seconds. The sorted index and a small cache are the defence, and H5
  measures it.
- **The writer costs Atom symbols.** Its buffers come out of the arenas. H1
  limits the loss.
- **Programs that assume their memory.** A program that ignores `0006h`
  overwrites `TDB`. ZSID had the same limit.
- **Stepping is slow.** Each step patches and restores up to two bytes and
  crosses the handler twice.
- **The cycle is slow.** A 300-line build takes about 20 seconds in the
  model, most of it Atom's own work. T5 is the only part of the study that
  can shorten it, and H7 may show that Atom's time is spread too evenly for
  a few routines to matter.

## Out of scope

- Any integration of the three programs: a shared menu, a resident
  workspace, chaining, error-to-line without typing the line.
- Macros on the machine. ATOMPP runs only on the desktop.
- Native `.TNX` programs.
- Source-level debugging by line tables; the rebuilt listing replaces it.
- A full-screen debugger view.
- Making Atom smaller.
- The physical board, until TEC-OS itself has run on one.

## Open decisions

- **TH-1.** Whether `TDB` installs the keypad NMI break by default.
- **TH-2.** The default restart vector, and how a program declares its own
  use of one.
- **TH-3.** The debugger's name and the debug files' types. The assembler is
  `THORIUM.COM`, decided 2026-10-26.
- **TH-4.** Whether the debug-file writer lands in Atom itself.
- **TH-5.** TEC-OS's disk speed: a faster SD read path, and a write path
  that honours the CP/M write type instead of writing each record through.
  These are separate TEC-OS changes. They shorten every program load and
  save, but not Atom's own assembly time, which T5 addresses. No gate rests
  on them.
- **TH-6.** A TEC-OS warm-boot hook that returns to a resident program
  instead of the CCP, so that `^C` does not end a debug session.
- **TH-7.** When the study starts.
