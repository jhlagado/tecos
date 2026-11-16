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
