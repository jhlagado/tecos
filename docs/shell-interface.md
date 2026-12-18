# The replacement shell interface

Tecos executes programs, services and command lines. The shell supplies
the prompt and the file utilities. This page states what the ROM
provides to `SHELL.COM` and what a replacement must do. The standard
shell is one implementation. Its commands are described in
[shell.md](shell.md).

A shell is an ordinary CP/M program. It has no header, no callback
table and no resident pages. It can be written in any language that
can call BDOS.

## Selection

The ROM selects a prompt when it runs `SHELL.COM` from drive A, user
area 0, with an empty tail. Trailing spaces count as empty. A trailing
tab does not. `A:SHELL.COM` selects it from any drive. `SHELL`,
`SHELL.` and `SHELL.COM` select it when the file is found on A, which
includes the usual fallback to A from another current drive. The line
can be typed at the recovery prompt or placed in a script, and the
standard card puts it first in `STARTUP.CMD`.

Selection loads nothing. The ROM opens the file, notes the choice and
carries on with the rest of the line and the script. It loads the
shell for a reserved utility name as soon as one runs, and for the
prompt when no command is pending. A copy of `SHELL.COM` on another
drive is an ordinary program and selects nothing.

A resident service that holds the shell hook keeps the prompt. When
one takes the hook the ROM clears the transient selection and drops
any pending pieces. While it holds the hook, `A:SHELL.COM` with a tail
still runs that one utility, entered as the table under
[Entry](#entry) describes. The resident shell reads the next line when
the utility returns, and its hook and pages are untouched. `SHELL` and
`SHELL.` found on A with a tail take the same path. The reserved
utility names stay off there, so only this explicit form reaches the
shell's utilities.

With no tail under a resident shell, `A:SHELL.COM` selects nothing. It
runs as an ordinary program: the launch hook fires, HL is not its load
end and the ROM does not check for an empty file or the callback
shell. The standard shell reads that HL as a truncated file and
refuses itself. Removing the service leaves the recovery prompt.

## Entry

The ROM loads `A:SHELL.COM` at 0100h and jumps to it in two cases.

| Case | Tail at 0080h | Expected action |
| --- | --- | --- |
| Prompt | Empty, count zero | Obtain one command line and submit it |
| Utility | The command, starting with its keyword | Run that one command and return |

| Register or location | Content |
| --- | --- |
| SP | The ROM's command stack with a warm boot return address on it |
| HL | The address after the last loaded record, a multiple of 128 |
| B | The lowest resident page, zero for none |
| C | The service stub's page |
| A, DE | Undefined |
| 0006h | The top of available memory, as for any program |
| 0080h | The counted tail, upper case, with no leading space |
| 005Ch | An FCB parsed from the first word of the tail |
| 006Ch | The start of an FCB parsed from the second word |
| DMA | 0080h |
| User area | 0 |

On a utility load the first word is the keyword, so 005Ch holds `DIR`
or `COPY` and 006Ch the first operand. A tail of 127 characters has
no zero after it, since that byte is 0100h.

The file must end below the page held at 0007h. A shell can ignore HL,
B and C. The standard shell compares HL with its own end address to
detect a truncated file.

The command stack has 54 bytes below SP. BDOS calls use the BDOS
stack. Direct BIOS calls, `TEC_SVC` services, console drivers and
interrupts use the caller's. A shell that does more than call BDOS
should set its own stack and can still leave through `jp 0`.

These loads skip the application launch hook, which stays armed for
the next program.

## Refusals

Before entering the shell the ROM refuses a file that is missing,
empty or too large for memory. It also refuses the earlier callback
shell, which begins with the bytes C9h, `T`, `S`, 02h. It prints
`SHELL.COM?`, sets FF00h, clears the selection and carries on with the
rest of the line and any open script. A following `&` piece is skipped
and a `!` piece runs. The recovery prompt follows.

A card read error while loading is a BDOS error. The ROM prints the
error and waits for a key, then drops the rest of the line. On a
prompt load the selection is already clear and the recovery prompt
follows. On a utility load the selection remains, so the next prompt
load meets the error once more before the recovery prompt.

An explicit `A:SHELL.COM DIR` that is missing or too large is refused
as `A:SHELL.COM?` like any other command and keeps the selection until
the next load. An empty or callback file given that way prints
`SHELL.COM?` and clears it.

The ROM cannot detect damaged instructions in a readable file.

## The prompt

With an empty tail the shell obtains a command line however it likes.
A typed line, a menu choice and a selected file are all suitable.

1. Read or build the line.
2. Place the line in a 128-byte buffer as up to 127 characters followed
   by a zero. It holds no CR or LF.
3. Set the DMA to the buffer with BDOS 26.
4. Call BDOS 47.

BDOS 47 copies all 128 bytes and warm boots. It returns only for an
invalid line, with A = FFh and nothing changed. The ROM then runs the
line under the rules in
[Lines and separators](shell.md#lines-and-separators), including `!`
and `&`. An empty line is valid and brings the prompt back. When
nothing is pending the ROM loads the shell again.

### Line input and history

The first BDOS 10 call after a prompt load offers the ROM's history on
Up and Down, and the line it returns is added to the history. Later
BDOS 10 calls in the same load have no history.

The buffer of that first call can be any size. The history keeps lines
of up to 93 characters, and a recalled line longer than the buffer's
maximum is cut to fit. A maximum of zero recalls nothing.

A line submitted without BDOS 10, for example from a menu, is neither
echoed nor added to the history.

### The prompt text

The shell draws its own prompt. Service 20, `TN_PRMPT`, takes a drive
number in E, 0 for A, and prints the drive and its volume label
without the closing `>` ([rom-services.md](rom-services.md)).

### Leaving

A return from the prompt without a submitted line leaves the shell.
`ret` with the original stack pointer, `jp 0` and BDOS 0 all do this.
The ROM clears the selection and shows the recovery prompt. Running
`A:SHELL.COM` selects the shell again.

A return leaves the shell only when no line drop is pending. These
set one during a prompt load, and the ROM then loads the shell again
instead:

- Ctrl+C on an empty line at the shell's BDOS 10
- a BDOS error exit
- Ctrl+C at a `TN_PAGE` pause, or Ctrl+S then Ctrl+C during output
- a write that could not be flushed at warm boot
- a saved drive that could not be selected again at warm boot

The last two also discard a line just submitted through BDOS 47. An
unwritten block is kept for another attempt.

The ROM counts the prompt loads that follow one another with no
submitted line between them. A line submitted through BDOS 47 clears
the count, an empty line included, unless the warm boot that follows
discards it. Utility loads are not counted.
After three such prompt loads the ROM refuses the fourth as it refuses
an unusable file: it prints `SHELL.COM?`, sets FF00h, clears the
selection and shows the recovery prompt. One Ctrl+C at the prompt
keeps the shell and three in a row leave it. A shell that meets a
drive error at every prompt stops at the recovery prompt in the same
way. Running `A:SHELL.COM` selects the shell again and starts the
count from zero.

A shell that submits lines for ever is left alone, since each line is
an accepted one. A shell that crashes or loops inside itself never
returns to the ROM. Reset with a keypad key held to reach the recovery
prompt.

## Commands the ROM keeps

The ROM runs these itself, with a shell selected or not.

| Command | Purpose |
| --- | --- |
| `CD` | Put a volume on a drive |
| `CON` | Choose the console display |
| `UNLOAD` | Remove the lowest resident service |
| `ECHO`, `PAUSE` | Script output and a key wait |
| `D:` | Change the current drive |
| `EXIT` | Clear the shell selection and drop the rest of the line |
| `NAME` | Run `NAME.COM`, `NAME.SVC` or `NAME.CMD` |

`EXIT` is recognised only while a shell is selected. It takes no
operand, so `EXIT X` is refused as `EXIT?` and the shell stays. An
open script continues after it.

## Utility commands

While a shell is selected the ROM reserves eight names ahead of file
lookup.

```text
DIR  CLS  COPY  TYPE  ERA  DEL  REN  SERVICES
```

The keyword must be followed by a space or the end of the piece. For
one of these the ROM loads `A:SHELL.COM` with the whole command as its
tail, so `DIR /W B:` arrives as the nine-character tail `DIR /W B:`
preceded by its count. The shell runs the command and returns in any
of the ordinary ways. The ROM then continues the line.

The ROM prints no new row before a utility. The cursor is on the row
of the typed or echoed command, so a utility starts its output with
CR LF. An explicit `A:SHELL.COM DIR` is the exception, since the ROM
has already started a row for it.

After a piece ends the ROM starts a new row before the next prompt or
the next echoed piece. A utility or a program that clears the screen
as it leaves calls service 30, `TN_FRESH`, with C = 30 through
`TEC_SVC` ([rom-services.md](rom-services.md)). The ROM then skips
that one new row and the prompt lands on the top row. The standard
shell's `CLS` does this. The call needs ABI 6.9. An earlier ROM returns
`TN_EBAD` with carry set and starts the row as before.

A utility reports its result with BDOS 108, with the code in DE. The
ROM sets the code to zero before each piece, so a utility that makes
no call reports success. A code from FF00h to FFFEh is a failure and
stops a following `&` piece. DE = FFFFh reads the code without
changing it. A shell that lacks a utility should print the tail with a
question mark, set FF00h and return.

A filename with its type, a drive prefix or a trailing dot bypasses
the reservation, so `COPY.COM`, `A:COPY` and `COPY.` run a file of
that name. `A:SHELL.COM DIR /W` runs one utility from the shell's
prompt, from the recovery prompt and under a resident shell. Without
a selected shell the eight names use ordinary file lookup.

## Memory and lifetime

The shell occupies the TPA only while it runs. A program started from
a line can use all memory up to the address at 0006h and overwrite the
shell completely. Nothing in the TPA survives from one load to the
next, and the ROM offers a shell no private memory. A shell that keeps
state, such as two panel positions, stores it on the card or in a
resident service.

| Survives between loads | Reset at each warm boot |
| --- | --- |
| The pending line, its position and the open script | DMA, to 0080h |
| The last return code | The BDOS error mode and read-only vector |
| The current drive at 0004h and the I/O byte | The pager's row count |
| Mounted volumes and their labels | Maskable interrupts, disabled |
| The command history | RST 1 to 6 and the service entry |
| Resident services and the launch hook | Console scroll region and any display loan |
| The count of prompt loads since the last submitted line | The `TN_FRESH` request, at the next prompt or piece |

The ROM loads the shell once for each prompt and once for each utility
command. A line such as `TAS X &X !TED X.ASM` loads no shell between
its programs. A program or utility that submits a line through BDOS 47
replaces the pending line. The ROM echoes that line, and an open
script continues after it.

Ctrl+C on an empty line at a program's line input and a BDOS error
exit drop the rest of the line. The ROM then returns to the script or
the prompt. Ctrl+C at `PAUSE` also ends the script.

The block cache holds 15,360 bytes shared with directory blocks. A
shell image that fits stays in it between prompts. A larger one is
read from the card at every prompt.

## Recovery

Holding a keypad key through reset skips `STARTUP.CMD` and gives the
recovery prompt. From there `CD ?` lists the card's volumes, `CD A:NAME`
mounts one with a working shell and `A:SHELL.COM` starts it. The
recovery prompt has the line editor and history, runs programs, services
and scripts and applies the same separators.

A reset keeps each drive's volume. After `CD A:OTHER` a reset stays on
`OTHER`. Switching the power off and on restores the card's own drives.

## A minimal shell

[minshell.asm](../test/programs/minshell.asm) is a complete replacement
in 99 bytes. It prompts, reads a line with BDOS 10 and submits it with
BDOS 47. It refuses every utility tail with FF00h. Under it the ROM
still runs programs, services, scripts, chains, `CD`, `CON`, `ECHO`,
`PAUSE` and `EXIT`. Its test in `test/transient.test.mjs` traps every
BDOS call it makes and checks chains, a script, a refused utility,
history, a line of 127 characters, an empty line, Ctrl+C at its prompt,
leaving by each kind of return and starting again.
`test/shell-repairs.test.mjs` covers a recall into a short buffer, the
three-load rule, a utility under a resident shell and the prompt after
`CLS`.

## Checklist for a replacement

- Loads at 0100h and ends below the page held at 0007h.
- Lives on drive A in user area 0.
- Does not begin with C9h, `T`, `S`, 02h.
- With an empty tail, submits one line through BDOS 26 and BDOS 47.
- With a tail, starts a new row, runs that command and sets the BDOS
  108 code.
- Uses its own stack beyond a few BDOS calls.
- Returns through `ret`, `jp 0` or BDOS 0.
- Keeps nothing in the TPA between loads.
