# TED's document

TED keeps its document on the card. It reads the file in place and keeps
only what you type in RAM, so a document can be as large as 65,535 bytes,
past the RAM the shell leaves. Until 25 November 2026 TED held the whole
file in a gap buffer in RAM, about 27 KB at most with the shell resident;
this editor was built beside it for a time as `TEDP.COM`, and the gap buffer
was then retired.

## How it keeps the document

`ted/src/pdoc.asm` gives the document calls (`DOCREABY`, `DOCREASP`,
`DOCREARA`, `DOCMATLI`, `DOCSPL` and the rest) over a piece table:

- The file stays as it is, open for reading. Records come in four at a time
  into four 512-byte page slots, the slot read longest ago replaced.
- Typed text goes into the added-text buffer in RAM. Typing in one place
  grows one piece.
- A piece names its source, the file or the added text, a start and a
  length. A splice splits at most two pieces and adds at most two; the table
  holds 400.
- The last span read is kept, so a read of the next byte is a subtraction
  and an add, about the cost of the gap buffer it replaced.

Loading checks every byte but copies none: the file is the document's one
piece. Save writes `NAME.$$$` from the pieces, then renames. The saved file
then becomes the one piece, and the added text is emptied.

A document is at most 65,535 bytes, since offsets are 16-bit; a longer file
is refused at open with `EDIT error 04`. The added text has the rest of the
arena, about 23 KB with the shell resident; when it or the piece table is
full, TED says `Full`, and a Save empties both.

## Memory

The workspace is at 2400h. The document code follows the workspace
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

The open checks every byte. The find is one match test per position, then
the cursor's walk to the match, which searches each span for line ends with
`CPIR`. Save writes one card sector per 128-byte record, as TEC-OS writes
today.

Typing 600 bytes into one line of a 19 KB file takes 89.0 s, and took the
gap-buffer TED 84.3 s: each key redraws the line, which grows as it is
typed.

Each key on its own, in guest milliseconds, from `ted/test/feelos.mjs` on a
source file of 640 lines, 19 KB, and of 1,150 lines, 34 KB, beside the
gap-buffer TED on the smaller; the median, and the slowest in brackets:

| Key | Gap buffer, 19 KB | 19 KB | 34 KB |
| --- | ---: | ---: | ---: |
| A character typed in a line | 48 (98) | 52 (55) | 52 (55) |
| Left or right | 27 (30) | 27 (30) | 27 (30) |
| Down, scrolling | 84 (95) | 84 (215) | 84 (217) |
| Up, scrolling | 79 (86) | 89 (117) | 90 (118) |
| Enter in the middle of the file | 863 | 742 | 726 |

The slowest Down is the one that reads the next four records from the card.
Enter redraws every row below the cursor.

## Tests

`loados` opens a 64,000-byte file whole and refuses one past 65,535 bytes.
`ted/test/bigos.mjs` edits a 36 KB file at its top and near its end, saves,
checks the file byte for byte, edits and saves again with no `$$$` or `BAK`
left, and types 600 bytes in one place. `CASE=big-edit-save` or
`CASE=big-typing` runs one case.

```sh
tools/build-ted.sh
TECOS=../tec-os node ted/test/bigos.mjs dist/TED.COM
```
