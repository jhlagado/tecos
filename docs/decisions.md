# Decisions and amendments to the brief

The brief is [brief.md](brief.md), its fourth version of 26 October 2026.
Where this file and the brief differ, this file wins. Each entry gives its date
and the reason.

## Amendments from the review of the fourth version (2026-10-26)

A1. **Hints only where the default rules misprint.** The writer emits an
operand hint only where rebuilding rules 5 and 6 would print something other
than the source: 8-bit immediates, index displacements, symbol plus addend,
equates, literal forms, and a label and an equate sharing one value. Jump and
call targets equal to a label get no hint. Reason: Atom's own source has
5,209 symbolic operands in a 22,680-byte image, about 92 percent of the image
at four bytes a hint, against H2's 20 percent.

A2. **The writer sorts, the debugger does not.** At the end of the pass,
before the replay, the writer sorts the global records in place in Atom's
arena (an in-place heap sort) and writes them in value order. Private records
are written per scope as Atom drops them. The debugger searches the two runs
without sorting them. Reason: a symbol part larger than the debugger's arena
cannot be sorted on the machine without an external sort through TEC-OS's
write-through writes.

A3. **Sparse indexes for every searched part.** The symbol, region and hint
parts each carry a sparse index of one key per 512-byte block, as `NAME.DBC`
does per record. The debugger keeps the indexes resident and caches whole
512-byte blocks in its arena, reading them itself, because TEC-OS deblocks
through one 512-byte buffer. A by-name lookup may scan; its time is
measured and reported under H5.

A4. **One tagged stream.** `NAME.DBG` is one stream of tagged records
(symbol, private-group owner, region, hint, index), written in the order the
pass produces them, with the header written at the end or written again as
record 0 at the end. It needs one buffer and no copying.

A5. **Symbol indexes.** A hint names a global by its slot in Atom's global
interval, which is stable from the symbol's first use, and a private by the
number of privates written before its scope plus its slot. A flag bit tells
the two spaces apart. Each private group carries an explicit reference to
its owner.

A6. **The writer finishes before the replay.** Atom's replay window covers
the symbol arenas (at `B406h`, from 24,448 for 21,120 bytes), so the globals
are written and the debug files closed before the replay begins. The debug
files are published through the same work-file-and-rename path as the
`.COM`, so a failed build keeps the previous ones.

A7. **H1 counts arena bytes.** Writer code beyond the 1,128 bytes of headroom
below `$5E00` moves Atom's fixed map and is charged to the arenas, as are the
writer's buffers. The symbol capacity of at least 1,350 at TEC-OS's BDOS is the
binding limit. The census is rerun on the core, since the writer's hooks
are inside it.

A8. **The debugger's `0006h`.** `TDB` lowers `0006h` to the base of its
arena, not of its body, with the BDOS filter or a jump to it at that base.

A9. **Rebuilt text must reassemble.** For reassembly, rule 5 uses only labels
in scope at the operand's address, and prints hex otherwise. `Owner.name` is
debugger input and listing output only, never reassembly text.

A10. **Hints in any order.** Hints follow the pass, not the address. An `ORG`
that goes backwards uses the absolute escape, and the hint index is sorted at
the end.

A11. **`Q` restores everything `TDB` changed**, the restart vector's bytes
included.

A12. **Explicit outputs.** Naming `.DBG` among the outputs writes both debug
files; naming `.DBC` alone is refused.

A13. **Comments are not copied** (2026-10-26). `NAME.DBC` holds pointers
(address to source part, offset and length), and `TDB` reads the comment text
from the `.ASM` files. The header records each part's size and checksum, so a
changed source is detected. Reason: a copy in `NAME.DBC` is about 0.6 times
the source, written through at about 1.5 KB/s, so roughly 5 seconds more per
300-line build.

A14. **A two-level index for large `NAME.DBC` and hint parts** (2026-10-26).
A resident top level holds one key per 512-byte block of the on-disk index,
so a listing window costs at most one index block plus its data blocks.

A15. **H5 is measured on the PICO9918 80 × 24 console and on the GLCD, with
console output included** (2026-10-26). On the serial console at 4,800 baud,
20 lines of about 50 characters take about 2.3 seconds of transmission, so
serial is reported, not gated.

A16. **T5 needs an Atom hole driver of its own** (2026-10-26): Atom's
`;@ROUTINE` contracts extended with regions and budgets, cases recorded from
the incumbent's own calls on the corpus and replayed, and a driver shown to
fail on a mutated body before it scores. It also needs at least two
generators, labelled A and B. The system gate is output identity on the
corpus plus Atom's own test suite and a corpus of rejected sources, with
diagnostics identical.

A17. **H7's figure is set after T0's profile, not before** (2026-10-26). Its
baseline is `TAS` with debug files on, and the profile separates CPU, BDOS
and disk time per routine. Time in the BDOS or the disk path, or in a
structure such as the linear symbol scan, is out of reach of local
regeneration: it is modelled first and reported, not gated. A regenerated
body that grows pays Origo's byte price, and H1's symbol capacity of at least
1,350 still binds.

A18. **H2's size clause is a format statement** (2026-10-26). It holds by the
format's definition, so it is recorded as a statement of the format. H2's
hypothesis rests on the two oracles.

## Open decisions settled by default (2026-10-26)

These were open in the brief. Each is settled here so that the work can go
on, and can be revisited.

- **TH-1.** `TDB` does not install the keypad NMI break by default. A command
  installs it for the session.
- **TH-2.** The default restart vector is `RST 30h`. A `TDB` option chooses
  another of `08h`–`30h`.
- **TH-3.** The debug files are `NAME.DBG` and `NAME.DBC`. The tools are
  `TED.COM` (Edit's build with the line argument), `TAS.COM` (the assembler,
  formerly `THORIUM.COM`) and `TDB.COM`, decided 2026-10-26.
- **TH-4.** The writer stays in Thorium's clone of Atom. Offering it to Atom's
  repository is a later decision.
- **TH-5, TH-6.** TEC-OS changes are not made by this project. The disk speed
  and the warm-boot hook are reported as findings for TEC-OS.
- **TH-7.** The study starts now.

## Decisions at T0 (2026-10-26)

- **The corpus grows.** Decided 2026-10-26: besides the brief's programs, the
  corpus holds TEC-OS's eleven CP/M test programs and Atom's CP/M example, and
  two derived programs, `edit83` and `tecos83`: Edit's and TEC-OS's sources
  with every part renamed to a CP/M name and the host definitions written as
  `%DEFINE` lines. Reason: cpm-recipes has two sources, 236 and 2,361 bytes,
  and Atom on the machine cannot read part names such as `editor-buffer.asm`.
  Each derived program assembles on the desktop to its parent's outputs
  exactly, and Edit's assembles on the machine, which gives H1 two large
  workloads there.
- **How outputs are compared.** Decided 2026-10-26: COM, BIN and SYM outputs
  from the machine match desktop Atom's byte for byte up to the desktop
  length, with less than one 128-byte record of padding after it. Desktop
  Atom writes HEX with LF line ends and no `^Z`, and CP/M Atom with CR LF and
  `^Z` padding, so a machine HEX is compared up to its first `^Z` with CR LF
  read as LF. H1 also compares `TAS.COM`'s outputs with stock `ATOM.COM`'s on
  the machine, byte for byte with nothing normalised.
- **H5 on the GLCD is reported, not gated.** Decided 2026-10-26, T0's one
  move of a gate figure. TEC-OS's GLCD console takes about 110,000 T-states a
  character: one GLCD screen, 8 lines of 21 characters, takes 4.96 seconds of
  console output alone, above H5's 4-second close bound before `TDB` does any
  work. On the GLCD, H5 is measured for one screen and reported, with and
  without console output. On the PICO9918 80 × 24 the gate is unchanged:
  20 lines of 51 characters take 0.98 seconds of output, which leaves
  0.52 seconds of the 1.5 for `TDB`'s reads and decoding. The GLCD's speed is
  reported as a finding for TEC-OS.

## Decisions after T0 (2026-10-26)

- **H7 is on Atom's CPU time.** Decided 2026-10-26, settling A17: T5's
  landings cut Atom's own CPU T-states, TEC-OS and SD time excluded, by at
  least 15 percent, summed over the corpus builds that assemble on the
  machine. Every landing passes H1, and the byte price applies to bodies that
  grow. T5 closes if no landing comes after two rounds. The whole-build
  percentage is reported beside it, ungated. Reason: 15 percent is about
  where Origo's local regeneration has landed before (9.5 to 15.4 percent of
  compile CPU), and the disk, 62 percent of the build at T0, belongs to
  TEC-OS.
- **The symbol scan is a structural experiment, not a hole.** Decided
  2026-10-26: `syFind`'s 25 percent of Atom's CPU comes from a linear scan.
  A different structure, a hash or a sorted index over the arena, is
  modelled first with its capacity cost under H1, and built only if the
  model clears. The tokenizer and the other hot routines are T5's holes.
- **Hints name a symbol by value and name hash.** Decided 2026-10-26,
  replacing A5's index scheme. A hint gives the operand's kind and form, a
  16-bit hash of the symbol's packed name and, when flagged, an addend. The
  symbol's value is recovered from the image bytes, less the addend, and the
  symbol is the one with that value and hash. Hints live in `NAME.DBC` beside
  the comment pointers, under one index. Reason: A2's in-place sort loses the
  global slots A5's indexes name, and a slot map would cost 10 bytes a
  symbol against H2's 9. Two rules go with it:
  - When no symbol matches the value and hash, as when a program has
    modified its own operand at run time, `TDB` prints the value in hex.
    That is correct, not an error, and the debugger suite has such a case.
  - Two symbols with the same value and hash are refused. A reader finds
    them in the runs of equal values among the sorted symbols, whose hashes
    it computes from the names (amended at T1, below: the writer records
    none), and the rebuilder and `TDB` print an operand whose hint names a
    collision as its value in hex, never as either name. The text oracle
    counts these. The
    4-byte index fallback proposed with this decision cannot be built: a
    hint is written during the pass, before the collision can be seen, and
    after A2's sort no position identifies the symbol the hint meant without
    the slot map this decision avoids. A collision on any corpus program
    counts against H2 at T2; if one appears, T2's second round tries a
    24-bit hash rather than accepting the hex output.

## Decisions at T1 (2026-10-26)

`TAS.COM` must stay within 1,536 bytes of `ATOM.COM` and keep 1,350 symbols
at TEC-OS's BDOS. The writer as first drafted, with two files and the full
format, came to 2,657 bytes. These decisions bring it to 1,503 bytes with
1,352 symbols; [docs/format.md](format.md) is the draft they define.

- **One file.** Decided 2026-10-26: `TAS` writes `NAME.DBG` only. Its stream
  holds regions, hints, comment pointers and private groups in pass order,
  then the sorted globals, then the header. There is no `NAME.DBC`. Reason:
  a second stream costs a 169-byte FCB and buffer from the arenas and about
  100 bytes of code, and the hints and comments a listing needs then sit in
  the same blocks as its regions. This replaces TH-3's second file, A12's
  rule (a `.DBC` name is refused as any unknown output type is) and the
  `NAME.DBC` of A13 and of the hint decision after T0.
- **The header is the last record** (A4's second option), and the globals
  start on a record boundary, so that no offset is limited to 64 KB: Atom's
  own source gives 106,240 bytes.
- **Readers build the indexes.** Decided 2026-10-26: the sparse indexes of
  A3 and A14 are built by `TDB` from its one pass over the file at load, not
  written. Collisions likewise. Reason: the code they cost the writer.
- **A private group's owner is inferred**, as the global label with the
  greatest value not above the group's lowest, replacing A5's explicit
  reference. Reason: 18 bytes of writer.
- **Comment pointers carry no length, and changed sources are found by the
  pointer itself.** Decided 2026-10-26: a comment pointer gives part and
  offset; the text runs to the line end, and a reader shows it only when the
  byte at the offset is `;`. This replaces A13's part sizes and checksums,
  which would need a per-part sum on every source byte. The header keeps the
  image's sum.
- **Hints have three forms**: a name, a name plus or minus a constant, and a
  16-bit literal. Character, decimal and binary literals print in hex: the
  text oracle compares literals by value, so the forms were cosmetic.
- **A reservation is not a region.** A `DS` without a fill emits no bytes,
  and its zeros belong to the region before them.
- **`TAS`'s command tail.** One name writes the COM and `NAME.DBG`. With
  output names, a third name of type `DBG` names the debug file in place of
  a symbol file; a symbol file and a debug file cannot both be asked for.
- **`cpWork` moves from `5E00h` to `6000h`**, the next page boundary above
  the image, which now ends at `5F77h`. With the writer's 233 bytes of
  state the arenas lose 745 bytes, within T0's 770.

## Decisions after T1 (2026-10-26)

- **H1's reference where stock Atom differs.** Decided 2026-10-26: where stock
  `ATOM.COM` on the machine already differs from desktop Atom, as with the
  ROM's HEX written from `0100h` and rejections for want of capacity, H1's
  reference is stock `ATOM.COM` on the same machine, and the difference is
  recorded as Atom's own. Under that reading the ROM's rejection at line
  1698 instead of 1822 is a capacity loss, not an output fault.
- **Pending references are a known loss.** `TAS` has 327 pending references
  at TEC-OS's BDOS to `ATOM`'s 344, which the gate did not protect: a
  program needing 328 to 344 builds with `ATOM` and fails with `TAS`.
  Decided 2026-10-26: no landing, T5's included, may reduce symbol or
  pending-reference capacity further. Symbols stand at 1,352 against 1,350
  and the code at 1,531 against 1,536, so T5's bodies must be no larger than
  the ones they replace.
- **Part lengths for staleness.** Decided 2026-10-26: as each source file is
  assembled to its end the writer records its length, and a reader refuses
  comments from a part whose file length differs, beside the `;` check. An
  edit that keeps a file's length exactly is not seen. 28 bytes; `TAS` is
  1,531 bytes larger than `ATOM`.
- **Measured at T3**: `TDB`'s load time now that it builds the indexes, and
  the build time with debug output on.

## Decisions at T2 (2026-10-26)

- **The format is fixed** as version 1 with its rebuilding rules, in
  [format.md](format.md). A change to either is a new version.
- **A label is an alias when any global label already has its value**, as
  well as when the label declared just before it has. Decided 2026-10-26,
  after the TEC-OS ROM declared `BDOSROM` and `SETBANK` at one address with
  an `ORG` and RAM labels between them. The scan costs `TAS` time on large
  programs while a debug file is written.
- **The debug file is named after the output**: `NAME.DBG` beside
  `NAME.COM`, `NAME.BIN` or `NAME.HEX`. A third name of type `DBG` only asks
  for it. This replaces the T1 decision that it names the file.
- **The header's region, hint and comment counts are dropped**; the reader
  counts them. Words 9 to 11 are reserved.
- **Rule 6** rests on the alias bit: among labels with one value and no
  hint, a label that is not an alias prints first.

## Decisions at T3 (2026-10-26)

- **The hole driver assembles candidates at `A000h`.** At `4000h` the
  driver's own cases at that address overwrote a candidate's first four
  bytes. Every candidate was scored again at `A000h`, the control and the
  mutants with it. The prober leaves out case addresses whose bytes would
  overlap the runner's stack and halt sentinel at `FFC0h`-`FFF7h`.
- **The smallest passing candidate lands**: `TDECODE` A (797 bytes),
  `TSUCC` A (116) and `TRELOC` A (31), as they came, the four unused bytes
  at the head of `TDECODE` A included. The first round's figures replace the
  guessed budgets in [tdb.md](tdb.md).
- **Every file record goes through the arena's cache**: the stream, the
  header and the source parts. The cache is four 128-byte records at the
  arena's top; a part's records are numbered from `8000h` with the part in
  bits 14 to 9. There are no record buffers among the variables.
- **The listing's cursors go forward.** The regions are taken in the
  stream's order and the stream is read from the block before the address
  listed, so a program whose `ORG` goes backwards loses the region kinds,
  hints and comments its listing passes over. No corpus program does this.
- **Past the image's end the listing decodes code**, as it does with no
  debug file.
- **A byte field's hint is looked for among the globals with values
  `00xx` and `FFxx`**, the byte and the byte as a negative, less the
  addend, and among the scope's privates by the low byte. Only the privates
  of the scope in force are read, so a private named outside its scope
  prints as its value. The listing matches the host rebuilder's in listing
  mode on every corpus program with a COM ([parity.json](../evidence/t3/parity.json)).
- **A comment shows** when its part's file is the recorded length up to its
  first `^Z` and the byte at its offset is `;`. The check is made once per
  part and kept in the part's length entry: tag 3 unchecked, 4 good, 5 bad.
  Comments at an address inside a data line print after the line.
- **`X rr=value` sets register pairs only**: `AF BC DE HL IX IY SP PC`.
- **`B` lists each breakpoint as a listing line**, with its labels.
- **`TDB /Vnn` and `TDB /Ahhhh`** choose the breakpoint vector (TH-2) and
  size the arena. The loader does both, by patching the body's vector bytes
  and arena words before entering it, so neither costs resident bytes.
- **The program's DMA address** is kept by the filter from each BDOS
  function 26 and set again before each run, because `TDB`'s own reads move
  it. It starts at `0080h`, as the CCP leaves it.
- **TH-1 is not built.** A command to install the keypad NMI break does not
  fit in H3's budget beside the rest; it stays open.
- **A step of a repeating block instruction runs it to its end.** `TSUCC`'s
  contract says so, after the emulator anchor found `LDIR` and its kind back
  at their own address after one execution.
- **The hole cases carry what the contract leaves free**: a random
  alternate set, random values in the registers a body may use, the
  record, output and image at an offset of their own, and IY checked as
  preserved by `TDECODE`. Each was a gap the first mutants survived through.
- **The stacks**: 80 bytes for the commands, of which 42 were used across
  every command and the suite, and 16 for the breakpoint handler.

## Working rules

- Atom and Edit are changed only in Thorium's own clones under `upstream/`.
  The shared checkouts in `~/projects` are read only, and are never reset,
  moved or committed to.
- No change is offered to another repository, and nothing is pushed or
  published, without a decision recorded here first.
- Every stage ends with a report in `docs/reports/` and its evidence in
  `evidence/<stage>/`.
