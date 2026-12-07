# Services

Status: **Built**, 2026-10-31: the loader, the registry, the commands, startup
and `GLCD.SVC`; the VDP's console moved into the ROM (KS39), and on 2026-12-05
the GLCD's console into the ROM and the VDP's out to `VDP.SVC` (KD-485), and on
2026-12-06 the LCD's console into the ROM and the GLCD's back out to `GLCD.SVC`
(KD-488). 2026-11-10:
the execution record (KS53 S1). 2026-11-11: enter-on-install, the shell
hook and `SHELL.SVC` ([shell.md](shell.md)).
`test/svc.test.mjs`, `test/startup.test.mjs`, `test/vdp.test.mjs`,
`test/ks39.test.mjs`, `test/mon3.test.mjs` and `test/shell.test.mjs` hold them.

A *service* is what a `.SVC` file installs: a resident below the current
program ceiling, in whole pages down to `7A00h`. Allocations can extend
from EXPAND 0 into fixed RAM. A service publishes named *records* in the
registry and calls numbered Tecos services through the RAM jump at
`BF40h`. A *driver* is a service
that drives hardware, and a *library* is a service offering routines. The
*hardware services* are numbered calls through `TEC_SVC` to the ROM; they
aren't loaded and have no record. *Service resident memory* is the pages loaded
services hold, from the lowest resident's page up to the workspace. The format
is the service format.

This document is the interface: what a service must do, and what the ROM does
for it.

## The file

A `.SVC` file is the image, made for page 0 with its header at the start, then
the dependencies, then the relocation data. `tools/lib/svc.mjs` writes one from
two assemblies by TAS. It applies a test's definitions in a copy of the source,
into which it copies any `%INCLUDE` below the `ORG`. Records are whole on disk, so a file's end is rounded, and the
loader ignores what follows its relocation data.

| Offset | Bytes | In the file | In memory |
| --- | --- | --- | --- |
| 0 | 1 | Magic, `44h` | `JP BENTRY`, 3 bytes |
| 1 | 1 | Format version, 4 (`SVCFMT`) | |
| 2 | 1 | Number of dependencies | |
| 3 | 1 | Flags: bit 0 removable, bit 7 claims `RST 7`; bits 1 to 6, which claimed `RST 1` to `RST 6` before, must be 0 | The same; 0 if a hook kept the pages |
| 4 | 2 | `REMOVE`, from the header's start | The same |
| 6 | 2 | Header and image, in bytes | The registry's head before it |
| 8 | 2 | Extra memory after the image, not cleared | Low byte: the owner before it, a page, 0 at the last |
| 10 | 2 | Relocation data, in bytes | Unused |
| 12 | 3 | Stack use: BDOS, BIOS, CCP | Each stack's room left below this service |
| 15 | 2 | `INIT`, from the header's start | Unused |
| 17 | 8 | Name, padded with spaces | The same |
| 25 | | The image | |

The header is 25 bytes and goes into memory with the image, the loader writing
over the fields a load has finished with, so the file carries no padding.

With a service in, `(0006h)` is its page's start. The `JP` there goes straight into
the BDOS, so a BDOS call is two jumps however many services are in, and every field a
service needs lies at or above that word, where a program that sets SP from it can't
reach. With none in, `(0006h)` is the stub directly below the allocation vectors,
`B736h` on the three-drive starter card; the two-volume reference card gives
`B8F6h`.

Format version 4 has version 1's layout. It rose with ABI 5, as 3 did with ABI 4:
services test no ABI, and each major moved the table's entries, so the loader
refuses an older file. The CCP hands the loader no `.DRV` name.

A dependency is 9 bytes: its least version, then a record's 8-byte name.

The relocation data is a list of gaps. Each byte is the distance to the next
byte to relocate, the first from the byte before the image; 255 moves on with
nothing relocated. Each marked byte, the high byte of an address, has the
service's page added. A list whose first gap is 0 would patch header byte 24, the
name's last; `makeSvc` never writes one.

## Commands

`NAME.SVC`, or `B:NAME.SVC`, reads that file and installs it. The type must be
typed: `NAME` alone looks for `NAME.COM`, on A: too when it isn't on the current
drive. If the file
won't read, or the load is refused or fails, the command's name comes back with
a question mark, as for any command that won't run, with one exception: a line
from `STARTUP.CMD` whose driver finds its device absent (`INIT` returns
`TN_ENODV` with carry) says nothing, and leaves the code 0, so an `&` piece after
it runs. Typed, or for any other cause, it says `NAME?` as before. `VDP.SVC`
and `GLCD.SVC` each take the console when the LCD's, the ROM's own, is in
effect, and give way to the other's; in a line from `STARTUP.CMD` with the
other's console in effect and `CON:` not asking for this one, `TN_DRVR`
refuses its table with `TN_ENODV`, so the line passes over it quietly and it
takes no stack room it would not use (KE-200). Any other service leaves the
console alone.

`NAME.SVC` installs, and enters what it installs only when its execution record
asks to be entered: the next section. Text after the name is the entry's tail;
no switch is parsed. A second `NAME.SVC` of a file already in, with no such
record, installs a second copy, as it always has: the loader compares no name. A
service claiming `RST 7` is refused the second time with `SVCRC` 0, since the slot
holds the first copy's `JP`; a second `VDP.SVC` or `GLCD.SVC` fails at its
`INIT`, its slot taken, and says `VDP.SVC?` or `GLCD.SVC?`, except in a startup
line with the other display's console in effect, where it passes quietly as
above.

`SERVICES`, a built-in of `SHELL.SVC`, prints one line for each loaded service,
the newest first: its name and its pages. It walks the owner list from the
lowest owner the hook's `LINE` call names, so a service with no record is
listed, and the ROM's LCD console, which has no pages, is not. With no shell
it is a name like any other.

`UNLOAD` removes the lowest resident, as below, and answers the same way if it
can't. It never removes the ROM's LCD console. `VDP.SVC`'s `REMOVE` gives the
console back to `UC1:`, and `GLCD.SVC`'s drops `UC1:`'s table, so `UC1:` is the
LCD again: the console goes back to the LCD, or to the GLCD when `VDP.SVC` is
removed with `GLCD.SVC` resident and not set aside by `CON LCD`.

## Execution: enter on install

A service can carry a resident application, such as `MON3.SVC`'s `MON3>`
monitor (`docs/mon3.md`) or `SHELL.SVC`'s prompt (`docs/shell.md`), behind an
*execution entry*. Three operations stay apart: `INIT` installs and registers,
the execution entry runs the application, and `REMOVE` removes it. Only a
service whose image starts with an *execution record* whose state has bit 1 is
entered. A registry record is never an entry.

**The identity rule.** An installed service is named by the eight-byte name of
the file it was installed from, which its `INIT` copies into its record. The
command's own file name is compared with that name in each installed
service's ready record that has bit 1. The header's name and any registry
record's name play no part, and nor does the drive: `B:MON3.SVC` enters a
`MON3` installed from A: and reads nothing.

1. **One match** is entered. No file is opened, so the file need not still be
   on the card.
2. **None:** the file is read from the drive named or, with no drive named,
   from the current drive and then A:, as a `.COM` is, and installs as
   `NAME.SVC` always has, the console step
   included. If the new service's record has bit 1, it is entered when its
   `INIT` set it ready with that name; otherwise the line ends, installed only.
3. **Two or more** are refused, `NAME.SVC?` with FF00h, and neither is chosen.
   With bit 1 this can only follow a copy made by hand.

A renamed copy, `M2.SVC`, is a service of its own. To change to another
version of a service that is in, `UNLOAD` it first: typing its name enters the
one installed. A service with no record, or one with bit 1 clear, installs and
returns, and each typing installs another copy. An old `NAME.SVC /E` line
enters as before: the `/E` is only a tail.

**The execution record, version 1.** Sixteen bytes at the start of the image,
file offset 25:

| Offset | Bytes | Contents |
| --- | --- | --- |
| 0 | 2 | `"EX"`, 45h 58h |
| 2 | 1 | Its version, 1 |
| 3 | 1 | Bit 0: ready, set by `INIT` last and cleared by `REMOVE` first. Bit 1: enter on install, set in the file; `INIT` and `REMOVE` keep it. Bit 2 (`EXRMV`, ABI 5.5): remove at the next warm boot, 0 in the file and set by the service at run time. Bits 3 to 7: 0 |
| 4 | 2 | The entry, from the header's start, as `INIT` and `REMOVE` are |
| 6 | 8 | The name the service was installed by, written by `INIT` |
| 14 | 2 | The service's own version, for its own use |

- **The entry is an offset, never a relocated label.** The ROM adds the
  service's page itself. `makeSvc` refuses a record whose entry word carries a
  fixup. A word that was relocated anyway is refused at entry, as page plus
  page carries, and that service stays installed.
- **The entry is bounded at install.** The loader refuses a staged record
  whose entry lies outside the image, as it refuses an `INIT` outside it,
  with `SVCRC` 0, for any `NAME.SVC`.
- **No false record.** A format-4 service without a record must not start its
  image with 45h 58h 01h.
- **Ready.** `INIT` sets bit 0 alone, last, after the name. `REMOVE` clears bit
  0 alone, first.

**An install that never becomes ready**, for a record with bit 1, is taken out
by the loader's own unload, and the line is refused, `NAME.SVC?` with FF00h:
nothing is listed and `(0006h)` is as before. The one exception is a service
that is not removable, or whose `REMOVE` refuses: it stays installed and the
line is refused, so each further typing installs one more copy. `UNLOAD` or a
reset takes them.

**In a startup line** the refusals are the same. The quiet path is too: an
install whose `INIT` finds no device (`TN_ENODV` with carry) ends with code 0,
no message, nothing installed and nothing entered.

**The entry contract.**

- A is FFh when the line came from `STARTUP.CMD` and 0 otherwise; HL is the
  entry address. BC, DE, IX and IY are undefined.
- SP is `CSTKTOP` with 0000h pushed, as a `.COM` starts. The entry runs where
  a transient does, and should take its own stack at once.
- Page zero, the FCBs at 005Ch and 006Ch, the tail at 0080h and the DMA are
  as the CCP makes them for a `.COM`, from the text after the name. `PZLDRV` is
  the command's drive: 0 for the current drive, 1 for A: and so on.
- Interrupts are off and the latch is `LATCLAS`.
- **Return** is `RET`, `JP 0000h` or BDOS 0, each a warm boot that leaves the
  service installed, unless it has set state bit 2 (below). The result is the BDOS 108 code: an entry that sets
  FF00h makes a following `&` piece skip.
- **Failure:** the entry prints its own message, sets FF00h and returns.
- **Recursion.** The CCP runs only after a warm boot, and warm boot ends any
  application, so the only second entry is a program calling the entry. The
  entry must refuse that itself.

The stack census includes these paths: install then entry, re-entry, and a
never-ready install removed.

## Startup

After a reset, recognised or not, and never on an ordinary exit, the ROM runs
one line of `A:STARTUP.CMD`, if there is one, before the first prompt: the first
line of its first record that is neither empty nor starting with `;`. The file
isn't read again, so a warm boot doesn't repeat it. A line ends at CR or LF; ^Z,
a zero or the record's end ends the file. The line runs its first 127
characters, with the startup line's quiet paths below. It is echoed through BDOS
function 9, so a `$` in it ends the echo, though the line runs whole. A
127-character line and its CR and `$` take 129 bytes from `CMDTXT`: the `$` lands
on `BOOTDRV`, which is rewritten before it is read.

When that line installs `SHELL.SVC`, the shell reads the rest of the file, every
record, and runs each line with the same quiet paths ([shell.md](shell.md)).
Without the shell only the first line runs. The starter card's `STARTUP.CMD` is
`SHELL.SVC`, then `VDP.SVC`, then `GLCD.SVC`.

**The LCD needs no line.** When the matrix keyboard is fitted, cold boot sets
the IOBYTE's `CON:` field to `UC1:` before the banner, and the ROM's LCD console
shows it on the 20 × 4 LCD. The ROM is one image for every board.

One card can serve every board: the starter card's `STARTUP.CMD` holds
`SHELL.SVC`, `VDP.SVC` and `GLCD.SVC`. Where there is a VDP and a matrix
keyboard, `VDP.SVC`'s line makes the VDP the console at 40 columns and
`GLCD.SVC`'s then passes quietly, with the VDP's console in effect; with no VDP
the first passes quietly and, where there is a GLCD, the second makes the GLCD
the console; with neither, both pass and the LCD keeps it. The order of the
lines decides on a board with both displays. `CON GLCD` loads `GLCD.SVC` and
selects the GLCD, and `CON LCD` the LCD, keeping a loaded `GLCD.SVC`.
`CON VDP 32`, `CON VDP 40` and `CON VDP 80` load `VDP.SVC` if need be and
select a width. Bare `CON VDP` and `CON CRT` keep the current width. Warm boot
keeps it and loading the driver sets 40; a `STARTUP.CMD` width line overrides
that default. On a board without a VDP the width line passes quietly, and on
one without a GLCD a `CON GLCD` line. `PICO.SVC` lines from old cards are
refused at their `INIT` and print `PICO.SVC?`, leaving nothing loaded.

`CON CRT:` and `CON VDP` show `VDP?` on the LCD if `VDP.SVC` can't load, and
`CON GLCD` `GLCD?` if `GLCD.SVC` can't, when the LCD is not the console; on
the LCD's console the CCP prints the refused word, `CRT?`, `VDP?` or `GLCD?`,
as for any refused command, and row 3 is the console's. A
take clears it, as does a display service loading and giving way to the
other's console. A word goes only if it is still there:
a program's write to row 3 through hardware service `LCD` takes the row over, and no
take clears it. A program writing the LCD's port directly is unseen. Where the
ROM's console doesn't start, the banner and volumes go to the serial terminal and
the LCD until a display's line runs. A card that won't mount shows `CARD?` on the
LCD at every failure when the LCD is not the console, and DIAG's `R retry>`
prompt on the console, the LCD or the serial terminal; `R` starts the status
LCD again, so a good retry clears the word.

A board with no matrix keyboard keeps its console on serial, has an
unprogrammed VDP until a program claims it, and refuses `VDP.SVC` and
`GLCD.SVC`. A claim with no `VDP.SVC` loaded restores nothing on release.

**The skip.** A keypad key held through reset, until the prompt, skips the file:
port `03h` bit 6 is read once, just before the open, about 1.46 s after reset. The
skip needs no driver and costs no boot time. A line that hangs or resets the
machine would otherwise run at every boot. `docs/diagnostics.md` records a conflict
over this bit's polarity: a board that reads it the other way would skip on every
boot. The web host has no keypad and no tool to clear the file, which can only be
overwritten by a copy or replaced with a new starter card.

**Recovery.** After a skip, or with no file, a board with the matrix keyboard
keeps the ROM's LCD console it started on; one without has its LCD and the
serial terminal.

## Installation

A load runs only with no `INIT` or `REMOVE` running, which `SVCBSY` says. In order:

1. The file's magic, version, sizes and `INIT` and `REMOVE` are checked against
   the image and the file, an execution record's entry against the image, and
   the base against `7A00h`.
2. Each dependency must be installed, at its least version or above.
3. Each stack's figure must fit the room left.
4. The image is relocated and any fixup past it refused.
5. The flags may claim `RST 7` alone, and `0038h` must not then hold a `JP`. A claim of
   any of `RST 1` to `RST 6` is refused whatever the slots hold.
6. The header and image move to their pages and `(0006h)` is lowered.
7. `INIT` runs. `PZTOP` is untouched, so a warm boot during `INIT` puts the
   ceiling back by itself.
8. The records are checked and linked, and `PZTOP` is written. That word is the
   commit.

Until step 5 a refusal leaves everything but the file as it was. `SVCLOAD`
returns carry clear when installed. With carry set, `SVCRC` is 0 for refused,
1 for a failure leaving nothing behind, and 2 for a failure with the pages kept.
`SVCRA` holds `INIT`'s `A` when `INIT` failed, and 0 when a record `INIT`
returned was refused, so a refused record never passes for an absent device.

## What a service must do

**`INIT`** builds its records in its own memory and returns carry clear with HL
at the first, or 0 for none. BC points at the eight-byte name the file was read
by, padded with spaces, whichever command loaded it: a service with an
execution record copies it there, and any other ignores it. A record is 13
bytes:

| Offset | Bytes | Contents |
| --- | --- | --- |
| 0 | 2 | The next record, 0 at the last |
| 2 | 8 | The record's name |
| 10 | 1 | Its interface version |
| 11 | 2 | Its entry table's address |

The loader checks that each record, its link and its table's address lie in the
service's pages, for at most 255 records, and no more than keep the registry,
the records already in with these, at 256, all that `TN_FIND` walks, so the
VDP driver's record stays findable (KE-AR4); then it links them. It can't
check an entry table's contents. If a check fails it calls `REMOVE`; if `REMOVE` refuses,
the service stays installed with no records and the load reports 2.

`INIT` returning carry means it undid what it did. It installs hooks last, since
a warm boot inside it can't call anything back and a hook already in the table
would be left pointing into free memory. After a failed `INIT` the loader scans
the 17 entries of the RAM BIOS table for a target in the service: a hit keeps the
pages, not removable, and registers nothing. Vectors such as `TN_DRVR`'s table
can't be scanned, so that rule binds the service.

While `INIT` or `REMOVE` runs, a load and a removal are refused, which only a raw
call to the ROM could try. A warm boot ends that state.

**`REMOVE`** undoes `INIT`, restoring hooks in reverse order, and returns carry
clear, or carry set to refuse, leaving everything as it was. It may be called
after a record check failed. `UNLOAD` calls it, from the CCP, so no program is
running.

Neither `INIT` nor `REMOVE` need restore the user area: the prompt after them is in area 0.

## Stacks

A service normally runs on its caller's stack: an application or one of the
three ROM operation stacks. Housekeeping temporarily uses its separate
56-byte worker stack, including console callbacks for notices. That physical
stack switch keeps the logical caller's restrictions, including BDOS
nonreentrancy. A service's header declares its additional use on the three
public ROM operation stacks. The loader
refuses a service that takes a stack's sum past its limit:

| Stack | Reserved | Base | Census | Limit for services |
| --- | --- | --- | --- | --- |
| BDOS | 64 | 36 | 36 | 8 |
| BIOS | 48 | 18 | 18 | 12 |
| CCP | 56 | 26 | 26 | 12 |

The base is the deepest use with no resident, on the serial path and the ROM's LCD console,
the diagnostic console, a recognised reset and A:'s pending block written at each
flush point, the card taking writes and refusing them; the census is the deepest
use of all. The BIOS's 18 is warm boot's flush of the lines written behind: cold boot
mounts and lists the drives on the BDOS's stack, which nothing else uses before
the CCP runs. A limit is counted from the base, and a stack holds its base and
its limit with a quarter free, which `test/stacks.test.mjs` checks: the BDOS's
46 of 64, the BIOS's 32 of 48 and the CCP's 40 of 56, including a
two-byte NMI return-frame reserve in each sum. This reserves no arbitrary
handler body or interrupt reentry. A service must stay within
its declared stack use. `test/svc.test.mjs` checks this with a stack watch.
The ROM does not enforce the declaration at runtime.

Housekeeping uses126 bytes of existing reserved workspace: queue/round/context
68, a two-byte guard and worker stack56. Its independent console-refusal
base28 plus BIOS-hook allowance12 and a two-byte NMI frame is42/56, exactly
the three-quarter ceiling. Synthetic RETN tests reach30 including that frame;
they cover admitted classic-bank points only. The full stack census also
watches this worker and its guard. No arbitrary interrupt body or interrupt
entry into the OS is reserved by these bounds.

The base's paths include the shell's: the serial and LCD runs and the
lines of pieces run with `SHELL.SVC` holding the prompt, as the starter card
boots. Its `LINE` is called on the CCP's stack and moves at once to the
shell's own 48-byte stack. It declares 0, 0 and 0, and `VDP.SVC` and
`GLCD.SVC` 2, 0 and 6 each ([shell.md](shell.md)). The census's 32 on the BDOS's
stack is `CON GLCD` loading `GLCD.SVC`.
`test/shell.test.mjs` runs the census with the shell alone and with `VDP.SVC`
and `MON3.SVC`, and reads a guard pattern under the shell's own stack.

A program's stack can't be checked, so a service's own document states what a
program must leave. On the BDOS's stack a service may not call the BDOS, as
`BENTRY` would lose its frame.

## Records

A client finds a record with `TN_FIND` (`docs/rom-services.md`):

- **A program** may keep a pointer until it exits. No service can be removed
  while it runs.
- **A service that needs another** names its record as a dependency and binds at `INIT`.
  The dependency is then above it in memory, and last in, first out removes the
  dependent first.
- **A service that looks up later** may not keep the pointer. Removing a
  service frees its pages, and a kept pointer runs whatever is there. `TN_FIND`
  returns a generation, raised by each removal, for such a service to compare.
  It is 8 bits and wraps: after exactly 256 removals a stale pointer passes the
  comparison.

Each record's table is defined in a document with its interface version.

### `VDP`, version 4

`VDP.SVC` offers `VDP`, version 4, with its console table
followed by four words, the graphics entries, and from version 3 a fifth, the
width. Its table, its record and its state are one block, `VDBLK`, in its own
pages, kept by warm boot. The record is registered when the driver loads and
goes when it does; until KD-485 it was the ROM's, named "PICO". The offsets
are from the table `TN_FIND` returns:

| Offset | `abi.inc` | Registers | Effect |
| --- | --- | --- | --- |
| 16 | `VDPREG` | B = register, A = value | The VDP's register written |
| 18 | `VDPFIL` | HL = VRAM address, DE = count, A = value | VRAM filled |
| 20 | `VDPWR` | HL = VRAM address, DE = RAM address, BC = count | RAM copied to VRAM |
| 22 | `VDPRD` | The same | VRAM copied to RAM |
| 24 | `VDPWID` | A = 80, 40 or 32 | The console at that width, cleared; carry, with nothing changed, for any other width or while the VDP is claimed |

The graphics entries each assume the caller holds the claim (hardware service `VIDEO`), as a program writing the
ports does, and checks nothing. A count of 0 moves nothing. Each destroys AF, BC, DE
and HL. A board with no `VDP.SVC` loaded has no record and no entries: a
program there claims the VDP and writes the ports.

Version 3 put the width at offset 24, so the state after the table moved by two
bytes: `abi.inc` names the record's version byte (`VDPVRB`, 36), the page drawn
(`VDPTPD`, 41) and the page shown (`VDPTPS`, 42), for a debugger that reads
them, and a test checks each against the block. The name table,
the second page, the row table and the registers follow the width at run time.

Version 4 reserves all VRAM `3000h`–`37FFh` against console writes at every
width. These pixels need not survive a permitted width change: release the
claim first, re-read the geometry and redraw. A debugger's name-table R2 is
`0Fh` at 80 columns and `0Ch` at 40 or 32. The public table and state offsets
remain those of version 3. Width-only clients can still request at least 3;
a debugger using the version-4 guarantees requests at least 4 and diagnoses
or falls back on an older record. The record's version did not change at ABI 5.2.

While the caller holds the existing `VIDEO` claim, a supported `VDPREG` write
to register 1 tracks its IE bit. Raw port writes remain untracked. Restore,
accepted width selection and ordinary release preserve that tracked bit with
the current mode's other R1 bits. There is no hardware getter or new owner
registry. The caller checks conflicting vector ownership before arming.

Real warm boot ends the transient session: hardware IE and its shadow clear
before `PZINIT` removes a TPA handler, even when the display is unclaimed.
Real boot's `VIDICLR` writes only R1, and writes all of it: through
`VDP.SVC`'s page function 3, its mode's value with IE off, or with no driver
`80h` (16K, display blanked) on a detected VDP. `HWVREL` follows. Releasing a claim on an
installed VDP restores its mode, which rewrites R0 to R7. Quit and abort must clear IE before vector teardown or follow the proved
disabled-interrupt path into real boot. This contract adds no IRQ handler and
makes no physical interrupt, wiring or paired-write atomicity guarantee.

### `GLCD`, version 1

`GLCD.SVC` offers `GLCD`, version 1, whose table is its `UC1:` console table:
the six terminal routines, no page function, then 21 columns and 8 rows. It
has no graphics entries: a program that draws on the GLCD writes its ports, and
warm boot sets the panel up again and draws the console's text over the
picture. The record is registered when the driver loads and goes when it does
(KD-488); from KD-485 to KD-488 the GLCD's console was the ROM's and had no
record.

## Removal

**At a warm boot, by the service's own request.** A service that should leave
when its application ends sets its execution record's state bit 2, `EXRMV`,
before its exit; `MON3.SVC`'s `EXIT` is the case it serves. Once each warm
boot, after the disks are reset and before the first prompt, the CCP looks at
the lowest resident alone, `SVCHEAD`'s page: if its image starts with an
execution record whose state has bit 2, the CCP clears the bit and removes the
service as `UNLOAD` does, below, printing nothing. A service that isn't
removable, or whose `REMOVE` refuses, stays installed with the bit clear, so no
later warm boot tries again. A program the application started that ends with
`JP 0000h`, `RST 00h` or BDOS 0 leaves the bit clear, and the service stays.

The service sets the bit only as the lowest resident: with a service in,
`(0006h)` is the lowest one's page start, so comparing `(0007h)` with its own
page tells it. Set while another is lower, the bit stays set, and the service
goes at the first warm boot after it becomes the lowest. A ROM before ABI 5.5
ignores the bit, so the service stays installed there, as before; `ABIMIN` 5
or above says the bit is honoured.

**By `UNLOAD`.**

`UNLOAD` acts on the lowest resident only, read from `PZTOP`, and only if the
owner list's head is its page. If the flag says it isn't
removable, or its `REMOVE` refuses, `UNLOAD` says so and changes nothing.
Otherwise the registry and owner heads go back to what they were before it, the
generation rises, and `PZTOP` and `(0006h)` go back to the top before it. The slots
the service claimed and any vector into its pages then take their defaults. Warm
boot keeps services and the registry; a reset empties both.

## Rules for a source

A service calls the ROM table and nothing else, and carries what it needs
that the ROM doesn't offer; a display driver draws from the ROM's font, whose
glyphs `TN_GLYPH` gives. The build refuses a source
in `services/`, or `test/programs/svc*.asm`, that names a ROM address; `abi.inc`'s
names are the way in.

`abi.inc` also publishes two workspace bytes:

- `LATCHV` (`0040h`), the shadow copy of the write-only system latch.
- `KBLAST` (`BFEFh`), Tecos's last matrix key: the highest-numbered key
  down, row × 8 + column, FFh for none. Tecos's scan takes a key as new
  only when it differs from `KBLAST`, and skips a row that reads 00h, all
  eight keys down. A service that scans the matrix itself writes that key
  there, as `MON3.SVC` does, so a key held from a program isn't read again
  when Tecos's scan resumes, and a host that holds a matrix key until
  Tecos has read it lets it go. The build checks that `KBLAST` is the
  workspace's byte.

## The LCD's CGRAM

The character LCD's eight user-defined characters, codes 00h to 07h, are the
program's. Their contents are undefined at power-on, and Tecos never writes or
reads CGRAM: the ROM's LCD paths set a DDRAM address for every row they write,
and no service on the card touches it. Tecos saves nothing there and restores
nothing, over a warm boot or a reset, so whatever a program defines stays until
something else redefines it. A service that writes CGRAM while a program runs,
such as a debugger on the LCD, saves the program's eight characters first and
puts them back before the program runs again.

## Restart vectors and interrupts

The eight restart vectors are shared out (Origo KD-434):

| Vector | Whose |
| --- | --- |
| `RST 1` to `RST 5`, `0008h` to `0028h` | The running program's. Every program starts after a warm boot, with them at their defaults, so it writes the ones it uses and saves nothing; the warm boot it ends with gives them their defaults again. A program that runs another within itself, with no warm boot between, keeps its own |
| `RST 6`, `0030h` | The debugger's breakpoints, and no one else's: `BAZC.COM` from Baza `c49f477` takes only `RST 1` to `RST 5` while it compiles |
| `RST 7`, `0038h` | The interrupt vector, and the only one a service may claim |

Memory above the TPA is of three kinds: service resident memory, the workspace with
the RAM BIOS table, and the ROM. At cold boot, at every warm boot, after an unload and
after a failed `INIT`, a sweep gives `RST 1` to `RST 6` their defaults, seven zeros and
a `RET`, whatever they hold, so a program's vector never outlives it. At `0038h` it keeps
a `JP` whose target is above `PZTOP` and clears the five bytes after it, and gives
anything else `EI; RETI` and zeros. The bound keeps all three kinds, and a jump into a
service's header past its entry. The sweep rewrites `0038h` a byte at a time with
interrupts as it finds them, a `RET` standing there until the `EI` goes in last, so
`REMOVE` turns a source off before it returns.

A service claims `RST 7` by flags bit 7. A load whose claim finds a `JP` at `0038h` is
refused with nothing changed, `SVCRC` 0, and so is a file whose flags set any of bits 1
to 6, the claims of `RST 1` to `RST 6` format 4 once allowed: the command says
`NAME.SVC?`, in a startup line too. `INIT` writes the vector itself, so a write it
didn't declare goes unseen, the rule that binds `TN_DRVR`'s table. Unload gives a
claimed `0038h` its default whatever it holds, and sweeps. A failed `INIT` has its
claimed `0038h` cleared the same way, and runs no `REMOVE`, so any other jump, and
turning off any interrupt source, are `INIT`'s duty. A
source left on under the default `EI; RETI` repeats for ever, and a warm boot inside
`INIT` leaves one on. A reset forgets the service and clears its vectors.

Nothing in the ROM enables interrupts: cold boot and warm boot leave them off, and each
routine that masks them restores what it found. A kept `0038h` therefore does nothing
after a warm boot until a program or a service sets `EI`, and a warm-boot hook chains
into `WBOOTR` with no service code after it. Tecos never selects MAIN 1 and gives
it no page zero.

The ROM masks what an interrupt could split: `VPAIR` for each
pair written to the VDP's control port, and serial's `TXBYTE` and `RXBITS` for a whole
byte, while their start-bit polls stay open. A program holding the claim masks its
own pairs. Function 47 from `INIT` or `REMOVE` is a warm boot there, like function 0,
`^C` or a disk error: from `INIT` the load rolls back, and from `REMOVE` the service
stays listed.
