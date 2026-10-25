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

## Open decisions settled by default (2026-10-26)

These were open in the brief. Each is settled here so that the work can go
on, and can be revisited.

- **TH-1.** `TDB` does not install the keypad NMI break by default. A command
  installs it for the session.
- **TH-2.** The default restart vector is `RST 30h`. A `TDB` option chooses
  another of `08h`–`30h`.
- **TH-3.** The debugger is `TDB.COM`. The debug files are `NAME.DBG` and
  `NAME.DBC`.
- **TH-4.** The writer stays in Thorium's clone of Atom. Offering it to Atom's
  repository is a later decision.
- **TH-5, TH-6.** TEC-OS changes are not made by this project. The disk speed
  and the warm-boot hook are reported as findings for TEC-OS.
- **TH-7.** The study starts now.

## Working rules

- Atom and Edit are changed only in Thorium's own clones under `upstream/`.
  The shared checkouts in `~/projects` are read only, and are never reset,
  moved or committed to.
- No change is offered to another repository, and nothing is pushed or
  published, without a decision recorded here first.
- Every stage ends with a report in `docs/reports/` and its evidence in
  `evidence/<stage>/`.
