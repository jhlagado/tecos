# LIFE

`examples/LIFE.BAS` runs Conway's Game of Life on the PICO9918 in Graphics I.
The field is 16 x 12 cells, one to each 8 x 8 tile, with a dead edge. Live
cells are yellow, the wall is blue, and a title and a generation counter
are drawn in white. The random first field is drawn as it is made, and
each generation is drawn as it is worked out. R starts again from a new
random field; Q gives the display back and prints the number of
generations.

![LIFE after four generations](life.png)

The field is held in two integer arrays, `a%` and `b%`, each a row of 18
cells for each of 14 lines: the 16 x 12 field with a dead cell at each end
and a dead line above and below, so that every cell has eight neighbours.
The arrays take turns as this generation and the next. For each cell,
`l%`, `m%` and `r%` are the sums of the columns left of, at and right of
it, three cells each, so their total counts the cell and its eight
neighbours: 3 means the cell lives, 4 that it stays as it is.

The program uses the Tecos ROM services through `CALL`: service 3 claims
the display and gives it back, service 17 gives each character's rows for
the font, and the PICO console's entries set the VDP's registers, fill
VRAM and copy RAM to it. It needs a Tecos with the BF40h entry and ABI 5.2
or later; the harness's pinned Tecos predates both.

## Running it

Interpreted, `BAZ LIFE`; compiled, `BAZC LIFE` and then `LIFE`.

```bash
node tools/run-life.mjs TECOS [GENERATIONS] [PNG-DIR]
```

This boots the Tecos checkout's emulator with the TMS9918 and the matrix
keyboard, runs LIFE under BAZ and compiled by BAZC, times the first
generation and each one after it from the counter on the screen, checks
that Q gives the display back, and with a directory saves each screen as a
PNG. `BAZ_DIST` names the directory holding BAZ.COM, BAZC.COM and
BAZC.RTL; `WAYS` picks `bazc`, `baz` or both.

## Speed

Cycles for one generation, and seconds at 4 MHz, on Tecos `43b940c`'s
starter card:

| | Before | Cycles | Seconds |
| --- | ---: | ---: | ---: |
| BAZ, interpreted | 7,388,253 | 3,750,764 | 0.94 |
| BAZC, compiled | 683,686 | 532,282 | 0.133 |

The targets are a generation a second interpreted and ten a second
compiled; BAZ meets its target, and BAZC is at about seven and a half.
In BAZ, a decimal literal is converted once, the first time it runs,
and integer sums, array subscripts that are sums, `IF` comparisons and
byte arguments stay 16-bit words. In BAZC, an integer `FOR`'s start
and limit are words, with no f32 work; the rest of a compiled
generation is mostly the array element lookup, `AR_ONE`, about a
quarter, and `NEXT`, about a fifth, each a runtime call per cell.

## Four cells to a tile

`examples/LIFE2.BAS` is the same demonstration at twice the resolution:
the same 16 x 12 tiles, each now holding a 2 x 2 block of cells, so the
field is 32 x 24 cells. Characters 0 to 15 are the sixteen ways a tile's
four cells can be alive, each cell a 3 x 3 square of dots; bit 0 is the
top left cell, bit 1 the top right, bit 2 the bottom left and bit 3 the
bottom right. Character 16 is the wall.

![LIFE2 after four generations](life2.png)

A generation is worked out a tile at a time, two cell lines at once.
For each column, the sum over the tile's two cell lines and the line
above, and the sum over the two lines and the line below, slide along
the row, so each tile reads eight new cells for its four, and its
four new states are gathered into the character, bottom right first,
for a single `OUT`. Each cell still has 3 meaning it lives and 4 that
it stays as it is.

```bash
LIFE=examples/LIFE2.BAS node tools/run-life.mjs TECOS [GENERATIONS] [PNG-DIR]
```

| | Cycles | Seconds |
| --- | ---: | ---: |
| BAZ, interpreted | 12,252,785 | 3.06 |
| BAZC, compiled | 1,420,645 | 0.355 |

Four times the cells costs about three and a quarter times as long
interpreted and two and two thirds compiled; compiled LIFE2 is 8.6
times as fast as interpreted.
