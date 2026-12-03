# LIFE: the largest-array demo

`examples/LIFE.BAS` runs Conway's Game of Life on the TMS9918 in 40-column
text mode, yellow on black. The field is a torus of 80 x 48 cells. Each
character shows a 2 x 2 block of cells, using one of 16 patterns loaded into
characters 0 to 15. The program holds two integer arrays of 82 x 50 cells,
`a%` and `b%`: the field with a border all round, so that every cell has
eight neighbours. Together they come to 16,400 bytes. R starts again from a
new random field and Q gives the display back and prints the number of
generations.

![LIFE after three generations](life.png)

It claims the display through ROM 3's video service, via `CALL`, and so
needs a Tecos with the BF40h entry; the harness's pinned Tecos predates it.

## Running it

```bash
node tools/run-life.mjs TECOS [GENE11.8NS] [PNG-DIR]
```

This boots the Tecos checkout's emulator with the TMS9918 and the matrix
keyboard, runs LIFE under BAZ and compiled by BAZC, times each generation,
checks that Q gives the display back, and with a directory saves each screen
as a PNG. `BAZ_DIST` names the directory holding BAZ.COM, BAZC.COM and
BAZC.RTL; `WAYS` picks `bazc`, `baz` or both.

## Speed

Cycles for one generation, and seconds at 4 MHz. Both ways show the same
screen after the same generations:

| | Cycles | Seconds |
| --- | ---: | ---: |
| BAZ, interpreted | 285.7M | 71.4 |
| BAZC, before this work | 197.6M | 49.4 |
| BAZC, now | 24.2M | 6.05 |

Compiled LIFE is 11.8 times as fast as interpreted. At first it was only
1.4 times as fast: integer code fell back to the general path for every
two-subscript element, every byte argument and every statement record.
The changes:

- **Two-subscript integer elements.** `a%(x, y)` with two integer
  subscripts is an integer pipeline step, `RG_E2`. Its code is the two
  subscripts in DE and BC and a call to `AR_TWO`, which answers an array
  already made with two subscripts, both inside their bounds. It keeps the
  subscripts in registers, checks them against the block and forms the
  product by the second subscript's bits when that is a byte. Anything else
  goes to `AR_ADR`, which makes the array or raises the error.
- **Byte arguments.** `OUT 190, tl% * 8 + ...` compiles its argument as
  integer code, checks the high byte and passes the low byte.
- **NEXT.** When the newest frame is an integer `FOR` with a positive
  step, `NEXT` adds, stores and tests without searching the frames.
- **Line records.** A line's first statement records its line with
  `LD HL,line` and `LD (RT_CTX),HL`, 26 cycles; later statements record
  nothing (see [source-context.md](source-context.md)).

The compiler grew past its workspace, so `BSSBASE` moved from `$5E00` to
`$5F00`.

AR_TWO is still about half the compiled program's time, most of it the
multiplication by the second subscript.
