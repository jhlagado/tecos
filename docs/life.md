# LIFE

`examples/LIFE.BAS` runs Conway's Game of Life on the PICO9918 in Graphics I.
The field is 32 x 24 cells with a dead edge, four cells to each 8 x 8
tile: 16 x 12 tiles, each holding a 2 x 2 block. Live cells are yellow
3 x 3 squares, the wall is blue, and a title and a generation counter
are drawn in white. The random first field is drawn as it is made.
Each generation is drawn on a second screen, the one not shown, and then
shown at once, so it never appears half done. R starts again from a new
random field; Q gives the display back and prints the number of
generations.

![LIFE after four generations](life.png)

Characters 0 to 15 are the sixteen ways a tile's four cells can be
alive: bit 0 is the top left cell, bit 1 the top right, bit 2 the bottom
left and bit 3 the bottom right. Character 16 is the wall.

A field is a row of 34 cells for each of 26 lines: the 32 x 24 field
with a dead cell at each end and a dead line above and below, so that
every cell has eight neighbours. One integer array, `a%`, holds two
fields, and they take turns as this generation and the next: `f%` is
where this one starts and `nf%` the next. Reading from one and writing
to the other with subscripts offset by `dd%`, the difference, lets one
copy of the code make every generation, so the program is 39 lines.

A generation is worked out a tile at a time, two cell lines at once.
For each column, the sum over the tile's two cell lines and the line
above, and the sum over the two lines and the line below, slide along
the row, so each tile reads eight new cells for its four. A cell's
count, itself and its eight neighbours, is three of those sums: 3 means
the cell lives, 4 that it stays as it is. The tile's four new states
are gathered into its character, bottom right first, for a single
`OUT`.

The screen is double buffered: Graphics I's name table can be at
&H1800 or &H1C00, chosen by VDP register 2, and both hold the wall, the
title and the keys. The generation into the second field is drawn at
&H1C00 and the one into the first at &H1800; each is shown, with its
count, when it is done. Drawing on the hidden screen costs no more than
drawing on the shown one, so a generation takes as long as it did.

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
BAZC.RTL; `WAYS` picks `bazc`, `baz` or both; `LIFE` names another
program to run the same way.

## Speed

Cycles for one generation, and seconds at 4 MHz, on Tecos `43b940c`'s
starter card:

| | Cycles | Seconds |
| --- | ---: | ---: |
| BAZ, interpreted | 12,262,642 | 3.07 |
| BAZC, compiled | 1,331,942 | 0.333 |

Compiled LIFE is 9.2 times as fast as interpreted.

From the command to the first generation on the screen takes 10.5 s
under BAZ and 3.5 s compiled. Of BAZ's, 3.4 s is loading BAZ.COM: the
ROM reads the card a bit at a time, at about 10 KB a second. Reading
and tokenising LIFE.BAS takes about 0.9 s more, the font and the two
screens about 1 s, and the random field 2 s, with one `RND` for each tile.
The font is loaded from space to Z, all the text needs. In BAZ, a decimal
literal is converted once, the first time it runs, and integer sums,
array subscripts that are sums, `IF` comparisons and byte arguments stay
16-bit words. In BAZC, an integer `FOR`'s start and limit are words,
with no f32 work; the rest of a compiled generation is mostly the array
element lookup, `AR_ONE`, and `NEXT`, each a runtime call.
