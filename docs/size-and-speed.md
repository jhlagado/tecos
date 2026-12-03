# Where generated code stands, and where it could go

Measured on `CAVERNS.BAS`, 424 lines and 890 statements, compiled by
`BAZC.COM` at `5868d28`: 38,502 logical bytes, against the 39,735 it took
before range analysis. Written in Z80 by hand, the same game would be
about 20 KB, most of it text. This account says where the other 18 KB
goes and what could take it back, in bytes and in time.

## Bytes

| Part | Bytes | Share |
| --- | ---: | ---: |
| Literal text, in `DATA`, `PRINT` and `THEN PRINT` | 16,519 | 43% |
| Runtime modules and templates | 8,752 | 23% |
| Source records, one per statement | 3,159 | 8% |
| `DATA`'s own structure | 3,206 | 8% |
| The rest of the code | 6,866 | 18% |

The account comes from a trace of the compiler's pass 2: every byte is
charged to the statement that emitted it. A hand-written game would keep
the 16.5 KB of text and need perhaps 3 to 4 KB of logic and 1.5 KB of
output, input and comparison routines.

**Source records.** Every statement begins with `RST 1` and the line
word, or `RST 2`, the line word and the statement number: 3 or 4 bytes,
and a call that stores them in the context for `?... ERROR IN`, `ERL` and
`RESUME`. `OK%=TR%` is 10 bytes, 4 of them its record.

**`DATA`.** Each `DATA` statement sits in the code stream: a record, a
`JP` over it, a link word, its line word, an item count and a type and
length per item, about 24 bytes a statement around its text.

**Runtime.** In Caverns: number formatting 1,044 bytes, the f32 core,
loader, compare, logic and floor about 1,270, strings 914, `FOR` 847,
arrays 678, `INPUT` 599, the 16-bit conversions 512, integer values in
the expression path 489, `RND` 389, `DATA` 353, and the console, transfer
and control templates about 1,390. Much of the numeric part serves the
general expression path and `PRINT` of integers.

**The rest.** The code itself is already close to hand-written for
integer work: `OK%=TR%` is `LD HL,(TR)` and `LD (OK),HL`; `IF VB%=21 THEN
200` is a load, `LD DE,21`, `OR A`, `SBC HL,DE`, `JP NZ,next` and `JP 200`.
The large statements are the string ones: each `IF CM$=" help " THEN`
is about 90 bytes through the slots.

## Time

A scripted session of 14 commands takes 3.07M cycles a command, 0.77 s
at 4 MHz.

| Where | Share |
| --- | ---: |
| The OS, printing about 173 characters a command at about 10,000 cycles each | 57% |
| 16-bit conversions | 10% |
| Console, transfer and control templates | 10% |
| `FOR` module | 7% |
| Strings | 5% |
| The application's own code | 4.5% |
| f32 core, loader and floor | 4% |

Compiled code can only speed the 43% outside the OS. Within it one place
dominates: the command parser, lines 1560 to 1650, which for each of 50
words scans the command with `FOR SI%=1 TO LEN(CM$)-LEN(WD$)+1` and `IF
MID$(CM$,SI%,LEN(WD$))=WD$`. That makes a new string for every position
tried, and the `FOR` with a computed limit takes the frame module and
the conversions. 9,171 source records ran, 655 a command.

## What would make a difference

Ranked by what it would take from Caverns. Bytes are estimates from the
counts above.

1. **`DATA` out of the code.** One table after the code, no record and
   no `JP` per statement, one length byte per string and numbers stored
   once. About 1.5 to 2 KB. `READ` walks the table as it walks the chain
   now. Low risk.
2. **Source records only where a statement can fail.** The record moves
   to just before the first code in a statement that can raise an error,
   which the emitter knows as it emits it, so both passes agree; a
   statement that cannot fail, such as most integer assignments, `GOTO`,
   `PRINT` of a literal and an `IF` whose comparison has no check, has
   none. `RESUME`, which restarts the statement, then needs the
   statement's start some other way, from a small table. About 1.5 KB
   and most of the 655 calls a command. A table from code address to
   line, consulted only when an error is raised, would take all 3.2 KB,
   at the cost of finding the program's return address in the error
   trap.
3. **Strings in place.** A comparison with a literal, `CM$=" help "`, as
   a call with the variable and the literal inline: about 1 KB over 14
   statements. `MID$(A$,I,N)=B$` compared in place, with no new string:
   the parser loop that is the program's largest consumer of time. Step
   4 of [general-path.md](general-path.md).
4. **Integer `FOR` inline.** A loop over an integer variable whose
   `NEXT` closes it in the same structure: the start stored, the limit
   kept in a cell, `NEXT` as an add, a compare and a jump, about 40
   cycles where the frame module takes several hundred. Loops the
   compiler cannot prove simple keep their frames. When none remain, the
   847-byte module goes.
5. **`GOSUB` and `RETURN` as `CALL` and `RET`.** 54 `GOSUB`s and 88
   `RETURN`s, 6 and 4 bytes each now, would be 3 and 1. This needs
   frames for loops gone first (4), a check on stack depth for OUT OF
   MEMORY, and a way to keep RETURN WITHOUT GOSUB an error. About 450
   bytes and a frame push and pop per call.
6. **Runtime that follows the general path out.** As the slot path
   retires, an integer-only program needs no f32 core, no slot loader and
   no word module, and printing an integer needs a small decimal routine,
   not the 1,044-byte formatter. Caverns uses f32 only for `RND`. About 2
   to 3 KB.
7. **Text packing.** The 16.5 KB of text is English with many repeated
   words. A dictionary of common words, a byte each, would save a quarter
   to a third, 4 to 5 KB, unpacked a word at a time as it prints, which
   costs little beside 10,000 cycles a character.
8. **Small code-generation gains.** `IF ... THEN line` as one `JP cc` to
   the line, not `JP NZ` past a `JP`; a byte compare when a literal fits a
   byte; shared tails. A few hundred bytes.

Together 1 to 6 would bring Caverns from 38.5 KB to about 29 to 31 KB,
and 7 to about 25 KB. For time, 2 to 5 take most of the 43% outside the
OS; the OS's printing, 10,000 cycles a character, is Tecos's console
driver and is where the larger gain for this program lies.

# BOUNCE

`examples/BOUNCE.BAS`, 164 statements, is 15,673 logical bytes: 8,104 of
application, of which only 96 are text, and 7,566 of runtime. Its large
statements:

| Statements | Count | Bytes |
| --- | ---: | ---: |
| `CALL` with register arguments | 34 | 2,004 |
| `IF` on strings, such as `IF (K$="A" OR K$="a") AND PX%>12` | 13 | 1,738 |
| Element targets, such as `X%(I%)=X%(I%)+DX%(I%)`, 56 bytes each | 14 | 947 |
| String assignments | 15 | 709 |
| `DATA` | 10 | 535 |

Its `CALL`s to the PICO services do not run in this harness, as for the
four `CALL` cases the native suite already fails, so the loop was
profiled with them and the `INP(191)` frame wait taken out: its logic is
about 39,400 cycles a pass, 10 ms of a 17 to 20 ms frame, before the
video calls.

| Where | Share of a pass |
| --- | ---: |
| `AR_ONE`, about 40 element reads and writes, each a call with a bounds check | 26.5% |
| Templates: 58 source records, `GOSUB` and `RETURN` frames | 21% |
| The application's own code | 20.5% |
| `FOR` and `NEXT` frames, about 950 cycles a `NEXT` | 11% |
| `K$ = INKEY$` and `IF K$ = ""`, a string made each frame to find no key | 10% |

For BOUNCE the gains are in a different order:

1. **Elements without `AR_ONE`.** An array `DIM`med once with literal
   bounds, and never again, can sit at a fixed address, so an element is
   `LD HL,(I)`, `ADD HL,HL`, `LD DE,base`, `ADD HL,DE` and the load, with
   its bounds check inline, or none when the index's range is proven, as
   it is for `I%` in `FOR I% = 0 TO 3` against `DIM X%(3)`. About 40 cycles
   where `AR_ONE` takes about 250, and 15 bytes an element.
2. **Integer `FOR` inline**, and **source records only where needed**, as
   for Caverns: 15% and 11% of a pass.
3. **`INKEY$` tested without a string.** `K$ = INKEY$: IF K$ = ""` reads
   a key; testing for none needs no string.
4. **`CALL` arguments.** 59 bytes a `CALL` on average; the register set-up
   for a service call is worth a look of its own.

# Module linking

A program links runtime modules whole: `ModTab` in `DATA.ASM` selects a
module by a flag its first use sets, and everything in it comes along.
In the Caverns session above, 3,398 of the 7,361 bytes of linked modules
ran, 46%, and 647 of the templates' 1,388. That counts error paths and
commands the session never used as unneeded, so the true saving is
smaller, but some is plain:

| Module | Ran | Linked |
| --- | ---: | ---: |
| Integer values in the expression path | 0 | 489 |
| f32 compare | 0 | 114 |
| f32 unary | 0 | 65 |
| `INPUT` | 192 | 599 |
| `FOR` | 364 | 847 |
| Number formatting | 547 | 1,044 |
| Strings | 571 | 914 |
| Arrays | 348 | 678 |

Three ways to link less:

1. **Routine-level linking.** `BAZC.RTL` would hold each module as
   routines with their fixups and the routines each calls, and the
   compiler would record each entry a program calls, in pass 1, and lay
   out only those and what they call. Measured, it saves little; see
   below.
2. **Small variants for common cases.** An integer-only `FOR`, inline or
   a small frame, not the f32 one. Integer `PRINT` and `STR$` are done:
   see below.
3. **Modules the slot path alone needs go with it.** The slot path is
   gone, and with it every use of the word module, which no program
   links now. The console's `NUMLIT` and `PUBNUM` entries remain, in its
   fixed entry table, and the word module in `BAZC.RTL`.

## What routine-level linking would save

Each module, split at its global labels from TAS's symbol file, has 4 to
116 routines. A routine needs the routines its fixups name, the one it
falls into and, for each `JR` that leaves it, every routine the jump
crosses, since a dropped one between would change the displacement. From
the entries Caverns and BOUNCE call, the closure keeps:

| Program | Linked | Kept | Saved |
| --- | ---: | ---: | ---: |
| Caverns | 6,937 | 6,537 | 400 |
| BOUNCE | 5,784 | 5,289 | 495 |

Not counting a `JR`'s span, which only a reordered source could avoid,
the savings are 475 and 535. A program that calls a module calls most of
its entries, and an entry's routines call the rest: Caverns uses all five
array entries, four of the five `FOR` entries and seven of eleven string
entries. What did not run in the session is error paths and branches
inside routines it needs, not routines it could leave out. The savings
are a few routines each: hexadecimal output and integer multiply and
divide in the conversions, 51 to 230 bytes; `MID$` and `INSTR`'s
substring code in strings, 112 in BOUNCE; `GET` in `INPUT`, 80; negation,
`NOT` and `INT` in the word module, 64; `DATA`'s reset and the formatter's
wide helpers it doesn't use.

Doing this needs a new library format, a closure and per-routine
relocation in the compiler, which would grow by a few hundred bytes, and
verifiers that check linked bytes against canonical modules. Splitting
the few modules where the savings lie into smaller `ModTab` modules, as
`RND` from the maths functions and string from numeric `INPUT` were,
takes most of the same bytes without any of it. The kilobytes are in the
other two: printing an integer without the formatter and its wide
helpers, and the modules the general path alone needs.

## Printing a whole number without the formatter

A `PRINT` item that the range pipeline proves a word, or a sum,
difference, negation or product by 2^k within 24 bits, and `STR$(V%)` of
an integer variable, now go through a 72-byte integer printer the
compiler copies into the program. It takes HL, or C:HL from its second
entry, and gives the sign or a space, the digits and a space, at HL for
B bytes. A `PRINT` site is `CALL` the printer and `CALL RT_PRINT`, 6
bytes, plus the code that leaves the value in HL or C:HL. A program whose
numbers are all such items no longer links the formatter, its wide
helpers and its work, 1,044 bytes:

| Program | Before | After |
| --- | ---: | ---: |
| Two lines printing `A%` | 2,706 | 613 |
| The same, the last item `A%-1` | 4,434 | 625 |
| Caverns | 38,502 | 37,466 |
| BOUNCE | 15,673 | 14,679 |

An item the pipeline can't bound to 24 bits, such as `A%*10` or anything
with an f32 value, still goes through the slots and the formatter, which
prints it exactly.
