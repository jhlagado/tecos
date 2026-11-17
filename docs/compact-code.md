# Shorter generated code: jumps, compares, constants and DATA

This round makes the code the compiler emits smaller, measured on Caverns,
the largest program built with Baza. The BASIC source and the game are
unchanged. Five changes, each kept to code that behaves as before:

| Step | Change | Caverns logical bytes | Saved |
| --- | --- | ---: | ---: |
| | Before | 36,618 | |
| 1 | `GOTO`, `GOSUB` and `THEN n` jump straight to the target | 36,054 | 564 |
| 2 | Integer `=` and `<>` compare without turning the sign bits | 35,554 | 500 |
| 3 | `FOR` and `DIM` drop slot-top resets that the next parse repeats | 35,266 | 288 |
| 4 | A numeric literal is `CALL NUMLIT` with its tag address and bytes inline | 34,220 | 1,046 |
| 5 | A whole number in `DATA` keeps its digits but no f32 | 33,259 | 961 |

Caverns goes from 36,736 file bytes to 33,280, 3,359 logical bytes (9.2%)
smaller.

1. **Direct jumps.** A transfer used to load the line and the target and
   jump to the transfer module, which only checked for a zero or FFFFh
   target. Pass 2 has every line's address and refuses a missing one as
   UNDEF'D STATEMENT, so the check could never fire. `GOTO` is now a
   3-byte `JP`, and `GOSUB` pushes its frame and then does the same: 9
   and 12 bytes instead of 9 and 18 more.
2. **Equality compares.** An ordered compare turns both sign bits so that
   the unsigned `SBC` orders signed values. `=` and `<>` compare the bits
   as they are, so the four bytes that turn each operand are left out.
3. **Slot-top resets.** Every expression parse resets the slot top as it
   starts. `FOR` reset it again after the start and after the limit, and
   `DIM` after each array before a comma, each straight before such a
   parse. `DIM` still resets once at the end of the statement, so the next
   statement starts with the arena empty; a `DIM` of plain variables
   alone gains that 6-byte reset.
4. **Numeric literals.** A literal took 22 bytes: two stores of its value,
   the tag and the new slot top. The console core's `NUMLIT` takes the
   tag address and the four f32 bytes inline after the `CALL`, 9 bytes in
   all, and stores the value, the tag and the slot top in that order. The
   core grows by 20 bytes, which every program carries.
5. **Whole-number `DATA`.** An item is a tag, a length, its text and, for
   a number, its f32. Tag 4 is a whole number of up to four digits,
   perhaps after a minus sign, or an empty item: `READ` makes its f32 from
   the digits, and a string `READ` still gets the text as written. `-0`
   keeps tag 2, so its sign bit is kept.

## Costs

- The console core is 390 bytes, 20 more. HELLO is 442 logical bytes
  instead of 422, in the same 512-byte file.
- `BAZA.COM` is 13,312 file bytes, a record more, and `BAZA.RTL` 13,056.
- Speed, in cycles against the previous compiler: b1, b3 and b4 are the
  same; b2 and b5, with an f32 constant in the loop, are 2.8% slower; b7
  1.3% slower; b6, `GOSUB` and `RETURN`, 1.2% faster; b8 and b9 a little
  faster. BOUNCE runs at the same 48.5 passes a second. The 249 corpus
  programs that run take 0.3% more cycles in all.

## Evidence

- The strict run: 714 native cases, 552 compiled and run, the corpus's 49
  oracles and two identical builds.
- The call demonstration passes. Its second program is now written to the
  card before boot: written from the host into the image under a running
  TEC-OS, it could collide with blocks in the disk cache, depending on
  the layout `BOUNCE.COM` leaves.
- The 381 corpus and sample programs compiled and run by both compilers
  print the same, except five that print layout or timing: `FRE`,
  `RND(0)` and `PEEK` of fixed addresses.
- Caverns with `RANDOMIZE` given a fixed seed, five seeds, plays the same
  163 commands to the same transcript under both compilers.
- The arena-free fixture's padding counts `GOSUB` as 29 bytes, not 35.
- Qualification cases for these forms, with outputs from the compiler
  before this round: `data-whole-forms`, `control-direct-jumps`,
  `control-int-equality`, `math-literal-contexts` and `array-dim-mixed`.

# Second round: restart vectors

RST 1 to 5 (0008h to 0028h) are free to any COM file that saves the three
bytes of each vector it takes and puts them back on every exit (Origo
KD-434). RST 6 is kept for the debugger's breakpoints and RST 7 is the
interrupt vector. A compiled program now claims RST 1 to 5 for its most
repeated calls:

| Vector | Call | Before | Now |
| --- | --- | ---: | ---: |
| RST 1 | source record, a line's first statement: line word | 7 | 3 |
| RST 2 | source record, a later statement: line word, statement byte | 7 | 4 |
| RST 3 | inline print: length and text | 3 | 1 |
| RST 4 | newline | 3 | 1 |
| RST 5 | free every evaluation slot | 6 | 1 |

`START` swaps the five vectors in just before it enters the program, so
its own checks of the image touch nothing. `REXIT` and `FAIL` swap them
back before the warm boot. A ^C that the BDOS acts on itself never
reaches either, so the BDOS calls that can warm boot get the old vectors
back across them; the third round below adds this. RST 5 sets
evalTop to the arena's base, which the compiler writes into the console's
copy as it writes the footer pointer and the entry word. `NUMLIT` stays a
`CALL`. The RND module no longer selects the 16-bit conversions, which it
never calls.

Caverns is 29,952 file bytes, 29,867 logical, after 33,280 and 33,259. The
console core is 461 bytes, 71 more, which every program carries: HELLO is
504 logical bytes, still a 512-byte file. A program that crosses a
128-byte record boundary loads one record more, about 230,000 cycles in
the emulator; Caverns, 26 records shorter, loads faster. Run speed is
within 1.2% of the round before on b1 to b9, and BOUNCE runs at the same
48.5 passes a second.

The qualifier requires a compiled program that passes `START` to write
exactly the fifteen vector bytes, each once to claim it and once to give
it back unchanged, and never RST 6. The strict run passed: 720 native
cases, 558 compiled and run, the corpus's 49 oracles, the call
demonstration and two identical builds. The 381 corpus and sample
programs print as before, but for the five that print layout or timing.

# Third round: the jump check, and ^C

- **The transfer module's jump check is gone.** `GOTO` and `THEN n` have
  been direct jumps since the first round, so its check of the target
  could no longer run. The module keeps the error raise, `ON ERROR` and
  `ERR` and `ERL`, 73 bytes smaller. It is now selected by `GOSUB`, by
  `ON ERROR` and by any runtime module that can raise an error, but no
  longer by a `GOTO` or `THEN n`: a program whose only jumps are those,
  and which uses no such module, carries the console core alone. Such a program of four lines falls from 933 logical bytes to
  496, a 512-byte file instead of 1,024.
- **^C gives the vectors back.** TEC-OS warm boots straight from the
  BDOS on a ^C typed at the start of an `INPUT` line, function 10, and on
  ^S then ^C in function 2's output, which the console uses for byte
  FFh. Neither reaches `REXIT` or `FAIL`, so the old RST 1 to 5 were
  lost. The console's `BSAFE` makes these two calls with the old vectors
  in place and puts the program's back after. Function 6, for all other
  output and for `GET`, does not look for ^C. Machine code that a
  program calls and that warm boots itself is still the caller's to
  handle.
- **The two exits share one tail.** `REXIT` and `FAIL` differ only in
  the status they give TEC-OS, and START's later checks use short jumps.
  This pays for `BSAFE`: the console core is 456 bytes, 5 fewer.

Caverns is 29,824 file bytes, 29,781 logical, after 29,952 and 29,867.
HELLO is 496 logical bytes. The qualifier now checks that a compiled
program has the old vectors in place at every function 2 and function 10
call, that a vector byte is claimed and given back in pairs, and that an
image `START` refuses writes no vector at all.
