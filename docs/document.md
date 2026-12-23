# TED's document

TED keeps its document on the card. It reads the file in place and keeps
only what you type in RAM, so a document can be as large as 65,535 bytes,
past the RAM the shell leaves. Until 25 November 2026 TED held the whole
file in a gap buffer in RAM, about 27 KB at most with the shell resident;
this editor was built beside it for a time as `TEDP.COM`, and the gap buffer
was then retired.

## How it keeps the document

`ted/src/pdoc.asm` gives the document calls (`docReaBy`, `docReaSp`,
`docReaRa`, `docMatLi`, `docSpl` and the rest) over a piece table:

- The file stays as it is, open for reading. Records come in four at a time
  into four 512-byte page slots, replacing slots in round-robin order on a miss.
- Typed text goes into the added-text buffer in RAM. Typing in one place
  grows one piece.
- A piece names its source, the file or the added text, a start and a
  length. A splice splits at most two pieces and adds at most two; the table
  holds 400.
- The last span read is kept, so a read of the next byte is a subtraction
  and an add, about the cost of the gap buffer it replaced.

Loading checks every byte, then reopens a nonempty file for random reads.
If the reopen fails, TED returns to the prompt with `EDIT error 05`.
Save writes and closes `NAME.$$$`, then opens it for reading before either
rename. If that open fails, TED reports `Save failed 17` and keeps the
original file and the edits so the save can be tried again. After a good
save, the installed file becomes one piece and the added text is emptied.
An empty document needs no backing piece.

A document is at most 65,535 bytes, since offsets are 16-bit; a longer file
is refused at open with `EDIT error 04`. The added text has the rest of the
arena. The space available depends on the display and the memory left by
Tecos. When the arena or piece table fills, TED says `Full`. Save to make
room for more edits.

## Memory

`TED.COM` holds only code and initialised data, end to end from 0100h: the
resident code and data, then the document code with the moved rows
(`rowmove.asm`), the selection and clipboard (`sel.asm`) and the editing keys
(`edits.asm`), then the start-up overlay. The overlay runs once in the
space that holds the wanted screen after startup. The row flags, screen
state and workspace follow. The piece table starts at `TEXTBASE`, followed
by four file pages and the added text. The upper limit of the added text
is `TexLim`. The private stack occupies the 256 bytes below BDOS.

On Tecos ABI 6.11 and later, TED writes each changed row to the display
with `TN_ROW`. Bit 7 marks selected cells. ABI 6.12 also places the cursor
with a zero-length write. TED probes the service after the F5 wait so the
probe cannot move the prompt over the program's output.

When the service is unavailable or probing is disabled, TED keeps a second
screen immediately below the stack. It compares the wanted and shown rows
and sends the differences through BDOS function 6. The second screen takes
1,920 bytes. With row writes those bytes are available for edits.

`ram.asm` defines the layout and `dist/ted.sym` holds the addresses.
TED clears memory from the end of the image to `TEXTBASE` before use.

## Speed

Guest seconds at 4 MHz on Tecos ABI 6.12 with the 80-column VDP.
The speedos test uses 63,992 bytes of LF text, 1,333 lines, converted
to CRLF on the card.

| Step | Seconds |
| --- | ---: |
| Open | 12.26 |
| A key typed near the end | 0.04 |
| ^F to a match near the end | 9.79 |
| ^F with a prefix common to many lines | 12.25 |
| Save after edits near both ends | 19.64 |

Forward search counts line feeds while each page is in memory. For a
distant match, TED uses that count to place the cursor on screen without
reading the intervening pages again. If a read fails, TED discards the
count and lets the usual screen layout find the row.

Save writes each full 128-byte record straight from a span when possible.
If it crosses a page or piece boundary, TED assembles it in the DMA buffer.
Only a short final record needs ^Z padding. Reading the original file and
writing the temporary file account for most of the time.

Typing 600 bytes into one line of a 19 KB file takes 89.0 s, and took the
gap-buffer TED 84.3 s: each key redraws the line, which grows as it is
typed.

Each key on its own, in guest milliseconds at 40 columns, from
`ted/test/feelos.mjs` on a source file of 640 lines, 19 KB; the median, and
the slowest in brackets. The gap-buffer TED is beside it, and the piece
table before rows were moved (`444cf3e`):

| Key | Gap buffer | `444cf3e` | Now |
| --- | ---: | ---: | ---: |
| A character typed in a line | 48 (98) | 52 (55) | 52 (56) |
| Left or right | 27 (30) | 24 (28) | 24 (29) |
| Down, scrolling | 84 (95) | 84 (161) | 84 (161) |
| Up, scrolling | 79 (86) | 91 (118) | 92 (118) |
| Enter on the bottom row | 863 | 742 | 160 |
| Enter in mid-screen | | 318 | 94 |
| Joining two lines in mid-screen | | 345 | 144 |
| Page Down, Page Up | | | 1,236, 1,437 |

The slowest Down is the one that reads the next four records from the card.
An edit that adds or takes away a line moves the rows below it with one
line insert or delete on Tecos's console, `ESC [ L` or `ESC [ M`, and
renders only the rows that changed (`ted/src/rowmove.asm`); Enter on the
bottom row scrolls the picture a line the same way. A page repaints all
23 text rows, which is the cost of rendering them.

## Tests

`loados` opens a 64,000-byte file whole and refuses one past 65,535 bytes.
`ted/test/drawos.mjs` runs 407 keys of edits in mid-screen, on the bottom
and top rows and at the end of the file on a reference TED and on the one
built, and every screen must be the reference's; the reference is a COM or
a git revision, as `node ted/test/drawos.mjs 444cf3e dist/TED.COM`.
`ted/test/bigos.mjs` edits a 36 KB file at its top and near its end, saves,
checks the file byte for byte, edits and saves again with no `$$$` or `BAK`
left, and types 600 bytes in one place. `CASE=big-edit-save` or
`CASE=big-typing` runs one case.

```sh
tools/build-ted.sh
TECOS=../tecos node ted/test/bigos.mjs dist/TED.COM
```
