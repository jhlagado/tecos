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

### Next implementation

Build a reusable range-analysis pipeline in the Node prototype first, then
port the measured subset to BAZC. The first slice covers scalar integer
loads, word literals, addition, subtraction, and integer division or
multiplication by supported constants. `A% = (I% \ 4) + 1` is one test
case. The same analysis and emitter must handle different constants and
operation sequences.

1. **Record.** Let the existing precedence parser's atom and reduction
   callbacks append to a reverse Polish operation buffer when porting to
   BAZC. Keep the actual literal or symbol reference in the recording.
   The Node prototype can feed this buffer directly from test fixtures.
   Preserve the current parser behavior and callback ABI. Reuse recording
   and fallback hooks where they meet this contract.
2. **Analyze.** Walk the recording with a compile-time stack of two-byte
   descriptors. Start with whole-number status, possible sign, required
   width and power-of-two magnitude. The descriptor summarizes a range.
   Use the recording to recover an exact literal and its shift count.
   Introduce precise bounds selectively if a proof needs them. Each
   operator consumes operand descriptors and pushes a result descriptor.
   A signed word divided by four needs 14 signed bits, and adding one
   needs 15. If a proof is inconclusive, widen conservatively or fall
   back.
3. **Rewrite and lower.** Fold constant subexpressions, remove safe
   identities, and combine constants along an addition chain only when
   the proof preserves results, evaluation order, and errors. Recompute
   affected facts after a rewrite. Select 8- or 16-bit register code from
   those facts. For multiplication by a negative power of two, select
   shifts and negation using the range of the signed product. For
   integer division by a positive power of two, use a shift sequence that
   truncates toward zero, including for negative odd operands.
4. **Preserve semantics.** Use the current BAZC result and error behavior
   as the reference. Integer lowering is valid where it is equivalent
   for every admitted input. Check the final value at a checked narrowing
   boundary such as a scalar `%` store, and omit that check when the
   proof establishes it always fits. Keep divisor-zero and other
   operator-level errors at the correct operation. Use the existing path
   when wider integer evaluation could change the current result or error,
   including when a reference f32 intermediate could round differently.
   `/` retains fractional division and the current narrowing behavior.
   Leave interpreter and runtime changes for separate work.
5. **Port after measuring.** Try the recording path after the simple
   assignment path declines in [intLet](../src/compiler/intcomp.asm). Delay
   emission, module selection, and symbol allocation until admission.
   On rejection, restore the source and target before passing the
   expression to the existing compiler. If the native implementation
   exceeds the compiler's current layout, report the measured costs and
   preserve the executable/workspace overlap guard.

### Acceptance

Exercise `(I% \ 2) + 3`, `(I% \ 4) + 1`, and `(I% \ 8) - 2` through
the same path. Include a case where the proven width changes the emitted
sequence, a safe constant-chain rewrite, and a case that must keep its
original operation order or fall back. Include negative odd inputs,
signed endpoints, and an out-of-range final store. Exhaustively compare
each supported one-variable integer fixture against the reference and
run the emitted Z80 code. In BAZC, also test self-assignment, colon
continuation, and fallback after an unsupported token.

Report bytes and cycles for complete assignments, plus packed and
unpacked compiler size and added workspace. The measured unpacked
compiler had 106 bytes of headroom before workspace. A fixed sequence
matcher for the seed case does not qualify as a range-analysis result.

### Host pipeline

[range-pipeline.mjs](../tools/range-pipeline.mjs) holds the four stages:
a reverse Polish recording with the native parser's priorities, the
descriptor stack, keyhole rewrites run to a fixpoint, and lowering. Its
`reference` function is the current BAZC result or error for an integer
assignment. [range-fixtures.mjs](../tools/range-fixtures.mjs) lists 40
expressions in `I%`, `J%` and `K%`; 34 are admitted. Inputs are every
word for `I%`, with 18 samples of `J%` (the edges of a word, a byte and
2^14, and a few others) and 5 of `K%`. `npm test` checks the rewrites and
descriptors over all of them on the host.
[qualify-range-pipeline.mjs](../tools/qualify-range-pipeline.mjs)
assembles each admitted fixture with native TAS and runs it over the same
inputs. Given a compiler, it also runs each statement on that compiler
under `ON ERROR` and compares checksums: over every `I%` for one
variable, and over every 257th `I%` against the samples for more. All 37
fixtures with a reference match the baseline compiler that way.

Two rules decide where checks go. `+`, `-`, `*` and negation run
modulo 2^16, which is exact wherever the next narrowing point, a `%`
store or the dividend of `\`, is proven to fit. When it may not fit and
the value is a chain of `+ C`, `* C` and negation over one exact value,
the chain is `a*x + b`. The exact interval for `x` is known at compile
time. If it covers every possible `x`, there is no check. A one-step
chain checks its own operation, with P/V after `ADC` or `SBC`, a window
on `H` before `* 2^k`, or the negation of -32768. A longer chain guards
`x` once. With no such chain, a step from operands that fit a word still
checks itself.

Anything else is computed wide: exactly, in 24 bits in `C:HL`, and checked
once at the narrowing point with `LD A,H`, `RLA`, `SBC A,A`, `CP C`, `JP
NZ`. Modulo 2^24, `+`, `-`, `*` and negation are exact for any value
inside 24 signed bits, whatever happens between, so only the narrowed
value's range matters. Under it, a step whose range does not fit a word
works in `C:HL`, and a value that fits is made in `HL` and widened. A
load or literal right operand goes straight to `A:DE`. Products must be
by 2^k or -2^k, k up to 14. A range past 24 bits, where f32 rounds, keeps
the existing path, as does a wide product by any other constant.

One more rewrite helps here: a load on the left of `+` or `*` moves to
the right of a computed value, so `SC%+QT%*2` becomes `QT% 2 mul SC% add`,
which needs no `PUSH`.

Relations, `NOT`, `AND`, `OR` and `XOR` join the recording. A relation
compares two words exactly and gives -1 or 0; the logic operators narrow
each operand to a word, ILLEGAL QUANTITY outside it, and combine the bits.
A truth value, -1 or 0, lives in `A` as FFh or 00h while relations and
logic combine it, through `PUSH AF`, `POP DE` and `AND D`, `OR D` or `XOR
D`. An `IF`'s condition is not narrowed: it jumps to the false branch.
Its own relation jumps on the flags, and an `AND` of two relations or
logic tests each in turn, unless skipping the right one could skip an
error. `NOT` of a relation becomes the opposite relation. A relation of a
value past a word, and a condition past a word, keep the existing path.

| Condition, with `THEN X%=1` | Baseline bytes | Cycles | Pipeline bytes | Cycles |
| --- | ---: | ---: | ---: | ---: |
| `OK%=255 AND MD%=21` | 780 | 3,480 | 40 | 470 |
| `LI%<>1 AND LI%<>4 AND LI%<>6` | 828 | 4,774 | 52 | 525 |
| `CL%=0 OR TU%<230` | 780 | 3,523 | 54 | 538 |
| `GT%` | 45 | 1,396 | 24 | 394 |

Figures are loop slopes in complete programs, statement marker and the
`X%=1` included; the baseline bytes include modules Caverns links anyway.

Elements of integer arrays with one subscript join too. The subscript is
narrowed to a word, put in `DE` with the array's cell in `HL`, and
`AR_ONE` checks it as the simple path's elements do; an element counts as
able to fail, so an `IF`'s `AND` never jumps past one. `\` by anything
but a positive power of two, and `MOD`, call the runtime's `I16IDV` and
`I16MOD`, which trap a quotient of 32768; a divisor that is not a literal
is tested for zero first. A product of two variables keeps the existing
path.

| Statement | Before | Cycles | After | Cycles |
| --- | ---: | ---: | ---: | ---: |
| `IF P%(M%)=-1 OR P%(M%)=A% THEN X%=1` | 832 | 6,056 | 73 | 1,049 |
| `B%=A%(I%-4)*2+J%` | 775 | 3,773 | 56 | 608 |
| `B%=(A%>J%) OR (I%<0)` | 753 | 2,550 | 52 | 388 |
Caverns drops from 39,609 logical bytes to 38,514, and from 39,680 file
bytes to 38,528.

Complete assignments, from `LD HL,(I%)` through `LD (A%),HL`. Baseline
figures leave out the 4-byte statement marker. Its cycles are loop
slopes at `I%` = -7 and 7, which leave out start-up work:

| `A% =` | Baseline bytes | Cycles | Pipeline bytes | Cycles |
| --- | ---: | ---: | ---: | ---: |
| `(I%\2)+3` | 69 | 3,264–3,308 | 18 | 86–87 |
| `(I%\4)+1` | 69 | 3,278–3,322 | 22 | 90–103 |
| `(I%\8)-2` | 69 | 3,306–3,350 | 28 | 112–128 |
| `(I%\256+128)\2` | 96 | 5,553–5,597 | 25 | 101–117 |
| `(I%\256+127)\2` | 96 | 5,483–5,527 | 32 | 129–146 |
| `(I%\4+8192)\4` | 96 | 5,443–5,539 | 33 | 131–144 |
| `(I%\4+8191)\4` | 96 | 5,443–5,539 | 40 | 157–183 |
| `I%\4+1+2` | 93 | 3,847–3,891 | 24 | 102–115 |
| `(I%+3)\4-1` | 93 | 3,861–3,905 | 31 | 129–142 |
| `(I%*4)\4` | 69 | 4,022–4,148 | 31 | 134–147 |
| `(I%\16)*10` | 69 | 4,077–4,121 | 36 | 168–184 |
| `2*I%+1` | 66 | 2,384–2,466 | 22 | 116 |
| `-(I%+1)` | 48 | 1,214 | 13 | 62 |
| `I%+3` | 15 | 71 | 15 | 71 |
| `I%*-4` | 12 | 680–710 | 22 | 106 |

Caverns' two compound statements, the room exit at line 2050 and the
score at lines 277 and 2780, are wide. In complete programs, by loop
slope, statement marker included:

| Statement | Baseline bytes | Cycles | Pipeline bytes | Cycles |
| --- | ---: | ---: | ---: | ---: |
| `EI%=RM%*4+CN%-3` | 753 | 3,126 | 47 | 366 |
| `SC%=SC%+QT%*2` | 732 | 2,543 | 34 | 311 |

The baseline bytes there include the arithmetic modules the evaluator
links. Caverns links them for other statements anyway, so the whole game
drops from 39,735 logical bytes to 39,609, and from 39,808 file bytes to
39,680.

Each pair whose operations match shows a proven range changing the code.
A dividend of 0 to 255 shifts `L` alone, and one that is never negative
needs no bias. The baseline already compiles `I%+3` and `I%*-4` without
the evaluator. The pipeline matches the first and trades 10 bytes for
speed on the second.

### BAZC port

BAZC now runs the pipeline, without the interval guard, when the simple
path in `intLet` declines a scalar `%` assignment. `range.asm` holds the
recording callbacks and the rewrites, `rganal.asm` the analysis,
`rgemit.asm` admission and emission, `rgwide.asm` the wide region and
`rglogic.asm` relations, logic and `IF` conditions.
Records are three bytes, and descriptors are two. The descriptor's top
bits mark a step that checks itself, one that works in `C:HL`, a value
widened for one, the 24-bit check, a truth held in `A` and a step in an
`IF`'s jump mode, so emission stays a single pass over the records. Each
step's parent decides whether it is narrowed: the result, unless it is a
condition, and an operand of `\`, `NOT`, `AND`, `OR` or `XOR`.

Sixteen records is the limit of an expression's complexity, by
decision: a longer one keeps the general path. No assignment in Caverns
needs more than 7. Splitting a longer one at a forced evaluation would
mean holding the unfinished operands on the stack at their full width,
losing rewrites across the cut, and emitting code before the rest is
known to be admissible, which the fallback cannot undo. Bounds are 32-bit during analysis, which refuses a
range wider than 24 bits. A rewrite folds only to a word, and `\` folds
only by a positive power of two.
[range-pipeline.mjs](../tools/range-pipeline.mjs) follows the same
rules. Run with `guard: false`, it decides exactly as BAZC does, so the
host stays the reference.

- [qualify-range-port.mjs](../tools/qualify-range-port.mjs) assembles the
  five files with native TAS and a driver that stands in for the
  compiler's emitter. The driver keeps its workspace, from `WORK.ASM`'s
  range block, and its buffer and stack in fixed areas below 8000h, since
  Tecos banks 8000h to BFFFh during its own disk work. For all 69
  fixtures BAZC can record, the port and the host agree on admission,
  rewritten records, descriptors and emitted bytes.
- `qualify-range-pipeline.mjs`, given the new `BAZC.COM`, compiles each
  fixture and runs it as above, a condition as `IF ... THEN A%=-1 ELSE
  A%=0`. Every fixture with a reference matches it. Elements, and code
  that calls `I16IDV` or `I16MOD`, run only through the compiler and the
  `range` group, which has the runtime.
- The `range` group of `qualify-native-slice.mjs` covers the seeds at
  their signed endpoints, a byte-sized dividend, self-assignment, colon and
  `ELSE` continuation, an out-of-range store, fallbacks and malformed
  input. It also covers the Caverns statements over word edges, with
  intermediates past a word and a failing store, and conditions with
  `ELSE`, `THEN` a line, `IF ... GOTO` and a nested `IF`, logic in
  assignments and a failing logic operand, elements with a subscript
  past the bound and a negative one, `\` and `MOD` with a zero divisor
  and `-32768 \ -1`, and a function inside a value, which stops the
  recording. It checks for the exact code in each executable.

Complete assignments in BAZC measure as the host predicted, for example
22 bytes and 90 to 103 cycles for `(I%\4)+1`. `I%*-4` still takes the
simple path's `CALL I16MUL`, since `intLet` accepts it first. A chain
that would take the guard on the host, such as `2*I%+1`, is computed wide
instead, in 25 bytes against the guard's 22. A wide product by a
constant other than ±2^k, such as `I%*10+5`, keeps the existing path.

| Cost | Before | After |
| --- | ---: | ---: |
| Packed `BAZC.COM` | 13,824 bytes | 18,304 bytes |
| Code and data | 18,070 bytes | 24,339 bytes |
| Workspace | 2,003 bytes | 2,176 bytes |
| `BSSBASE` | 4800h | 6100h |
| Stack top | 52D3h | 6A80h |

The wide region costs 358 bytes of code; relations, logic and conditions
1,365 more; elements, `\` and `MOD` 519; f32 assignments
([general-path.md](general-path.md)) 1,317. `BSSBASE` moved up thirteen
pages for them, which takes 3,328 bytes from the line table that grows
from the stack top.

BAZC had grown close to the symbol space of native TAS. Two changes
gave it room:

- TAS `9f3fa5c`, from `jhlagado/tas`, takes a 6-byte pending entry for
  each later word field on a symbol that is still undefined, keeps a short
  output tail when memory is full, and starts its workspace a page lower.
  `tools/setup-native.sh` fetches it, and the harness uses it for every
  native assembly.
- The workspace equates moved from `DATA.ASM` to `WORK.ASM`, which is
  included before the code. TAS then keeps no pending reference for each
  use of them.

On `main`'s compiler these raise TAS's spare symbols from about 12 to about
734. BAZC builds byte for byte as before with both changes. With the port
linked, about 603 remain, and about 593 with the wide region. The interval
guard, and symbols streamed out of RAM in TAS, are the next steps.
