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
the second pass, after every other static error, so `10 GOTO 999` with
`20 PRINT (` reports the SYNTAX ERROR IN 20. Text after a quoted DATA item,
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
input and output use TEC-OS services.

## D5: dialect (BZ-31)

Baza is the V2 core with a few TRS-80 Level II additions for typed-in and
game programs, so it departs from the reference where Level II does. The
PRINT comma moves to the next 16-column zone, where the reference uses
10. The other additions are listed in Origo P7 BZ-31 and appear here as
they are built.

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
loses accuracy gradually beyond that (BZ-32). They reduce again while
the remainder is above pi/4, so `SIN` and `COS` stay within -1 and 1
for any argument. `^` with a whole exponent up to 64 in size
multiplies by repeated squaring; any other exponent goes through
`EXP(y*LOG(|x|))`, keeping the sign of a negative base for an odd whole
exponent. Its error grows with the size of `y*LN(x)`: within 2 ULP in
the small qualification cases and about 25 ULP for `3^80`, near the f32
limit, where the product is about 88. `RND` follows BZ-14's xorshift sequence, so its
numbers differ from the reference's, and `RND(n)` for a whole `n` above 1
returns a whole number from 1 to `n`, as in TRS-80 Level II.

