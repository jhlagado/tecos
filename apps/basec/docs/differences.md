# Differences from the reference BASIC

Baza compiles 8K Microsoft BASIC, version 2. Its reference implementation
is Commodore BASIC V2, a 6502 build of that BASIC, and a program's output is judged
against the pinned reference interpreter. These are the differences the
owner has approved, with the Origo P7 decision for each. A difference not
listed here is a defect.

## D1: errors found while compiling (BZ-22 item 2)

An error that does not depend on run-time data is reported by the compiler
as `?NAME ERROR IN n`, and no program is produced:

- SYNTAX, for any malformed statement or expression;
- UNDEF'D STATEMENT, for a `GOTO`, `GOSUB`, `IF…THEN` or `ON` target line
  that does not exist. Every `ON` entry is checked, not only the one
  selected, and an empty entry means line 0, as it does for `GOTO`;
- TYPE MISMATCH, between a string and a numeric operand or target;
- OVERFLOW, for a numeric literal too large for f32.

The interpreter finds these only when it executes the line, so three
things differ. Output the program would have printed before reaching the
error does not appear. A line the program never executes still stops
compilation. When a line holds a run-time error before a static one, the
static error is reported: `PRINT 1/0+` gives SYNTAX and `A$=1/0` gives
TYPE MISMATCH, where the interpreter gives DIVISION BY ZERO. Only the
first error found is reported. A missing `GOTO` or `GOSUB` line is found in
the second pass, after every other static error, so `10 goto 999` with
`20 print (` reports the SYNTAX ERROR IN 20. Text after a quoted DATA item,
other than spaces, is such a static SYNTAX error, reported against the
DATA line while compiling where the reference reports it when the item
is read. The list of errors in this
class is Provisional under BZ-26 until the owner confirms it.

## D2: source compiled as written (BZ-22 item 3)

Line numbers must ascend in the source file. A repeated or out-of-order
line is an error, not an edit, and a line holding only a number is a
syntax error.

## D3: numbers (BZ-12, BZ-14)

Numbers are finite f32 values with 24 significant bits, printed to seven
significant digits. [numeric-contract.md](numeric-contract.md) gives the
exact rules.

## D4: platform (BZ-4, BZ-14)

Graphics, sound and the devices of the machines Microsoft BASIC shipped on
are not provided. Console
input and output use Tecos services.

## D5: dialect (BZ-31)

Baza is the V2 core with a few TRS-80 Level II additions for typed-in and
game programs, so it departs from the reference where Level II does. The
PRINT comma moves to the next 16-column zone, where the reference uses
10. The other additions are in D8.

## D6: DEF FN (BZ-31)

`DEF FN` takes the reference's form: one numeric argument and a numeric
result. Two limits apply. A function body may not build a new string,
by joining strings or with `CHR$`, `LEFT$`, `RIGHT$`, `MID$` or `STR$`;
such a body is refused while compiling as not yet implemented. Reading
strings, as in `LEN(A$)`, is allowed. A program may define each name
once; a second `DEF` of the same name is refused the same way, where
the reference lets a later `DEF` replace the earlier one when it runs.
A function that calls itself is OUT OF MEMORY at once, where the
reference fails only when its stack fills, and a chain of calls between
different functions is OUT OF MEMORY once it would leave less than 160
bytes of the CPU stack's 768.

## D7: maths functions (BZ-14, BZ-31, BZ-32)

The functions work in f32, so their results differ from the reference's
40-bit values in the last digits. `SQR` is correctly rounded. `LOG`,
`EXP`, `ATN`, `SIN`, `COS` and `TAN` are within 4 ULP; the qualification
cases measure under 1 ULP. `SIN`, `COS` and `TAN` reduce their argument
with a three-part pi/2 that is exact for arguments up to about 6,400 and
loses accuracy gradually beyond that. They reduce again while
the remainder is above pi/4, so `SIN` and `COS` stay within -1 and 1
for any argument. `^` with a whole exponent up to 64 in size
multiplies by repeated squaring; any other exponent goes through
`EXP(y*LOG(|x|))`, keeping the sign of a negative base for an odd whole
exponent. Its error grows with the size of `y*LN(x)`: within 2 ULP in
the small qualification cases and about 25 ULP for `3^80`, near the f32
limit, where the product is about 88. `RND` follows BZ-14's xorshift sequence, so its
numbers differ from the reference's, and `RND(n)` for a whole `n` above 1
returns a whole number from 1 to `n`, as in TRS-80 Level II.

## D8: Level II additions (BZ-31)

These come from TRS-80 Level II BASIC and are not in the reference.
Their keywords are reserved, so a V2 program that used `ELSE`, `ERR`,
`OUT` or the like inside a name now reads them as keywords, as Level II
does.

- `IF…THEN…ELSE`. A false condition goes to the statements after the
  IF's `ELSE`, and reaching an `ELSE` ends the line. An `ELSE` pairs
  with the nearest `IF` before it that has none yet, so
  `IF A THEN IF B THEN X ELSE Y ELSE Z` works as in Level II. `ELSE`
  followed by a line number is a `GOTO`. IFs on one line nest eight
  deep.
- `CLS` sends `ESC [2J ESC [H`, which the Tecos video terminal and a
  serial terminal both take as clear and home, then starts PRINT's
  column again.
- `INKEY$` is the key waiting, or `""`, without waiting.
- `INP(p)` reads Z80 port `p` and `OUT p,v` writes `v` to it. Both are
  bytes, checked as for `CHR$`. Ports belong to the machine: on a
  TEC-1G, `OUT` to port FFh changes the system latch and can stop
  Tecos.
- `STRING$(n,c)` repeats a character `n` times, from 0 to 255; `c` is a
  code or a string whose first character is used.
- `RANDOMIZE n` seeds `RND` as `RND(-n)` does. `RANDOM`, and
  `RANDOMIZE` alone, mix the Z80's R register into the state as
  `RND(0)` does.
- `DEFINT`, `DEFSNG` and `DEFSTR` give names without a suffix the kind
  of their first letter, from that point in the source onwards, as a
  compiler must; Level II applies them when the statement runs. A name
  made integer this way is the same variable as its `%` form. A `FOR`
  variable may be an integer. Its limit and step are rounded down to
  whole numbers when the `FOR` runs, as Level II converts them, so
  `STEP .5` is `STEP 0`. Going past 32767 is ILLEGAL QUANTITY. A `DEF FN`
  parameter must still be f32, and a function named with an integer
  letter returns an f32 value.
- `ON ERROR GOTO n` arms a handler and `ON ERROR GOTO 0` disarms it. An
  error then sets `ERR`, MBASIC's error number, and `ERL`, its line,
  disarms the handler, empties the CPU stack and the evaluation arena,
  and goes to line `n`. FOR and GOSUB frames are kept, so a handler
  may `RETURN` or `NEXT`. `RESUME n` goes to line `n`. Plain `RESUME`,
  `RESUME NEXT` and `ERROR n` are SYNTAX (BZ-30 amendment). `ERR` and
  `ERL` are 0 before any trap.

## D9: the rest of the V2 core (BZ-33)

- `PEEK(a)` and `POKE a,v` read and write Z80 memory. The address may be
  -32768 to 65535, as in Level II, so `PEEK(-1)` reads FFFFh; the
  reference takes 0 to 65535 only. A `POKE` can overwrite the program,
  its variables, BASE itself or Tecos, as on the reference. The guide has
  [the addresses to leave alone](guide.md#memory-a-program-must-leave-alone).
- `TAB(n)`, `SPC(n)` and `POS(x)` behave as in the reference. A
  semicolon is implied after `TAB(` and `SPC(`. `POS` ignores its
  argument.
- `FRE(x)` is the number of bytes free between the arrays and the
  strings, from 0 to 65535. Each array also takes a header of two bytes
  and two for each subscript. `FRE` does not collect strings first, so it
  can read low until the next collection.
- `TI`, `TI$` and `ST` are ordinary variables, as in Level II: the
  reference's clock and status variables are Commodore features.
- `TAB(` and `SPC(` belong to `PRINT`; anywhere else they are SYNTAX, as
  in Level II.
- `STOP` ends the program as `END` does. There is no `CONT`, so it does
  not print `BREAK IN n`.
- `USR` is not implemented: each machine wires it differently.

## D10: calling machine code

- `DEF CALL`, `CALL` and `REG` are Baza's own, in place of the reference's
  `USR` and the `SYS` or `CALL` of particular machines. They name a ROM
  service, a service's entry or an address, load named registers and read
  the registers returned. See [call.md](call.md).
- `CALL`, `REG` and `ROM` are keywords, so a name that contains one, such
  as `RECALL`, is no longer a single name.
- `VARPTR(v)`, from Level II, gives the address of a variable or an array
  element. The reference has no `VARPTR`.

## D11: additions from BASIC-80

Five small features come from Microsoft BASIC-80, the later disk BASIC,
because they are useful on this machine. [mbasic.md](mbasic.md) has the
comparison they came from. None is in the reference.

- `&H` constants, up to four hex digits. The value is a signed word, as in
  BASIC-80, so `&HFFFF` is -1 and `&HA000` is -24576. `POKE`, `PEEK`,
  `CALL` and `OUT` take such an address as it stands, and the bit
  operators take it too. A fifth digit is not an error: only the last four
  count. `&O` and a bare `&` are not constants.
- `HEX$(n)` gives the hex digits of n, rounded down, with no leading
  zeros. n is -32768 to 65535, and a negative n gives its word, so
  `HEX$(-1)` is `FFFF`.
- `XOR`, with `AND` and `OR`. It binds less tightly than `OR`.
- `\` divides and drops the fraction, and `MOD` gives the remainder, with
  the sign of the left value: `-7 \ 2` is -3 and `-7 MOD 2` is -1. Each
  value is rounded down to a word first, where BASIC-80 rounds to the
  nearest, so `10.9 \ 3.9` is 3 here and 2 there. `\` binds less tightly
  than `*` and `/`, and `MOD` less than `\`, both more than `+` and `-`.
  A zero divisor is DIVISION BY ZERO.
- `WAIT port, mask` and `WAIT port, mask, flip` read the port until the
  byte, exclusive-ORed with flip, has a bit of mask set. Nothing breaks
  into the wait.
- `SWAP a, b` exchanges two variables or array elements of one kind.
- `XOR`, `MOD`, `HEX$` and `SWAP` are keywords, so a name that contains
  one, such as `MODE`, is no longer a single name.

