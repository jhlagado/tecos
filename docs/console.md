# Console

The console is one device at a time, chosen by the CP/M IOBYTE's `CON:`
field at `0003h`:

| IOBYTE CON: | Device | Keys from | Output to | Size, from `INFO` (`L` × `H`) |
| --- | --- | --- | --- | --- |
| `TTY:` (0) | Serial terminal | Serial | Serial | 0 × 0 (programs assume 80 × 24) |
| `CRT:` (1) | VDP | Matrix keyboard | VDP | 80, 40 or 32 × 24, by `CON` |
| `BAT:` (2) | CP/M batch | Reader (serial) | List (discarded) | 0 × 0 |
| `UC1:` (3) | GLCD | Matrix keyboard | GLCD | 21 × 8 |

A reset starts on `UC1:` when the GLCD answers and the matrix keyboard
is fitted, and on `TTY:` otherwise. `VDP.SVC`'s load takes the console unless
`UC1:` is in effect.
The CCP's `CON` command shows the console in use; `CON TTY`, `CON CRT`,
`CON BAT` and `CON UC1` (a colon may follow), or `CON VDP` for `CRT:` and
`CON GLCD` for `UC1:`, change it, as `STAT CON:=CRT:` or any program writing
the IOBYTE does. `CON CRT` and `CON VDP` load `A:VDP.SVC` first if it isn't
resident. After `CRT` or `VDP` a width, 80, 40 or 32, sets the
VDP's columns through the driver's table (`VDPWID`, version 3 of
the "VDP" record); warm boot keeps the width and loading the driver sets 40. Any other
width, a width after another name, or no VDP driver, and the command is
refused with nothing changed; but a line from `STARTUP.CMD` on a board with no
VDP passes quietly, as a service's line for an absent device
does, and a `:` line after it runs. The BIOS acts on a change at the
next console call: it clears and homes the new screen. `CRT:` or `UC1:`
without its display or the keyboard falls back to the serial terminal, so
there is always a console. The 20 × 4 LCD is never the console.

| Device | Direction | Present when | Status |
| --- | --- | --- | --- |
| FTDI serial, 4800 8N2 | in, out | always | Implemented |
| Matrix keyboard | in | the board's Matrix configuration switch (port 03h bit 0) is on | Implemented |
| ST7920 GLCD, 128 × 64 as 21 × 8 | out | the controller's busy flag clears and the matrix keyboard is fitted | Implemented, in the ROM |
| VDP, 80 × 24 text (TEXT80) | out | the card answers at ports BEh/BFh, the matrix keyboard is fitted and `VDP.SVC` is loaded | Implemented, `CON VDP 80` |
| VDP, 40 × 24 text | out | as above | Implemented, `CON VDP 40` |
| VDP, 32 × 24 Graphics I | out | as above | Implemented, `CON VDP 32` |
| HD44780 LCD, 20 × 4 | status only | always | Banner and mounted drives at cold boot; not a console device |

## Line input

The shell, ROM prompt and programs using BDOS function 10 share the line
editor. It consumes terminal key sequences without storing or echoing them.
At the shell prompt plain Up recalls older commands and Down newer ones,
just like Ctrl-W and Ctrl-N. Recall replaces the current partial line; down
past the newest gives an empty line. Bare CCP and program line input ignore
arrows. Other CSI and SS3 keys, including modified arrows, left, right,
Home and End, remain ignored.

A lone Escape is ignored. An Escape followed by `[` or `O` begins a sequence,
including when those characters were typed by hand. Enter or an editing
control ends an incomplete sequence through its usual handler. Raw BIOS
and BDOS character-input calls still return the original key bytes, so
editors and games can handle arrows themselves.

## Video terminal

On the serial terminal, output is passed through unchanged and the terminal
program on the PC does its own interpretation. On a video display Tecos
interprets this subset:

| Bytes | Effect |
| --- | --- |
| 20h–7Eh | Character at the cursor; wraps at the right edge |
| CR, LF, BS | Column 0; next line, scrolling at the bottom; left one column |
| HT | Next multiple of 8 |
| FF | Clear the screen and home the cursor |
| `ESC [ n A`, `B`, `C`, `D` | Cursor up, down, right, left n (default 1), clamped |
| `ESC [ r ; c H`, `f` | Cursor to row r, column c, 1-based |
| `ESC [ J`, `ESC [ 2 J` | Clear to the end of the screen; clear the screen. `ESC [ 1 J`, or any parameter but 2, also clears to the end of the screen |
| `ESC [ K` | Clear to the end of the line. `ESC [ 1 K` and `ESC [ 2 K` do the same: any parameter clears to the end of the line |
| `ESC [ 7 m`, `ESC [ 0 m` | Reverse video on; off |
| `ESC [ n @`, `ESC [ n P` | Insert n blanks, or delete n characters, at the cursor; the rest of the line moves |
| `ESC [ t ; b r`, `ESC [ r` | Scroll region rows t to b; the whole screen; the cursor goes home |
| `ESC [ n L`, `ESC [ n M` | Insert or delete n lines at the cursor row within the scroll region; the rows below it move, and the cursor goes to column 1 |

A line feed at the bottom of the scroll region scrolls the region; below the
region it stops at the last row. The region resets to the whole screen when
the console changes and at warm boot.

Other escape sequences are read and ignored. `VTOUT` drops output bytes 7Fh to
FFh. A cell holding 80h–FFh shows the reverse image of 00h–7Fh. The cursor is the reverse image of the cell under it. It
is drawn while a program waits for a key, through BIOS `CONIN` or by polling
BIOS `CONST` (as BDOS functions 6 and 11 do), and removed by the next output,
so output never pays for redrawing it. The BDOS's own check for `^S` during
output does not draw it.

Insert and delete move whole rows inside the display. On the VDP a row
is read and written back as one block of VRAM transfers, so inserting a
character near the start of an 80-column line costs a few thousand T-states
instead of a redraw.

Moving rows (line insert and delete, and scrolling) takes longer than one
video frame, so on the VDP it is done out of sight. The card's VRAM
holds two name tables (`1000h` and `2000h` at 80 columns, `0800h` and `0C00h`
otherwise). The first move after the screen was last shown is built in the
hidden table, copying the rows that do not move; later output goes there too.
The hidden table is shown, by one write to register 2, when a program asks
for a key through BIOS `CONST` or `CONIN`, which includes the BDOS's check for
`^S` after each character it prints. A second move before that shows the first
one first, so output is never more than one move behind. The effect is that a
scroll appears in one frame instead of sweeping down the screen. A character written in the last column leaves the cursor past
the edge; the line wraps only when another printable character follows, as
on a VT100, so a full-width line followed by CR LF does not leave a blank
line.

## Displays

The terminal reaches the display in use through a table of its routines, so
another display needs only those routines. `docs/services.md` has the rules.
Most TEC-1G boards have the GLCD, so its console is in the ROM; the VDP, a
TMS9918A-compatible video card such as the PICO9918, is a driver loaded from the
card (KD-485).

## GLCD

The GLCD's console is in the ROM. When the controller's busy flag clears and
the matrix keyboard is fitted, cold boot sets `CON:` to `UC1:` before the banner:
the banner, the volume list, DIAG's `R retry>` prompt if the card won't mount,
and the prompt all appear on its screen, with no file needed. Its 168
characters of text and its drawing state take 209 bytes of the BIOS's state,
so it costs no TPA pages. With no matrix keyboard the console stays on serial.
A terminal user on a GLCD board takes the console with `CON TTY`, or from cold
boot with the Matrix switch off.

The ST7920 runs in its extended instruction set with graphics on. The
driver keeps the 168 characters on screen and draws each 16-pixel graphics
word by composing the glyph rows of the two to four 6-pixel cells that
overlap it, so no 1 KiB pixel buffer is needed. The panel can't be read back,
so the driver takes it to show the text it keeps: writing a character redraws
the words its cell touches, and nothing when the cell already holds it;
scrolling moves the text and redraws, in each row, only the words with a
changed character, and a row cleared to its end has its blank words written
as zeros without composing them. A scroll of a screen of full rows, every word
changed, takes about 0.23 s at 4 MHz. Every access waits for the busy flag,
bounded at 256 polls; a byte the controller is not ready for by then is
dropped, not sent.

## VDP

The VDP's console is a driver, `VDP.SVC` on the starter card, at 80 columns,
40, or 32 in Graphics I. Its code, its table, its "VDP" record and its state
take three pages just below the BDOS entry; a board without a VDP loses
nothing. At cold boot the ROM records whether VRAM answers at ports BEh/BFh.
Its INIT hands the terminal its video routines through `TN_DRVR`, a service of
the table at `C003h`, and the terminal calls them directly, on the caller's
stack (see [rom-services.md](rom-services.md)). On a board with a VDP, the
matrix keyboard and no GLCD console, cold boot shows its banner and volumes on
the serial terminal and the 20 × 4 LCD, and a `STARTUP.CMD` line naming
`VDP.SVC` installs it at 40 columns and makes the VDP the console; with no
such line the console stays serial. `CON CRT:` and `CON VDP` load it too, and
show `VDP?` on the LCD if it can't, which a display taking over clears. On a
board with both displays the line passes over it quietly while `CON:` is
`UC1:`, which keeps the console, so it takes none of the services' stack room
(KE-200), and `CON VDP` then loads it and switches to it. Typed while `UC1:` is
in effect, `VDP.SVC` loads and gives way; loaded after `CON TTY`, it takes the
console. A board without a VDP refuses it, quietly from `STARTUP.CMD`, and one
without a matrix keyboard refuses it with `VDP.SVC?`, leaving nothing behind.
Warm boot keeps it; `UNLOAD`, when it is the lowest resident, removes it, and
the console goes back to `UC1:` where there is a GLCD console and to serial if
not.

A program can claim the VDP with `TN_VIDEO` whether or not the driver is
loaded: the claim needs only the cold probe. With no driver, the release
restores nothing, so a program that drew on the VDP leaves its picture there.

Under `SHELL.SVC`, `TYPE` and `DIR` use the display size, from `TN_INFO`, to pause
with `[more]` one line short of a full screen ([shell.md](shell.md)). With no
shell they list without pausing.

The display size is published in the table at `C003h` (the word at
`INFO`, service 0, returns columns in L and rows in H), so programs such as an editor can lay out
their screen without being rebuilt for each display.

The font is `format/font5x7.txt`, TEC Compact in the existing five-cell, eight-row encoding. The
ROM holds one copy, built from that file and packed four bytes a glyph, and the ROM's
GLCD console and the VDP's driver draw from it; the driver asks for each glyph it
loads with `TN_GLYPH`, service 17.

## Matrix keyboard

The key after Z gives `{`, `[` with Shift, and Esc with Ctrl. Fn gives the four
characters no key carries: `}` with the key after Z, `]` with period, `` ` `` with
the quote and `~` with backslash. Keys follow the TEC-1G matrix layout as Debug80 documents it: key k is row
k / 8, bit k % 8 of port FEh. Keys 0, 1 and 2 are Shift, Ctrl and Fn; key 7
toggles Caps Lock, shown on the latch's CAPS lamp. Keys 3–6 are the arrow
keys; Tecos delivers them as `ESC [ A`, `ESC [ B`, `ESC [ D` and `ESC [ C`
(up, down, left, right), the sequences ANSI-terminal programs such as Edit
expect, so the up arrow no longer reads as ^C. Fn with an arrow gives the
page keys as xterm sends them: Fn+up is Page Up (`ESC [ 5 ~`), Fn+down Page
Down (`ESC [ 6 ~`), Fn+left Home (`ESC [ H`) and Fn+right End (`ESC [ F`).
Shift with an arrow gives xterm's modified arrow, `ESC [ 1 ; 2` and the
arrow's letter; Ctrl with one gives the plain arrow. Shift with Tab gives
xterm's back-tab, `ESC [ Z`; Tab alone, and with Ctrl or Fn, is 09h. The BDOS
line editor consumes such a sequence, so these change nothing at the prompt
or in a line read by function 10. Fn+1 to Fn+9 and Fn+0 send xterm's F1 to F10 sequences; the board has no F-keys. A key is
delivered once when it goes down; holding it does not repeat.

## Polling and timing

There is no interrupt or receive buffer. On the serial terminal Tecos polls
the serial line continuously while waiting for input; a start bit is seen at
most 38 T-states late, and the receiver allows for half of that. On `CRT:`
and `UC1:` it scans the matrix keyboard and does not poll the serial line.
Input typed while a program is busy and not polling is lost.

BDOS keeps one key that it has already read during output or a function 11
status call. A warm boot preserves that key for the next input call. This
also applies when a service warm boots from `INIT`. A cold reset clears
the buffered key.

The VDP's width is 40 when its driver loads. Explicit 32/40/80 selection and warm width preservation remain supported. Bare `CON CRT` or `CON VDP` keeps the selected width.

See [FONT-NOTICES](../format/FONT-NOTICES.txt) for the complete X11/Spleen notices, deliberate edits, recoverable original and unresolved legacy-glyph origin.
