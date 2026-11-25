# TEDP, the paged TED

`TEDP.COM` is TED with its document kept on the card. TED holds the whole
file in RAM, so a file must fit the text arena, about 27 KB with the shell
resident. TEDP reads the file in place and keeps only what you type in RAM,
so a document can be as large as 65,535 bytes. Its keys, screen, search,
Save, build and run cycle, session and project files are TED's: it is built
from the same sources.

```
A>TEDP [NAME.EXT [LINE]]
```

To use it in TED's place, copy it to `TED.COM`: F5, F9 and F3 chain `TED`.

## How it keeps the document

`ted/src/pdoc.asm` gives TED's document calls (`DOCREABY`, `DOCREASP`,
`DOCREARA`, `DOCMATLI`, `DOCSPL` and the rest) over a piece table:

- The file stays as it is, open for reading. Records come in four at a time
  into four 512-byte page slots, the slot read longest ago replaced.
- Typed text goes into the added-text buffer in RAM. Typing in one place
  grows one piece.
- A piece names its source, the file or the added text, a start and a
  length. A splice splits at most two pieces and adds at most two; the table
  holds 400.
- The last span read is kept, so a read of the next byte is a subtraction
  and an add, about the cost of TED's gap buffer.

Loading checks every byte as TED does but copies none: the file is the
document's one piece. Save is TED's own: `NAME.$$$` written from the
pieces, then the renames. The saved file then becomes the one piece, and
the added text is emptied.

A document is at most 65,535 bytes, since offsets are 16-bit as in TED.
The added text has the rest of the arena, about 23 KB with the shell
resident; when it or the piece table is full, TEDP says `Full`, as TED does,
and a Save empties both.

## Memory

TEDP keeps TED's workspace at 2400h. Its document code follows the workspace
(`PDSIZE`, 2.5 KB), the screens come after it, and the arena starts at
3FEAh: the pieces, the four page slots, then the added text.

## Speed

Guest seconds at 4 MHz on TEC-OS with the shell:

| Step | 36 KB, 750 lines | 48 KB, 1,000 lines |
| --- | ---: | ---: |
| Open | 12.2 | 15.2 |
| A key typed | 0.05 | 0.05 |
| ^F to a match near the end | 34.2 | 45.8 |
| Save | 23.3 | 30.7 |

The open is TED's loader, which checks every byte. The find is TED's search,
one match test per position, then the cursor's walk to the match; TEDP
searches each span for line ends with `CPIR` where TED reads byte by byte.
Save writes one card sector per 128-byte record, as TEC-OS writes today.

Typing 600 bytes into one line of a 19 KB file takes TED 84.3 s and TEDP
89.0 s: each key redraws the line, which grows as it is typed, in both.

Each key on its own, in guest milliseconds, from `ted/test/feelos.mjs` on a
source file of 640 lines, 19 KB, and for TEDP 1,150 lines, 34 KB; the median,
and the slowest in brackets:

| Key | TED, 19 KB | TEDP, 19 KB | TEDP, 34 KB |
| --- | ---: | ---: | ---: |
| A character typed in a line | 48 (98) | 52 (55) | 52 (55) |
| Left or right | 27 (30) | 27 (30) | 27 (30) |
| Down, scrolling | 84 (95) | 84 (215) | 84 (217) |
| Up, scrolling | 79 (86) | 89 (117) | 90 (118) |
| Enter in the middle of the file | 863 | 742 | 726 |

The slowest Down in TEDP is the one that reads the next four records from
the card. Enter redraws every row below the cursor, in TED as in TEDP.

## Tests

TEDP passes TED's suites, `loados`, `saveos` and `langos`; loados' file
too big for TED opens whole in TEDP. `ted/test/bigos.mjs` edits a 36 KB
file at its top and near its end, saves, checks the file byte for byte,
edits and saves again with no `$$$` or `BAK` left, and types 600 bytes in
one place. `CASE=big-edit-save` or `CASE=big-typing` runs one case.

```sh
tools/build-ted.sh --paged
TECOS=../tec-os node ted/test/bigos.mjs dist/TEDP.COM
```
