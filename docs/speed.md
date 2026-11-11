# Writing fast programs

Baza's numbers are f32 values, and f32 arithmetic on a Z80 is slow: an
addition takes about 3,000 T-states, close to a millisecond at 4 MHz. A
game's inner loop wants to avoid it. These forms compile to short 16-bit
code with no f32 arithmetic at all.

## Integer variables

A name ending in `%`, or one made integer by `DEFINT`, holds a whole
number from -32768 to 32767. These statements are compiled as 16-bit code
when every operand in them is an integer variable, an element of an
integer array, or a whole number from 0 to 32767. An element has one
subscript, itself an integer variable or a whole number, as in `x%(i%)`:

| Form | Example |
| --- | --- |
| A copy | `x% = y%`, `x% = 20` or `t%(i%) = x%` |
| One addition or subtraction | `x%(i%) = x%(i%) + dx%(i%)` or `n% = n% - 1` |
| One multiplication or division | `a% = w% * 8` or `c% = x% / 16` |
| One `\`, `MOD`, `AND`, `OR` or `XOR` | `c% = x% MOD 8` or `f% = f% XOR 1` |
| An `IF` with one relation | `IF x%(i%) > 232 THEN 500` |
| `FOR` and `NEXT` on an integer variable | `FOR i% = 0 TO 3` |

A result outside -32768 to 32767 is ILLEGAL QUANTITY, as it is whenever a
value too large is stored in an integer. A quotient is rounded down, as
storing one in an integer always rounds it, so `-7 / 2` is -4.

Anything else still works but goes through f32: more than one operator,
an f32 variable, an array with two subscripts, a function. So a longer
calculation is faster as several short statements, and
`examples/BOUNCE.BAS` keeps its loop to these forms:

```basic
570 x%(i%) = x%(i%) + dx%(i%)
572 IF x%(i%) < 8 THEN 580
574 IF x%(i%) <= 232 THEN 590
580 dx%(i%) = 0 - dx%(i%): x%(i%) = x%(i%) + dx%(i%)
```

## Costs to know

Measured on the emulated TEC-1G, in T-states (4,000 is a millisecond):

| Operation | T-states |
| --- | ---: |
| `x% = x% + d%` | about 170 |
| `p% = a% * b%` | about 700 |
| `q% = c% / b%` | about 1,600 |
| `IF x% > 232 THEN` | about 160 |
| An integer element in one of those, `x%(i%)` | about 270 more |
| `NEXT` on an integer variable | about 900 |
| `NEXT` on an f32 variable counting in whole numbers | about 2,100 |
| `NEXT` on an f32 variable with a fraction in its step | about 4,100 |
| `y = d + 1` in f32 | about 3,000 |
| An array element read, `y = x(i)` | about 2,400 |
| `IF y >= 8 AND y <= 232 THEN` | about 3,600 |
| `CALL` with no arguments | about 400 |
| A `CALL` argument that is a whole number | about 50 |
| A `CALL` argument that is an integer variable | about 50 |
| A `CALL` argument that is an f32 variable | about 900 |

## Ports and memory

`OUT`, `POKE`, `TAB(` and `SPC(` take the same shortcut for their
arguments: a whole number, an integer variable or an integer element
alone is loaded directly, about 40 T-states for each. An argument with an
operator in it, or an f32 variable, costs about 2,000. So `out 190, y%`
is fast and `out 190, y% + 1` is not: work the value out into an integer
variable first.

## Calling machine code

A `CALL` argument written as a whole number, such as `de = 1`, is loaded
as a constant, and one that is an integer variable or element, such as
`a = y%(i%)`, is loaded directly. Any other argument is evaluated in f32
and converted, so inside a loop work it out into an integer variable
first.

## Compiling

The compiler writes its output a record at a time. On TEC-OS drive `A:`
every record goes straight to the card. Drive `B:` gathers them, so
compiling there, with `BAZA B:NAME`, is quicker.

## Against an interpreter

`bench/` holds programs that run unchanged under Baza and under Microsoft
BASIC-80, and `tools/bench-mbasic.mjs` times both on the emulated TEC-1G.
Integer code runs six to ten times as fast as the interpreter, loops,
`GOSUB` and strings two to three times, and f32 arithmetic about one and a
half times. The maths functions are a little slower than the
interpreter's.
