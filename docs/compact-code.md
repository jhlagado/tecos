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
- `BAZC.COM` is 13,312 file bytes, a record more, and `BAZC.RTL` 13,056.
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
  Tecos, it could collide with blocks in the disk cache, depending on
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
- **^C gives the vectors back.** Tecos warm boots straight from the
  BDOS on a ^C typed at the start of an `INPUT` line, function 10, and on
  ^S then ^C in function 2's output, which the console uses for byte
  FFh. Neither reaches `REXIT` or `FAIL`, so the old RST 1 to 5 were
  lost. The console's `BSAFE` makes these two calls with the old vectors
  in place and puts the program's back after. Function 6, for all other
  output and for `GET`, does not look for ^C. Machine code that a
  program calls and that warm boots itself is still the caller's to
  handle.
- **The two exits share one tail.** `REXIT` and `FAIL` differ only in
  the status they give Tecos, and START's later checks use short jumps.
  This pays for `BSAFE`: the console core is 456 bytes, 5 fewer.

- **A short FOR.** A FOR whose integer variable runs from digits up to
  32767 to a limit of digits that ends the statement, with no `STEP`,
  is the slot reset, `CALL FORCONST`, the cell, the start and the
  limit's f32: 12 bytes where the long form takes 45. `FORCONST` stores
  the start, keeps the limit and runs on into `FORPUSHI`, so the frame
  is the one the long form builds. The FOR module grows by 21 bytes.
  Caverns has 17 such loops among its 21.
- **A shared publish.** A computed number in its slot was published by
  four stores, 10 bytes: `XOR A`, the tag, the new slot top and its
  store. It is now `CALL PUBNUM` and the tag's address, 5 bytes.
  `PUBNUM` shares `NUMLIT`'s tail and leaves A zero and Z as the stores
  did. The code after any value relies on no other register, since
  `NUMLIT` has always changed them. The core grows by 13 bytes, and
  each such value takes about 100 cycles more.

| Step | Caverns logical bytes | Saved |
| --- | ---: | ---: |
| Before | 29,867 | |
| The jump check, ^C and the shared exit | 29,781 | 86 |
| The short FOR | 29,208 | 573 |
| The shared publish | 28,946 | 262 |

Caverns is 29,056 file bytes, 28,946 logical, after 29,952 and 29,867.
HELLO is 509 logical bytes, still a 512-byte file. `BAZC.COM` is 13,440
file bytes, a record more. Against the round before, b1 to b4, b6 and b7
are the same or a little faster, b5, a loop of f32 arithmetic on
variables, is 2.2% slower, and b8 and b9 0.1% and 0.3% slower. BOUNCE
runs at the same 48.5 passes a second. The qualifier now checks that a
compiled program has the old vectors in place at every function 2 and
function 10 call, that a vector byte is claimed and given back in pairs,
and that an image `START` refuses writes no vector at all.

## Where Caverns' bytes go

Of the 28,946 logical bytes, 20,930 are the program's own code and data
and the rest the runtime modules it uses. About 8,000 of the 20,930 are
text: 4,499 bytes of strings in `DATA` and 2,996 in `PRINT` literals,
with their length bytes. String work itself is small: 11 calls compare
strings, 4 join them, 4 take `LEN` and 4 `MID$`. The calls the code
makes most are:

| Call | Sites | Bytes at each site |
| --- | ---: | ---: |
| `RETURN` | 77 | 3 |
| `PUBNUM`, a computed value | 55 | 5 |
| `I16F32`, an integer variable read as a value | 49 | 15 with its publish |
| `NUMLIT`, a literal | 46 | 9 |
| `GOSUB`'s push | 35 | 15 with its record and jump |
| one subscript of an array | 34 | about 14 |

The fourth round below shrinks the integer read and `GOSUB`. Packing the
text would save more, perhaps a quarter of its 8,000 bytes, at the cost
of unpacking it each time it is printed or read.

# Fourth round: integer reads and GOSUB

- **An integer variable read as a value** was `LD HL,cell`, `LD DE,slot`,
  `CALL I16F32` and the publish, 14 bytes. It is now `CALL I16PUB`, the
  cell and the slot, 7 bytes. `I16PUB`, in the conversion module, which
  now imports the console's context, converts and publishes, leaving A
  zero and Z. The module grows by 29 bytes.
- **`GOSUB`** was `LD HL,continuation`, `LD DE,line`, `CALL` the push
  and the `JP`, 12 bytes. It is now `CALL GSUBCTX` and the `JP`, 6.
  `GSUBCTX` takes the continuation from its own return, past the `JP`,
  and the line from the context: every statement but `REM` has its
  source record, so the context holds the `GOSUB`'s line, the constant
  the old code loaded. `ON n GOSUB`, whose continuation follows its
  table, keeps the push that takes both in registers. The control
  module grows by 9 bytes.

Caverns is 28,544 file bytes, 28,431 logical, after 29,056 and 28,946.
Against the third round, b6, `GOSUB` and `RETURN`, is 0.8% slower and
b2 0.6%. The rest are within 0.1%, and BOUNCE runs at the same 48.5
passes a second.

The compiler itself now leaves RST 6 to the debugger as well. It claims
RST 1 to 5 while it runs, and its 40 calls of `EMITW`, which were RST 6,
are `CALL`s. The code it emits is unchanged, byte for byte.

# Integer array indexes with a constant offset

The direct integer emitter now accepts an index of the form `I%+n` or
`I%-n`, with a nonnegative decimal constant through 32767. It emits
the checked addition in registers and calls the existing array
runtime. It retains the original distinction between ILLEGAL QUANTITY
for an invalid numeric index and BAD SUBSCRIPT for an index past the
array bound. The general evaluator still handles fractions, compound
indexes and expressions outside the direct emitter's forms.

| Statement | Previous bytes | New bytes |
| --- | ---: | ---: |
| `B%=A%(I%+12)` | 68 | 27 |
| `A%(I%+12)=B%` | 79 | 29 |
| `A%(I%+12)=A%(I%)` | 102 | 40 |

The counts exclude the line's source record and library modules. The
same ABI 6.4 Caverns source at Tecos `0c8aff7` went from 39,900 to
39,735 logical bytes and from 39,936 to 39,808 bytes on disk. The packed
compiler stays at 13,824 bytes. It gained 101 bytes of code and data
before packing and eight bytes of compiler workspace. `BAZC.RTL` is
byte-identical.

## Range analysis for compound integer expressions

A simple assignment such as `B% = I% * 2` emitted 12 statement bytes in
the measured build. `B% = (I% + 1) * 2` emitted 66 bytes. The general
expression path can keep integer arithmetic, but it still uses temporary
value slots and per-operation helpers. The goal is to keep compound
integer expressions in registers when the compiler can prove their width.

The [host prototype](../tools/probe-expression-ranges.mjs) tests a
reverse Polish recording and a separate stack of packed range facts.
The facts record whole-number status, possible sign, required width, and
power-of-two magnitude. Literal values stay in the recording. The
prototype assembled and ran each of `(I% \ 4) + 1` and `I% * -4`
for all 65,536 signed word inputs. The division sequence used 21 bytes
and 78–94 Z80 cycles, including the fixture store and assuming the input
was already in HL. These are isolated sequence measurements.

Prepare the pinned TAS and Tecos inputs using the
[native harness guide](native-harness.md), then run:

```sh
node tools/probe-expression-ranges.mjs "$TECOS_ROOT" "$PACKET_OUTPUT"
mkdir -p build/range-baseline
node tools/build-native.mjs "$TECOS_ROOT" "$PACKET_OUTPUT" \
  build/range-baseline/BAZC.COM build/range-baseline/compiler.json
npm test
```

BAZC now admits `V% = (I% \ 4) + 1`, with `I%` an integer scalar, after
the simple path in [intLet](../src/intcomp.asm) declines it. `rngLet`
runs the [expression parser](expression-parser-abi.md) over the value
with recording on. `xpAtom` and `xpReduce` then only check each value
and operation against the five steps of `RngShape`: the scalar, the
literal 4, `\`, the literal 1 and `+`. They emit nothing and bind no
symbol. The parse must accept exactly those five steps and end the
statement. Anything else, including a parse failure, goes to
`exprLet`, which reads the original source again and reports its own
errors. Only then is the scalar bound and the code emitted.

A signed word divided by exactly four has a signed 14-bit quotient.
Adding one needs 15 signed bits, so the store needs no ILLEGAL QUANTITY
test. The one admitted shape carries that proof; the compiler has no
general range stack yet. For negative inputs the code adds three
before shifting right twice, so the quotient truncates toward zero as
`\` does:

```
LD HL,(I%) : BIT 7,H : JR Z,+3 : INC HL : INC HL : INC HL
SRA H : RR L : SRA H : RR L : INC HL : LD (V%),HL
```

Fractional division, a variable divisor, other literals, arrays and
f32 operands keep their current paths. The `range` group of
`tools/qualify-native-slice.mjs` covers inputs from -32768 to 32767,
self-assignment, colon and ELSE continuation, those fallbacks and
malformed input, and looks for the shift sequence in each executable.

| Measured | Before | After |
| --- | --- | --- |
| Assignment code, load to store | 69 bytes | 22 bytes |
| Assignment cycles, `I%` 0 or more | about 8,350 | 90 |
| Assignment cycles, `I%` negative | about 8,390 | 103 |
| `10 I%=-7:A%=(I%\4)+1:PRINT A%` | 4,480 bytes | 2,688 bytes |
| Unpacked compiler code | | +176 bytes |
| Packed `BAZC.COM` | 13,824 bytes | 14,080 bytes |
| Compiler workspace | | +3 bytes |

Both versions also spend a 4-byte, 167-cycle marker on each statement,
which the table leaves out. The cycles are differences between loops
with and without the statement. The smaller program no longer links
the words module or the helpers it falls back to. The new code
needed more than the 106 bytes of headroom, so `BSSBASE` moved from
4800h to 4880h. The overlap guard is unchanged, and 58 bytes remain
below the workspace.

Caverns does not use this shape. Its one `\`, in `by%=wd%\256`,
already takes the simple path. The next shape should be a compound
integer expression that Caverns does contain.
