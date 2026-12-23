# Retiring the general expression path

**Done.** Every expression now goes through one pipeline: the parser
records it, the range pipeline compiles what it can prove an integer and
[f32let.asm](../src/compiler/f32let.asm) the rest. The slot evaluator is gone, and
an expression too long to record is `?FORMULA TOO COMPLEX`. The sections
below record how it got there.

The general path was the expression compiler in `exprcomp.asm`: every
value lives in a five-byte slot of the arena at `NOUTEVL`, a tag byte and
an f32 or a string descriptor, and every operator is a `CALL` into the
runtime that reads and writes slots by number, with the tag checked at
run time. It decides at run time what the compiler can decide before.

BASIC's types are static: `%` is an integer, `$` a string, anything else
f32, with `DEFINT` and its kin known at compile time. The only open
question at run time is whether a number still fits a word, and range
analysis answers it at compile time. So the slot machinery can go. What
stays is the arithmetic itself: the f32 core, the maths functions and the
string runtime with its collector.

## The replacement

One compiler, the range pipeline widened to the whole language:

1. **Record** every operand and operator in reverse Polish order through
   the existing parser: f32 variables and literals, elements with their
   subscript as a subtree, functions, strings, relations, `AND`, `OR`,
   `NOT`, `MOD`, `/`, `^` and `FN`.
2. **Analyse**: each step's descriptor gives its type and, for a number,
   an exact integer range where one is proven, else a real.
3. **Choose a representation** per step: a word in `HL`, 24 bits in
   `C:HL`, an f32 in the registers the core takes, or a string
   descriptor. Integer to f32 converts exactly. f32 to integer happens
   only where BASIC narrows: a `%` store, a subscript, an operand of `\`,
   `AND`, `OR` or `NOT`, and the byte arguments of `POKE` and `OUT`, each
   with its ILLEGAL QUANTITY check. Past 24 bits a value is f32, where f32
   rounds, so results stay the same.
4. **Emit** with the top value in registers and deeper ones on the CPU
   stack. That is safe: a trapped error reloads SP from the context
   before the handler runs (`goto.asm`).
5. **Strings** keep a small descriptor stack, the arena cut down to what
   the collector must find.

Sixteen records is the range window today, and a longer expression takes
the general path. With no general path, a longer expression is split at a
forced evaluation, its unfinished operands held on the CPU stack at full
width. That loses only rewrites across the cut; there is no fallback
left whose need forbade emitting early.

## Order

Each step is measured on Caverns and the programs below, and shrinks what
reaches the general path.

1. **Census.** [census-general-path.mjs](../tools/census-general-path.mjs)
   compiles programs with the shipped `BAZC.COM` and records every
   expression that enters `xpParse` outside range recording, with its
   statement and content. Retirement is when it reports none.
2. **Integers complete**: relations, `AND`, `OR` and `NOT` in `IF` and
   integer assignments, truth tests such as `IF GT% THEN`, elements as
   operands, `MOD`, `\` and `*` by a variable, the integer functions and
   negative literals.
3. **f32 on the CPU stack**, calling the core directly, with conversions
   where integers meet f32.
4. **Strings and functions** on the descriptor stack, and `DEF FN`.
5. **Removal** of the slot evaluator, its loader and the tags, and the
   split for long expressions.

## Census, 2 December 2026

The 35 distinct BASIC programs in the Baz, Tecos and Origo trees, 33 of
which compile, send 659 expressions to the general path. Caverns sends 77.

| Statement | Expressions | Largest content |
| --- | ---: | --- |
| `IF` | 193 | string relations 68, integer relations with logic 46, string relations with logic 30, a scalar alone 11 |
| `LET` (f32) | 112 | f32 51, integers 34 |
| `FOR` | 82 | integer literals and scalars 72 |
| `DIM` | 63 | bounds |
| `PRINT` | 53 | an integer scalar 29 |
| `LET$` | 52 | string functions and elements |
| `LET%` | 41 | f32 operands 20 |
| `READ` | 30 | elements |
| other | 33 | |

## Progress

Integer conditions, step 2's first part: relations, `NOT`, `AND`, `OR`
and `XOR` in `IF` and integer assignments, and truth tests such as `IF
GT% THEN`. Caverns now sends 60 expressions to the general path, was 77;
its general `IF`s fell from 34 to 17, and the game is 1,095 bytes
smaller.

Then elements of integer arrays, `\` by any divisor and `MOD`, which
complete step 2's integer forms but a product of two variables, the
integer functions and negative literals. Caverns stays at 60: its one
compound condition with elements is 24 records, past the limit.

## Step 3, first part: f32 assignments

[f32let.asm](../src/compiler/f32let.asm) compiles an assignment to an f32 variable
whose value has f32 and integer scalars, numeric literals, `+ - * /`,
negation and brackets, without slots. A right operand goes to the binary
helper, `F32BIN`, by its address: a variable's cell, or a temporary for a
literal, whose f32 bytes the compiler already has, or an integer, which
`I16F32` promotes. A left operand is copied to a temporary first.
Temporaries are four bytes each at the slot arena's base; no slot is
tagged and `evalTop` does not move, so the string collector never sees
them. `X = X op b` works on `X` in place. `F32BIN` loads and checks both
operands as before, so results and errors are the same, except which of
two errors comes first when a variable holds a value no BASIC value is,
which only `POKE` can make.

| Statement | Before | Cycles | After | Cycles |
| --- | ---: | ---: | ---: | ---: |
| `X=Y+Z` | 80 | 2,420 | 43 | 1,681 |
| `T=T+Y` | 80 | 2,616 | 19 | 1,749 |
| `X=Y+1` | 71 | 2,215 | 60 | 1,641 |
| `X=Y*Z` | 80 | 3,958 | 80 | 3,219 |
| `X=Y+Z*W` | 120 | 5,937 | 108 | 4,904 |

Then the functions of one f32, `SGN`, `INT`, `ABS`, `SQR` to `ATN` and
`RND`, and `^`: the operand goes to a temporary and the expression path's
own call works on it there. `X=2+INT(RND(1)*20)` goes from 1,151 bytes
and 17,209 cycles to 491 and 14,955. `^` never works in place, since
`MF_POW` makes no promise to leave its operand alone when it traps.

Relations, `NOT`, `AND`, `OR`, `XOR`, `\` and `MOD` follow, each the
expression path's call on a temporary: `F32CMP`, `F32LOG` and `F32IDM`,
with `JP C` to the DIVISION BY ZERO hook. An integer target stores
through `F32I16`, as `exprInt` does, so what the range pipeline cannot
prove, such as `A%=B%*C%+D%`, still leaves the slots. An `IF` whose
condition is an f32 value tests it in its temporary: a relation's -1 or
0 by `OR A` on its top byte, anything else by its exponent's bits, as
`tryIf` does, then `JP Z` to the false branch. `IF Y<Z THEN` goes from
1,943 cycles to 1,173; `A%=Y*2+1` from 5,980 to 5,213.

`fXpr`'s callers, `FOR`'s start, limit and step, `ON`, `CALL` and
`POKE` arguments, an `IF` value alone and an f32 element's value, take
the same code through `f32Xpr`: temporary k is slot k's payload, so the
value is left in slot 0 as an f32, which is what `fXpr` gives them,
since it makes a word result f32 too. A value alone is copied there, an
f32 variable through the loader, which checks it.

Bytes are the statement's in a complete program, the statement marker
included. The saving, about 740 cycles a statement, is the slots: the
rest is `F32BIN`, which loads, checks and stores both operands each time.
Chaining operations in the core's registers is the next step.
[qualify-f32-fuzz.mjs](../tools/qualify-f32-fuzz.mjs) compiles random
programs of 40 such assignments, with overflow and division by zero
trapped, with both compilers; with the functions and `^` in its
programs too, every one prints the same.


## One pipeline for numbers

[pipe.asm](../src/compiler/pipe.asm) is now the only front end for a numeric
value. An assignment, an `IF`, a `PRINT` item and a statement's argument
record the value once, integer and f32 steps alike: word literals as
words, other literals' f32 bytes in a pool of eight. Then:

- every step an integer: the range pipeline's rewrites, analysis and
  checks, and code in `HL` or `C:HL`;
- else, or when that cannot prove it: the f32 code, on the recording
  taken again without the rewrites, which re-associate and so are exact
  for integers alone.

It replaces six front ends (`rngLet`, `rngIf`, `rngPnt`, `f32Let`,
`f32If`, `f32Xpr`) and `intcomp`'s assignment and `IF` paths. What the
integer path did better, it does now too:

- **A product of two values** is `I16MUL`'s, which traps a product past
  a word, where the step is narrowed: stored in an integer, or an
  operand of `\`, `MOD`, `AND`, `OR`, `XOR`, `NOT` or a subscript.
  Elsewhere the product may pass a word, and the f32 code takes it.
- **`/` stored in an integer**, from integer operands, is `I16DIV`'s,
  rounded down as the store rounds the f32 quotient, which for words is
  the exact quotient's floor.
- **An order with a literal** turns the literal's sign bit at compile
  time, four bytes less a comparison.
- **-32768** is a word: negating the literal 32768 records it so.

An integer value for an f32 target or a statement's argument is computed
as a word and promoted, a constant as its f32 bytes and a lone variable
from its cell. `PRINT` of an f32 value computes it in a temporary.

The window is now 40 steps. Over the 35 programs, of the expressions the
recorder takes, 96% have at most 8 steps and 99% at most 23; the longest
is 39, a ten-way comparison in `CAVBASIC.BAS`, and Caverns' longest is
23. Past the window, `?FORMULA TOO COMPLEX` comes with the slot path's
removal.

The census is 326 expressions, was 335: all strings, arrays, `INKEY$`
and `INP`. No program grows; Caverns is 227 bytes smaller and
`CAVBASIC.BAS` 316, from conditions that now fit the window.

## Arrays

Every numeric element now goes through the pipeline, as a value, as an
assignment, `READ` or `INPUT` target, and as a `DIM` item.

- **Integer arrays with one integer subscript** keep the range
  pipeline's `AR_ONE`: the subscript as a word, its address, its value.
- **Any other element**, of an f32 array or of more than one subscript,
  is recorded as `RG_ELG`, its kind and count in the operation byte, and
  the f32 code computes it: each subscript in its own temporary, floored
  to a word there by `AR_SUB` as soon as it is complete, as the
  expression path does, so errors come in the same order; a literal is
  stored as its word. Then `AR_ADR`, with the temporaries as its
  subscript slots, and the value promoted or copied into the first.
- **Targets and `DIM`** take the same code to `AR_ADR`, pushing the
  address, or to `AR_DIM`. An integer element whose value is an integer
  proven to fit stores it straight from `HL`, so `intcomp`'s element
  assignments are gone too.

The census is 250, was 326: strings, `INKEY$`, `INP` and `VARPTR`. Every
program is smaller: Caverns by 84 bytes, BOUNCE by 91.

## Strings

Strings now go through the same recording and the f32 code: literals,
variables, elements, `INKEY$`, `+`, the relations and the functions
`LEN`, `ASC`, `VAL`, `CHR$`, `STR$`, `HEX$`, `LEFT$`, `RIGHT$`, `MID$`
and `STRING$`, in assignments, `IF`, `PRINT` and every value `fXpr`
takes.

- **Temporaries.** A string temporary is its stack place's slot
  payload, as a number's is, so the string module's entries take it as
  they took a slot.
- **The collector.** Before any call that may make a string, the code
  tags each live place, 1 for a string and 2 for anything else, and
  moves the slot top past them, so the collector sees exactly the
  strings still needed. `RST 5` frees them after the statement.
- **Byte arguments.** `CHR$`, the counts of `LEFT$`, `RIGHT$`, `MID$`
  and `STRING$` are floored and checked as each completes, `ILLEGAL
  QUANTITY` past 255, so errors come in the same order; a literal to
  255 is stored as its word.
- **Types.** A string where a number belongs, or the reverse, is still
  `TYPE MISMATCH`, found while recording.

The census is 10, was 250: `REG`, `INP` and `VARPTR`, step 4's. The
corpus is 9,322 bytes smaller: Caverns by 1,354, BOUNCE by 754.

## Functions and statement operands

The last forms the general path took:

- **`FN`.** A call records `RG_FN`, its argument a number; the code
  calls `FN_CALL` with the argument in a temporary. A `DEF` body
  compiles through the same pipeline into its own region of
  temporaries, past the main program's deepest and every earlier
  body's, so a call inside an expression leaves the caller's
  temporaries alone.
- **`PEEK`, `INP`, `POS`, `FRE`, `ERR`, `ERL` and `VARPTR`** are
  recorded as functions, `RG_SFN`, and computed into a temporary as an
  f32. `VARPTR` takes a variable or an element; `REG("x")` is the word
  in the support block, `RG_REG`, a byte register or the carry masked
  with `AND`.
- **Statement operands.** `POKE`'s address, `OUT` and `WAIT`'s bytes,
  `TAB`, `SPC` and `CALL`'s register arguments take one route, `pArg`: a
  whole number alone is `LD HL,n` or `LD A,n`; a value the range
  pipeline proves a word is computed in `HL`, a byte then checked for
  `ILLEGAL QUANTITY`; anything else is f32 code and `F32ADR` or
  `F32I16`.
- **Too complex.** `RGRECS` holds 40 records. A longer expression, or
  more than eight fractional literals, is `?FORMULA TOO COMPLEX`: twenty
  terms are 39 records, twenty-one too many. The longest expression in
  the 35 programs is 39.

Literal assignments, which `LET` used to special-case, now come out of
the pipeline byte for byte the same.

## The slot path removed

With the census at zero, the slot evaluator went:

- **The callbacks only record.** `xpAtom`, `xpReduce` and the bracket
  callbacks jump straight to their `rg` versions; the parser no longer
  tracks a peak depth or calls back after each function argument.
- **Errors at the source.** `pRec` turns the parser's status into its
  error. `pLet`, `pIf`, `pPrint`, `pXpr`, `pArr` and `pArg` raise
  `SYNTAX`, `TYPE MISMATCH` or "Not implemented" themselves, in the
  order the slot path did, instead of returning to `xpRun`.
- **One `PRINT`.** `pPrint` takes every item; a lone variable or
  literal is its leaf case: an f32 shown from its cell, a fractional
  literal from a copy of its f32 after the code, a string variable from
  its descriptor and a string literal inline after `RST 3`. A whole
  number goes to the integer printer.
- **Gone:** `xpRun`, `exprLet`, `exprPnt`, `exprInt`, the slot atoms,
  operators and functions in `exprcomp`, `wordcomp`, `mathcomp`,
  `strexpr` and `callcomp`, `STR$(V%)`'s slot form, `nPrint`, `vPrint`,
  `nGetLit`, and the workspace only they used, `XPTYPES` among it, 256
  bytes.

What stays of the arena is the temporaries: a temporary is a slot's
payload, and the string collector still finds live strings by their
tags below the slot top.

| | Before step 4 | After |
| --- | ---: | ---: |
| `BAZC.COM` | 19,968 | 17,792 |
| Source lines | | 2,472 fewer |

Every program in the corpus compiles; their total is 88 bytes smaller
than after step 3. The compiler's workspace, at `BSSBASE`, follows the
smaller code down from `$6B00` to `$5E00`, so the line and symbol tables
above it have 3.25 KB more room. Two-subscript elements in integer code
later moved it up to `$5F00`.

What remains for later: the console's `NUMLIT` and `PUBNUM` entries,
which only slot code called, are still in every program's runtime.
They sit in the console's fixed entry table, so removing them is a
runtime change of its own.
