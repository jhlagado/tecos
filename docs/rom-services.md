# The ROM table and the hardware services

This candidate implements ABI 6.12. The ROM header at `C003h` identifies the ABI.
Call `TEC_SVC` at `BF40h` in classic RAM, with C selecting a service from
0 to 31.
The first nine operate the hardware. The others cover volumes, the display
drivers' hook, the service registry, glyphs, filename parsing, paging and the
drive prompt, and service 31 writes a run of cells on the display. Slot 15 is reserved for the old font call, and services 10, 14,
16 and 28 are refused from ABI 6.10 ([below](#retired-services)).
`test/hwsvc.test.mjs` calls the hardware services and measures their stack use.
Assembling `DEMO.ASM` on the starter card produces `DEMO.COM`, which exercises them.

The ROM is 16 KiB. <!-- media: rom-space -->It holds 16,206 bytes (`tecos`) and has 178 free,
in one gap after the code at the end of the ROM.<!-- end --> This
document sets out what earns a place in it, the entry point that
gives programs the TEC-1G's hardware, and what belongs on the card instead.

## The ROM's layout

| Addresses | Contents |
| --- | --- |
| `C000h–C002h` | `JP RSTENT`: reset runs through the boot overlay at `0000h`. RSTENT distinguishes reset from warm entry before COLD or WBOOTR |
| `C003h` | The ROM table, below: the one fixed address in the ROM |
| after the table | One block of read-only data: messages, the geometry and format tables, the CCP's and the BDOS's tables, and the BIOS jump table that cold boot copies to RAM |
| after the data | One block of code |
| to `FFFFh` | The free space, in one gap |

Only `C003h` is fixed. The data and code move when the code changes; programs reach
the ROM only through the table. The build checks this order from the symbol table.

## The ROM table

`src/abi.inc` contains the public addresses and calling conventions. The
build publishes a copy as `dist/abi.inc`. Before calling the ROM, a program
checks the signature and major version. A new major may renumber services.
A program that uses an extension also checks the minimum minor version for
that extension. For example, `TN_FRESH` needs minor 9; an earlier ROM
returns `TN_EBAD` with carry set. The loader rejects format 3 services before `INIT`.

| Address | Name | Contents |
| --- | --- | --- |
| `C003h` | `ABITAB` | `"TNA"` signature |
| `C006h` | `ABIMAJ` | ABI major version, 6 |
| `C007h` | `ABIMIN` | ABI minor version, 10 |
| `C008h` | Retired entry | Returns `TN_EBAD` with carry set |
| `BF40h` | `TEC_SVC` | Boot-initialized RAM jump to the ROM dispatcher |

EXPAND 1 is Tecos's own, and no interface leaves it in view: `BF00h`, `BE00h`
and `BD00h` free,
`BC00h` the block cache's table and
`8000h–BBFFh` its 30 lines. Cold boot clears EXPAND 1, the cache with it; its
contents do not survive a reset, and warm boot leaves them.

## The font

| C | Arguments | Returns |
| --- | --- | --- |
| 17, `TN_GLYPH` | B = a character, HL → 8 writable bytes | Its 8 rows at HL, the top first, five pixels in bits 7 to 3; HL advanced 8, DE kept. Bit 7 of B complements every bit of every row; a character whose low seven bits are below 20h gives a space |
| 15, `TN_FONT` | — | Refused from ABI 5.2: status 1 with carry, HL unchanged |

The ROM holds the font packed, built from `format/font5x7.txt`: the design is 4 by 7,
so a glyph is four bytes, two rows a byte, and the four glyphs that light a fifth
column (`#`, `$`, `+` and 7Fh) carry the rows that do in an 8-byte list beside it.
There is no 768-byte table to point at, so `TN_FONT`, which returned one at ABI 5.1, is
refused, and a caller that tests carry learns it; one that does not reads whatever
its HL held. `TN_GLYPH` unpacks one glyph. It is not for an interrupt or NMI handler: it is a
foreground call and its stack bound assumes a foreground caller. It is never a housekeeping
point: the dispatcher sends it straight to the unpacker, before the step that can run
the write-behind worker, so a driver drawing at depth 0 is never printed into by a
notice in the middle of its draw. `GLCD.SVC` draws each glyph
through the same routine, and the VDP's driver loads its patterns with it. Serial and the LCD
need no font.

The starter card carries the pinned BOUNCE example as it is, converted
to CP/M text. Its font setup calls service 17 for each character from 32 to
127 through an eight-byte string buffer, and it calls neither service 4 nor
service 15. It is silent.

**`GLCD.SVC`** is the GLCD's console again from ABI 6.6 (KD-488): `TN_DRVR`
takes `UC1:` once more, whose table with none installed is the ROM's LCD
console. A card's `GLCD.SVC` from before KD-485 also installs through
`TN_DRVR` for `UC1:`, but is not tested with this ROM: the starter card's is
the current one.

## The pager and the prompt

A shell or a program pages its listings and draws the drive prompt through
these services, as `SHELL.COM` does.

| C | Arguments | Result |
| --- | --- | --- |
| 19, `TN_PAGE` | E = output byte | Prints through the ROM pager. Carry set means the listing stopped. Ctrl+C also drops the rest of the command line. On a screen a page is all its rows and the pause a block on the bottom-right cell, not `[more]`. |
| 20, `TN_PRMPT` | E = drive number, 0 for A | Prints the drive and its volume label. Cold boot and mount update the label in RAM. |
| 29, `TN_RES` | B selects load (0), unload (1) or query (2) | Foreground supervisor with interrupts disabled. Load uses DE for a 36-byte FCB and HL for the exclusive protected end. Unload requires the expected top in HL. Returns the actual top in HL and removal generation in B. See [abi.inc](../src/abi.inc) for callback exclusions and result registers. |
| 30, `TN_FRESH` | None | The ROM prints no new row before the next prompt or echoed piece, once. For a program that clears the screen as it leaves, as the starter shell's `CLS` does. Returns A = 0 with carry clear and keeps BC, DE and HL. Added at ABI 6.9. |
| 31, `TN_ROW` | HL = the cells, B = their count, D = row, E = column | Writes the bytes as cells, as they are: no control or escape handling, no wrap and no scroll, cut at the right edge. Bit 7 shows a cell reversed. The cursor goes after the last cell written, hidden until the next key wait, so function 6 or BIOS `CONOUT` output may follow. It reads the row, places the cells and writes the row back through the display's driver, so a 79-cell row on the VDP takes about 7,400 T-states against about 133,000 through function 6. B = 0 writes nothing and puts the cursor at row D, column E, with the same range checks (ABI 6.12). A display console only: on the serial terminal, or with the VDP claimed by a program, it returns `TN_ENODV` with carry. A row or column off the screen returns `TN_EBAD` with carry. Changes AF, BC, DE and HL. Added at ABI 6.11. |

## Retired services

These four are refused from ABI 6.10. Each returns A = `TN_EBAD` with carry
set and keeps B, DE and HL, as an unused number does. `abi.inc` keeps each
one's former name in a comment.

| C | Former name | What it did |
| --- | --- | --- |
| 10 | `TN_UNMNT` | Took a volume off a drive. `CD` puts another volume there instead |
| 14 | `TN_LIST` | Walked the registry by index. `TN_FIND` finds a record by name |
| 16 | `TN_SHELL` | Set the prompt hook for a resident shell |
| 28 | `TN_SCRPT` | Gave a resident shell the open script's next line |

## The registry

`TN_FIND` finds the records of the services in memory. `docs/services.md` sets out
the services and what each side may rely on.

| C | Arguments | Returns |
| --- | --- | --- |
| 13, `TN_FIND` | DE = a record's name, 8 bytes padded with spaces; B = the least interface version | Carry clear: HL = its entry table, A = the generation. Carry set: none |

Find returns the newest service's record when two publish one name. AF, BC, DE and
HL are destroyed; IX and IY are kept. It uses at most 8 bytes of the caller's
stack, the dispatcher's among them, and makes no BDOS or BIOS call, so it
is safe on any stack. Its walk stops after 256 records, so a program that
has overwritten a record can't loop it; the loader refuses a service whose
records would take the registry past 256, so every record is found (KE-AR4). A removal raises the generation by
one; it is 8 bits, so after 256 removals it repeats and a stale pointer
passes a comparison. The lowest resident can request removal at the next warm boot by setting
`EXRMV` in its execution record. `UNLOAD` removes the lowest resident on command.
The ROM registers no record of its own. `VDP.SVC`'s "VDP" record comes and goes
with the driver; until KD-485 the ROM's VDP console registered a permanent
"PICO" record.

## Calling the services

A program checks for `"TNA"` at `ABITAB` and ABI major version 6 at
`ABIMAJ`, then calls `TEC_SVC` with the service's number in C and arguments in
B, DE and HL; A is never an argument. `abi.inc` names each number and status code.
The three-byte RAM jump leaves registers and the caller's stack as they are.
A foreground hook replaces only its two-byte destination and forwards other
selectors to the destination it saved. Boot and service-page release restore
the ROM destination. The vector is available in the classic RAM bank.
Ordinary status calls return A=0 with Z set and carry clear on success, or a
nonzero status with carry set on failure. Effects on failure are specific to
the service: scratch, cache or card state may already have changed.
`TN_FIND` instead returns
the generation in A with carry clear, or carry set when no record matches.
IX, IY and the alternate registers are preserved, but `TN_MOUNT` and `TN_DESC` may change
IX and the alternates. The pager and prompt use BDOS console calls. `TN_MOUNT` resets
the drive through function 37 on the BDOS's own stack; a `TN_MOUNT` onto the default
drive then selects it again through function 14, logging the new volume in, so
functions 27 and 31 answer for it at once. If that login fails and the program has
asked for returned errors, `TN_MOUNT` returns status 1 with carry set. The new
volume stays on the drive, not logged in, and the next selection or file
operation scans its directory again. Until then functions 27 and 31 don't
describe it. `TN_DESC` shows whether the volume is on the drive. Retry with
function 14, since mounting the same volume again is refused. A CP/M program that finds no signature is on
another system and carries on without the TEC-1G's devices.

| Status | Meaning |
| ---: | --- |
| 0 | Success |
| 1 | No such hardware service, an argument out of range, or a `TN_MOUNT` that failed |
| 2 | The device is not fitted, or not the console |

The rules that make the hardware services safe for CP/M programs:

- **The caller's stack.** Hardware handlers retain their published caller-stack
  bounds and do not touch TPA beyond their buffers. Outer-entry housekeeping
  temporarily uses its separate worker stack, then resumes the handler on
  the caller stack. The bounds count the dispatcher and exclude the caller’s
  `CALL` instruction.
- **Resident state only.** The hardware services keep their state in the resident
  workspace: the claim flag, 1 byte.
- **BDOS dependencies.** Hardware handlers keep their defined dependencies;
  selection can legitimately enter BDOS. Nested operations inherit maintenance
  context, and console callbacks retain their original reentry restrictions.
  A private worker stack does not permit general BDOS recursion.
- **Port 01h stays safe.** Every hardware service that writes port 01h holds bit 6,
  the serial transmit line, high.

## A video driver's table

The LCD's console is in the ROM, and its table is `UC1:`'s while no other is
installed (KD-488). The VDP's console is a driver, `VDP.SVC`, below `(0006h)`,
and the GLCD's another, `GLCD.SVC`. Each INIT calls `TN_DRVR` (12) with
B = 1 for `CRT:` (the VDP) or B = 3 for `UC1:` (the GLCD, from ABI 6.6) and HL
pointing at eight words: the routines in the terminal's
order (put, get, clear to the end of the line, restore, read a row, write a row), a
routine for the page functions, then a byte of columns and a byte of rows. The
seventh word may be 0 in a table, since only `CRT:` calls it, with A = 0 to
show a finished row move, 1 to begin a move of rows B to C and 2 to end one,
never while a program has claimed the VDP, and A = 3 at warm boot, to end a
program's VDP interrupt session. `CONSW` points the terminal's vector at the table
when it selects the mode, and the terminal then calls the routines directly, on the
caller's stack. A transient starts with 54 bytes free below its warm-boot
return word in the 56-byte CCP allocation. Each CALL uses another return word;
the BIOS handler and installed hooks need their documented additional room.
That 54-byte allocation is distinct from the published per-call stack bounds.
A program using extra stack state sets up its own stack first. The routines
run with the caller's interrupt state; an interrupt handler must not print
through the console.

`TN_DRVR` returns `LINEBUF`'s address in HL, where the row routines read and write a
row, with A = 0 and carry clear. It returns `TN_EBAD` with carry and nothing changed for
a B other than 1 and 3, if that mode has a table already, or with no matrix
keyboard; in a `STARTUP.CMD` line while the other display service's console is
in effect (`INFO`'s `HWBGLCD` or `HWBVDC`) and `CON:` does not ask for this
mode, it returns `TN_ENODV`, so the line passes quietly: on a board with both
displays the first display line keeps the console, and a `CON GLCD` or
`CON VDP` line, which asks for its mode first, takes it. HL = 0 drops the
mode's table, with carry clear, and the console is chosen again at its next
call: `UC1:` with no table is the ROM's LCD. It uses 4 bytes of the caller's
stack, the dispatcher's among them.

The running program has `RST 1` through `RST 5`. The debugger uses `RST 6`
for breakpoints and `RST 7` is the interrupt vector. On warm boot the ROM
resets the first six slots to seven zeros and a `RET`. At `0038h` it keeps
a jump whose target is above `PZTOP` and otherwise installs `EI; RETI`.
[Restart vectors](services.md#restart-vectors-and-interrupts)

## The hardware services

| C | Hardware service | Arguments | Results | Stack | ROM |
| ---: | --- | --- | --- | ---: | ---: |
| — | Dispatcher, exits, table | | | 4 | 50 |
| 0 | `INFO` | — | `B` devices: bit 0 matrix keyboard, 1 VDP (the cold probe), 4 VDP claimed (`HWBCLM`), 5 `CON LCD`'s choice (`HWBLCW`), 7 always 0 (`HWBWRD`, the ROM's LCD word before ABI 6.7); and the display that is the console, at most one of bit 2 the GLCD (`HWBGLCD`), 3 the LCD (`HWBLCD`) and 6 the VDP (`HWBVDC`), none for the serial terminal (ABI 6.6); `DE` ROM version; `L` console columns, `H` rows (0 for serial) | 6 | 24 |
| 2 | `LCD` | `B` = row 0-3, `HL` → 20 characters | The row written | 10 | 44 |
| 3 | `VIDEO` | `B` = 1 claim the VDP, 0 give it back | Status 2 without a VDP | 12 | 81 |
| 6 | `KEYS` | `HL` → 8-byte buffer | The 8 matrix rows, 1 for each key down | 4 | 15 |
| | **Total** | | | | **214** |

Numbers 9, 11, 12 and 13 are the volumes', the drivers' hook and the registry's,
above and in `abi.inc`. Slot 15 (`TN_FONT`) returns `TN_EBAD` with carry, and so
do 10, 14, 16 and 28, retired at ABI 6.10. Services 17 to 20 are `TN_GLYPH`,
`TN_PARSE`, `TN_PAGE` and `TN_PRMPT`. Service 29 is `TN_RES`, 30 `TN_FRESH` and 31 `TN_ROW`. The dispatcher
calls the glyph decoder, filename parser and key translator directly, skipping
housekeeping. Numbers from 32 (`TN_COUNT`) to 255 return `TN_EBAD` with carry and preserve
BC, DE and HL. Stack is the deepest measured use of the
caller's stack below the return address.

Service 21, `TN_ASCII`, takes a decoded matrix key in E (row times eight
plus bit) and Shift in D (0 or 1). It returns printable ASCII in A with
carry clear, or `TN_EBAD` with carry set for other inputs. It follows the
console's Caps Lock rules and leaves keyboard scanning and pending console
input alone. Handle control keys and shortcuts before calling it. It uses
at most two caller stack bytes below the return address.

The character LCD extensions require ABI 6.1.

| C | Service | Arguments |
| ---: | --- | --- |
| 22 | `TN_LCMD` | B is a controller command. Zero and function-set commands (20h–3Fh) are refused. |
| 23 | `TN_LWAIT` | Wait for the controller to become ready. |
| 24 | `TN_LBYTE` | B is one raw byte to write at the current address. |
| 25 | `TN_LSTR` | HL points to a zero-terminated string. HL returns at the terminator or the first byte left unsent on timeout. |

These return `TN_EBAD` with carry on a busy timeout. A string may have sent
earlier characters when a later write times out. BC and DE are preserved.

Selector 26 was `TN_FILE`, one-record file I/O, at ABI 6.2 and 6.3. ABI
6.4 retires it, and it returns `TN_EBAD` with carry: it is library code over
the BDOS, not operating system. A program assembles in `FILEREC.INC`
instead, which takes the same registers and modes (reads, writes, and the
checked modes with a byte sum at offsets 126 and 127) and leaves the error
mode 0 and the DMA `0080h`. It is in `programs/` in the Tecos sources, not
on the starter card.

ABI 6.3 adds selector 27, `TN_LSAV`, which saves and restores the character
LCD for a debugger. HL points to 81 bytes: the four 20-byte rows and the
address. B=0 saves them, then leaves incrementing writes, the display on,
the cursor off and no shift. B=1 writes them back and restores the entry
mode, display control and display shift that `TN_LCMD` and the ROM last
set, which the panel cannot report. The ROM records those three as
commands pass through `TN_LCMD` and its own LCD set-up; a program that
writes the command port directly is not tracked. A=0 means success;
`TN_EBAD` with carry means another B or a busy timeout.

From ABI 6.6, with the LCD the console, B=0 also lends the panel to the
caller: until B=1, console output changes only the console's text,
`LCTEXT`, and not the panel, so a program's output while a debugger holds the
LCD is not drawn over the debugger's view. B=1 then sets the panel up as
warm boot does and writes the console's four rows from `LCTEXT` in place of
the saved ones; the saved address and modes are not written back, since the
console keeps its own. Warm boot also ends a loan. With another console B=0
and B=1 are as above. TBUG needs no change: it saves at every stop and
restores before the program runs and when it quits.

Hardware selectors 1, 4, 5, 7 and 8 are reserved and return `TN_EBAD`.
Native programs can assemble in `DIGTONE.INC` for the digits and speaker,
and `RTC.INC` for the DS1302. The RTC library probes the clock when called.
MON3 reads the joystick through its own driver.

Notes:
- While the VDP is claimed the console drops output to it, draws no
  cursor and does not flip pages, and the program may set any mode and use
  all of VRAM, through the ports or through the ROM console's graphics entries
  (`docs/services.md`). The claim has no owner. Releasing it restores the
  console's text mode, font and page and clears the screen, preserving IE
  tracked by supported VDP version-4 register writes. Real warm boot clears
  hardware IE and its shadow before the handler sweep, even when unclaimed,
  then releases the display and restores the console. A transient client clears
  IE before tearing down its vector. Raw register writes remain untracked.

## What earns ROM space

A routine goes in the ROM when at least one of these holds:

1. **The system needs it before a card is read, or without one.** Reset,
   the console, the SD driver, the mount checks and the diagnostic prompt.
2. **The OS itself uses the device.** The BIOS, BDOS and CCP drive the
   console, the card and the status LCD.
3. **The device shares a port or state with something the OS owns.** A
   program that drives the device directly can break the OS. Port 01h is the
   clearest case: bit 6 is the serial transmit line, bit 7 the speaker and
   bits 0–5 the 7-segment digit select. A program that scans the digits or
   beeps without holding bit 6 high sends noise down the serial line. The
   system latch at FFh is write-only, and the OS keeps its value in `LATCHV`;
   a program that writes the latch itself leaves that copy wrong.
4. **It is small and nearly every program for the device would carry it.**
   Only for a few dozen bytes; anything larger goes in an include file.

Everything else lives on the card: utilities as `.COM` files, services as
`.SVC` files, and code that programs share as include files for TAS. The 8 × 8
LEDs, 7-segment patterns and random numbers have no hardware service: `DEMO.COM`
carries its own.

## ROM layout before ABI 5.6

| Part | Bytes | Rule | Verdict |
| --- | ---: | --- | --- |
| The ROM table and the reset jump (`reset.asm`, `abi.asm`) | 11 | 1 | Stays |
| Read-only data: messages, keywords, the jump table's source, geometries (`tables.asm`, `gen/geom.asm`, `text.asm`) | 766 | 1, 2 | Stays |
| Cold and warm boot, the vectors, the drives' listing, the resident layout and the diagnostic console, its header dump gone (`boot.asm`) | 762 | 1 | Stays |
| BIOS, with its entries' interrupt discipline (`bios.asm`) | 381 | 2 | Stays |
| Serial console (`console.asm`) | 447 | 1, 2 | Stays |
| Matrix keyboard (`keyboard.asm`) | 231 | 1, 2 | Stays |
| ANSI terminal (`term.asm`) | 800 | 2 | Stays |
| Video switch and the display drivers' hook (`video.asm`) | 112 | 2 | Stays |
| GLCD text console (`glcd.asm`) | 476 | 1, 2 | Moved to `GLCD.SVC` (KD-488), after a time in the ROM (KD-485) |
| VDP probe, warm-boot interrupt clear and paired control writes (`tms.asm`) | 79 | 1 | Stays |
| VDP text console and graphics | — | 1, 2 | Moved to `VDP.SVC`, a driver, loaded by `STARTUP.CMD` or `CON VDP` (KD-485) |
| Font, 96 characters packed, and its unpacker (`gen/font.asm`, `FNTGLY`) | 392 and 83 | 1, 2 | Stays: the GLCD's and the VDP's drivers read it through `TN_GLYPH`; serial and the LCD need none |
| 20 × 4 LCD (`lcd.asm`) | 132 | 2 | Stays, and from KD-488 the console with the matrix keyboard: 503 bytes with its 314-byte console, its RAM 82 bytes of the BIOS's state |
| SD driver (`sd.asm`) | 819 | 1 | Stays |
| Container mount and checks (`vol.asm`, `volsvc.asm`, `volutil.asm`) | 1,269 | 1 | Stays |
| CCP, with the startup file (`cpm/ccp.asm`, `ccpdir.asm`, `ccpfile.asm`, `ccpmut.asm`, `ccpcmd.asm`) | 2,274 | 2 | Stays: startup, directory recovery and disk-reset retry; `SERVICES` is in `SHELL.COM`, and `SAVE` and `USER` have gone |
| BDOS (`cpm/bdos.asm`, `bdosfile.asm`, `bdosrec.asm`, `bdosfn.asm`, `bdoslog.asm`, `bdoscon.asm`) | 3,629 | 2 | Stays |
| Numbered services, `TN_DRVR`'s among them (`services.asm`) | 541 | 3, 4 | Stays |
| Block cache (`cache.asm`) | 827 | 1, 2 | Stays: full-block reads and merged dirty records, with cooperative commit priority |
| Cooperative queue, private worker and API context (`hk.asm`) | 463 | 1, 2 | Stays: first-dirty progress, retained failures and truthful notices |
| Command history (`history.asm`) | — | 2 | Moved to the shell with `COPY`, `DEL`, `SERVICES`, the pager and chained lines; BDOS 10's recall stayed ([shell.md](shell.md)) |
| Service loader, registry and loading the display driver (`loader.asm`) | 887 | 2 | Stays |

These figures describe the earlier 15,787-byte build. ABI 5.6 moved the
pager and command history into the ROM. The current ROM size appears above.

Nothing in the ROM today belongs on the card. The native program calls,
which had no user, were removed.

## Fixes found on the way

Writing the proposal for the hardware services turned up three faults. All three are fixed (67 bytes
of ROM) and covered by `test/devices`:

1. **`NATSVC` wrote into the TPA when a CP/M program called it.** It stored
   its arguments in kernel state at `0100h` and moved to a stack at `0300h`
   before checking anything. It now refuses with status 11 and carry set
   before touching memory when the classic profile is running.
2. **Warm boot did not restore the video mode.** It now reloads the
   VDP's registers and font, or turns the GLCD's display and graphics
   back on and redraws its text, or sets the LCD up and writes its four rows
   back (now about 61 ms per warm boot on the VDP, 244 ms on the GLCD and
   6 ms on the LCD).
3. **Punch and reader were null devices.** They are now the serial port,
   as on most CP/M machines with one serial line. List stays null.

## What lives on the card

Include files, assembled into the programs that need them:

| File | Contents | Why not ROM |
| --- | --- | --- |
| `SEGFONT.ASM` | ASCII to 7-segment table | 96 bytes; only display programs need it |
| `GLCDGFX.ASM` | GLCD pixels, lines and boxes | The OS uses the GLCD only as text |
| `VDPGFX.ASM` | VDP graphics modes and sprites, after `VIDEO` claims the card | The OS uses only text modes |

Programs:

| Program | Job |
| --- | --- |
| `TIME.COM` | Read and set the real-time clock |
| `XFER.COM` | Send and receive files over the serial port with checksums |
| `CARDINFO.COM` | Show the container and volumes from raw card blocks |
| `TUNE.COM`, `LEDS.COM`, `JOY.COM` | Speaker, LED and joystick tests and demos |
| `TERM.COM`, `PROBE.COM` | Built from `test/programs`, no longer on the starter card. `COPY` is built into `SHELL.COM` |

## Next in the ROM

For the <!-- media: rom-free -->178<!-- end --> bytes left at the end of the ROM: a resident monitor with Intel HEX
loading. The integer arithmetic once planned here was settled by what calls
it: a 16 ÷ 16 divide (`DIV16`) is in the BDOS, where it splits record
numbers into track and sector; a multiply, a 32 ÷ 16
divide and CRC-16 have no caller in the ROM and go in include files on the
card, beside floating point and drawing. A disassembler does not fit.
