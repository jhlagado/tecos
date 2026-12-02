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
