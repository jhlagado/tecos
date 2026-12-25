# Shells and the ROM prompt

## The transient shell

The starter card's `STARTUP.CMD` starts `SHELL.COM` on every volume that
can be mounted on drive A. `SHELL.COM` is the one shell, loaded from A:
for each prompt and each of its commands.

On the starter card, try

```text
ECHO first!ECHO second
SERVICES
EXIT
A:SHELL.COM
```

The first line prints both words. The service list shows the installed
drivers. The shell takes no resident pages. `EXIT` leaves the drivers
in place and returns to the ROM prompt. The last command starts the
transient shell again. On a card of your own, copy `SHELL.COM` from the
starter card, or assemble `programs/shell.asm` with TAS, into user area
zero of A and run it from the bare prompt or name it in `STARTUP.CMD`.

The ROM reads scripts and splits each line in its 128-byte buffer.
It keeps the next offset and condition outside the TPA, separate from
the keyboard count. It finishes pending work before loading the prompt.
A native chain such as `TAS X &X !TED X.ASM` requires no shell loads
between programs. Each shell utility runs as a separate COM invocation.
`EXIT` cancels the pending suffix.

A COM program starts at 0100h with 0000h on the stack. A final `ret`
with the original stack pointer, `jp 0` and BDOS function 0 all reach
warm boot. A program that changes stacks must restore the original SP
before relying on that return word. The program may use memory right
up to the usual limit at 0006h, overwriting the entire transient shell.

## A replacement SHELL.COM

`SHELL.COM` is an ordinary program, so another shell can take its
place. [The replacement shell interface](shell-interface.md) states the
entry conditions, the BDOS 47 hand-off, the eight utility names and the
recovery behaviour, with a minimal working shell.

This ROM and the starter image from revision 46 go together. The ROM
rejects the earlier TS version 2 shell before execution, reports
`SHELL.COM?` and leaves the recovery prompt available. Keep a backup of
an older card.

The [standard implementation](../programs/shell.asm) loads at 0100h. While
`DIR` runs, its directory table occupies 1000h–313Fh, with its work FCB and
its 48-byte stack above it.

## With no shell

The recovery prompt runs the same chain language without the shell.
It supports `CD`, `CON`, `UNLOAD`, `ECHO` and `PAUSE`. Shell utility
names use normal file lookup here.

- A bare `NAME` tries `NAME.COM`, `NAME.SVC`, `NAME.MN3` and then
  `NAME.CMD`. COM searches the current drive then A: unless a drive was named,
  and so do SVC and MN3: `tbug step` at `B:WORK>` finds `A:TBUG.SVC`. CMD is read from the named
  or current drive only. A built-in wins over a file of the same name.
  A found but unloadable executable
  stops the search. `NAME.` keeps its COM-only meaning. An explicit `.COM`,
  `.SVC`, `.CMD` or `.MN3` selects only that type; other explicit types produce
  `NAME.EXT?` with FF00h before any load.
- `NAME.MN3` is a MON-3 program, raw code for 4000h entered at its first byte.
  It is found as a COM file is, on the named drive or the current one then A:,
  and a bare `NAME` finds it too. It runs under the resident `MON3.SVC`, on MON-3's
  stack at 0880h, and a `ret` returns to the prompt. Without the service the
  reply is `MON3?`, and no script of the same name is tried.
- The prompt is the same with the shell and without: the drive and its
  volume, `A:SYSTEM>`, or `C:>` for a drive with none.
- The editor and the history work at the bare prompt.
- Scripts and every line of `STARTUP.CMD` run.

## Lines and separators

A line is split into pieces at separators, and each piece runs in turn:

- `!` always separates. After it the next piece runs whatever the last
  command returned, as in CP/M 3. `TAS X!TED X.ASM` comes back to TED after a
  failed build.
- `&` separates only after a blank (a space or a tab) or another separator.
  After it the next piece runs only if the last command did not fail: a
  failure is a code from FF00h to FFFEh, CP/M 3's range, read with BDOS 108.
  `TAS X &X` runs `X` only if the build succeeded.
- An `&` inside a word is text: `OK&TYPE` is one name, and a tail such as
  `MBASIC /M:&HE000` passes whole.
- A run of separators and blanks is one separator. It is conditional when it
  holds only `&`, and unconditional when it holds any `!`: `A &&B` is
  conditional, `A &!B` and `A !&B` run B.
- A skipped piece leaves the code as it is, so the next `&` tests the same
  code: in `A &B &C` with A failing, B and C are both skipped; in `A &B !C`, C
  runs. A skipped piece is not echoed: typed after a failed build, `TAS X &X`
  shows the line, TAS's message and the next prompt, and no `A>X`.
- A refused command and the built-ins' failures (`NO FILE`, `FILE EXISTS`, a bad
  `REN` and the rest) set FF00h, as they always have.
- Each new line runs whatever the last line returned. A line whose first
  character after blanks and `!` is `&` is refused, `&WORD?` with FF00h, and
  none of it runs: it would test the last line's code.
- Each piece after the first is echoed after its own prompt, up to its
  separator. A piece ends before the blanks that come before its separator, so
  `TAS X &X` gives `TAS` the tail ` X`, and `OK<tab>&X` runs `OK` as `OK &X`
  does. Blanks at the end of a line stay, as they do with no shell: a tab
  there is refused as part of the last word, so `TYPE HELLO.TXT<tab>` gives
  `HELLO.TXT<tab>?`, as in CP/M 2.2. A script line is read the same way.
- A line holds at most 127 characters, typed, from a script or by function 47.
  A function 47 line takes the same rules.
- ^C at a program's line input, a BDOS error's exit and a write lost at warm
  boot drop the rest of the line; so does ^C at `[more]`. Esc and `Q` at
  `[more]` stop only the listing. A drop ends only the current line: a script,
  or the rest of `STARTUP.CMD`, goes on with its next line.

### Two departures from CP/M 3

- `&` is a separator after a blank. CP/M 3 has no `&`, so a CP/M 3 command line
  that holds ` &` is split here.
- CP/M 3's `:` prefix, a conditional command, is gone. `&` takes its place
  between pieces. A piece starting `:` is refused as a bad name, with FF00h.

## `.CMD` scripts

Scripts are the ROM's from ABI 6.7, with the shell or without. Typed,
`NAME.CMD` runs a script, and a bare `NAME` selects it when no COM, SVC or MN3
file of the name comes first. A ready resident service keeps its priority
even after its source file is removed: `MON3` starts `MON3.SVC` when no
`MON3.COM` exists.

1. The file is read from the drive named, else the current one, with no
   fallback to A:. With no file the ROM says `NAME.CMD?`, with FF00h.
2. It is text, read 128 bytes at a time, as many records as it has. It ends at
   1Ah, a zero byte or the end of its last record.
3. A line ends at CR, LF or CR LF. Its first 127 characters are kept; the rest
   of it is read and dropped.
4. Empty lines and lines whose first character is `;` are passed over and not
   echoed. A `;` after blanks is not a comment: the CCP refuses it as a bad
   name. A line of only blanks and `!` is passed over too.
5. The ROM echoes each runnable piece. Scripts run with typed command error
   reporting.
6. Scripts do not nest: a `NAME.CMD` in a script is refused (`NAME.CMD?`,
   FF00h) and the next line runs. Text after `NAME.CMD` is ignored. The pieces after `NAME.CMD` on its line run first, then the script.

Programs read the keyboard as usual while a script runs, and no typed line is
taken until the script ends. The script's record is read again by number at
each line, so programs and the shell's commands may use the record buffer and
0080h between lines.

## `STARTUP.CMD`

After a reset, and never at a warm boot, the ROM opens `A:STARTUP.CMD` as a
script of startup origin and runs every line. Its lines have the startup
line's quiet paths: a device's absence and the VDP width line are not
refused. A keypad key held through reset skips the file.

The standard card selects `SHELL.COM` first. The ROM goes on reading the
startup file and loading drivers, and loads the shell for the first prompt
when the file ends. Typing `STARTUP.CMD` runs the file again, as a typed
script.

## Quick help

Type `HELP` at the prompt for the starter card's quick reference.
It lists the main commands, applications and console choices. On the
20-column LCD, Space continues at the blinking pager cursor and Esc
returns to the prompt on the current drive.

## Drives and volumes: `CD`

CD changes the directory presented by a drive by selecting a named on-card
volume. A: to D: are equal drives, and each presents one volume, or none.
The commands below work at the bare ROM CCP as with the shell.
The prompt shows the drive and its volume: `B:GAMES>`; a drive with no volume
shows `C:>`. A command not found on the
current drive runs from A:, as if A: were always on the path.

| Typed | Result |
| --- | --- |
| `CD NAME` | puts `NAME` on the current drive, A: included; the prompt then shows it |
| `CD D:NAME` | puts `NAME` on D:, showing `D:NAME` when D: is not the drive you are on, which is unchanged |
| `CD` | the current drive's volume, read from the card again: `B:GAMES` |
| `CD D:` | D:'s volume, the same way |
| `CD ?` | each of the card's volumes, in the card's order, with its drive |

`CD` of the volume already on the drive mounts nothing. A volume
on another drive is refused, naming that drive (`GAMES is on B:`), since a
volume is never on two drives; no such volume is `NAME?`; a name of more than
11 characters, a drive past D: or text after the name or after `?` is `CD?`;
and a mount the ROM refuses, a volume too large for the drive's slot or a
cache line that the card will not take, is `CD FAILED`, the drive keeping
its volume. Each refusal sets FF00h. To take a volume off a drive, put
another there: the drive then frees the first.

`CD` is the ROM's: it uses the ROM's volume services (`TN_MOUNT` and `TN_DESC`,
[rom-services.md](rom-services.md)), and the mount writes every changed cache
line first, puts the volume on the drive and resets it, and on the drive you
are on selects it again. `CD ?` lists without the pager. Each prompt reads the
drive's label afresh from the ROM's volume table, which is in memory, so a
program that calls `TN_MOUNT` itself is shown at the next prompt.

The drive you are on is written behind, and logging onto another drive or
`CD` moves it ([recovery.md](recovery.md)). A program that selects a drive by
BDOS 14 and comes back with no warm boot leaves the prompt on that drive and
the logged drive where it was, so the drive shown is written through until the
next drive change or warm boot; nothing on the starter card does it.

**`CD` on A:.** The commands found on A: follow its volume: after `CD A:WORK`,
`SAY` is `SAY?`, and `CD A:SYSTEM` brings them back. A reset keeps the drives'
selection, so after `CD A:` to a volume with no `SHELL.COM`
(`CD A:WORK` on the starter card) a reset gives the bare prompt on that volume,
`A:WORK>`. The shell is reloaded from A: for each prompt, so on such a volume
the next prompt is the bare CCP's. The ROM's `CD` remains available. Type
`CD ?`, `CD A:SYSTEM` and `SHELL.COM` to restore the shell.
Power off and on gives the card's own drives and the shell again; on the
web page, Power cycle.

**`CD` in a script.** `CD` of the drive a script is read from is refused, `CD?`
with FF00h, and the script goes on: its next record would be read from another
volume. `CD C:GAMES` in `STARTUP.CMD` works, and the file goes on. A script's
own drive is fixed when it opens, so a drive change in a script of more than
one record still reads it from its own drive.

## `DIR`

The shell's `DIR`, `DIR NAME.EXT`, `DIR D:` and `DIR D:F?.DAT` list one file
per row, with the complete filename followed by its size in bytes. The
filename is left-aligned in twelve columns, with no gap before its real
extension; an extensionless name has no trailing dot. The size is
right-aligned in another eight columns. For example:

```
SHELL.COM       1981
SAY.COM          128
X.DAT         128128
```

Sizes have the same meaning as BDOS 35: the highest logical end record times
128, including sparse extents and the final record's padding. The summary
gives the file count and total bytes, then free space from BDOS 46 times 128
and the drive's volume. Hidden (SYS) files are omitted. With no visible
match, an empty drive or a pattern that matches nothing, the summary says
`0 files, 0 bytes` with the free space, and `DIR` succeeds. Rows keep the
two-group directory order. A row is 20 columns, within the LCD's 20 and the
GLCD's 21, and long listings pause through the pager.

`DIR /W` packs the names a space apart, `NAME.TYP`, a new row when the
next would not fit the console's width, with no summary. When nothing
matches it says `NO FILE`.

**Its cost.** A first search combines each name's extent sizes in a table.
Two more searches then produce the rows, with no BDOS 35 scan and search
restart for each large file. The table holds up to 512 names, as many as a
G1M, G2M or G8M directory holds, so it never fills. It takes 8,512 bytes of the
TPA, 1000h–313Fh, while `DIR` runs; a service never takes the TPA below 7A00h.

`DIR` takes about twice `DIR /W`'s time, its rows holding about twice the
characters, whatever the files' sizes. `test/dir-cost.test.mjs` times both on
G8M volumes of 452, 352 and 181 files at 4 MHz on the serial console, each
including the shell's load from A:. So a file over 32 KiB
on a G2M or G8M volume, or over 16 KiB on a G1M, which has more than one directory
entry, no longer slows `DIR`. `DIR /W` is the fast listing, at half the time.

Ordinary drive and read errors keep their BDOS handling.

## `CLS`, `ECHO` and `PAUSE`

The ROM runs `ECHO` and `PAUSE` even before shell selection.
The shell supplies `CLS`.

- `CLS` sends `ESC [ H ESC [ 2 J`: the VDP's screen, the GLCD's, the LCD's or
  the terminal's screen clears before the next prompt. It then calls
  `TN_FRESH`, so the prompt is on the top row.
- `ECHO text` prints the text as typed. The ROM folds the rest of a line to
  upper case, but not `ECHO`'s or `PAUSE`'s text. `SHELL.COM` receives each
  command already folded by the ROM.
- `PAUSE` shows `[more]`, the pager's word, and `PAUSE text` the text; either
  waits for a key. Any key goes on; ^C ends the script and the rest of the
  line, with FF00h.

## The built-ins

- `TYPE NAME` shows a text file through the pager, to 1Ah.
- `ERA PATTERN` erases the files that match; `*.*` asks `ALL (Y/N)?` first,
  and only a `Y` erases. `DEL` is `ERA` by another name.
- `REN NEW=OLD` renames a file; `FILE EXISTS` if the new name is taken.
- `COPY SOURCE DEST` copies one file ([compatibility.md](compatibility.md)).
- `SERVICES` lists each loaded service, the newest first: its name and its
  pages.
- `DIR`, above. `CD`, `CON`, `UNLOAD`, `ECHO` and `PAUSE` go to the ROM.

## The ROM's editor, pager and history

All three are the ROM's, at the bare prompt and under the shell alike.

- The editor is BDOS 10's, for the prompt and for programs. Left and Right
  move the cursor; a printable key or tab goes in at it; BS or DEL takes the
  byte before it. CR or LF ends the line, and so does filling it. ^C on an
  empty line drops the rest of the line and warm boots, with no echo; on a
  line with text it is ignored. Other keys, ^P and modified arrows among
  them, are ignored.
- The history keeps the lines typed at the prompt, newest first, in 95 bytes
  with a zero after each, so a line of more than 93 characters is not kept,
  nor an empty one. A repeat is kept again. Up shows an older line and Down a
  newer one, past the newest an empty line; recall replaces what was typed.
  Up and Down work only at a prompt: a program's line input ignores them.
- The pager pauses a listing with the console's size: on serial one row before
  a full screen (80 by 24), at `[more]` on a row of its own; on the LCD, the
  GLCD or the VDP with all its rows written, before the line feed that would
  scroll the first away, with a block on the bottom-right cell (on the LCD its
  blinking cursor, [console.md](console.md#lcd)). Each prompt starts a new page. Any
  key goes on; Esc or Q stops the listing; ^C stops it and drops the rest of
  the line. The shell's `DIR` and `TYPE` page through it, as `TN_PAGE`.

## Recovery

If a program crashes, hangs or overwrites the shell, a reset recovers, and a
key held through reset skips `STARTUP.CMD` and gives the bare prompt.

## Enter on install

A service's execution record ([services.md](services.md)) has state bit 1, set
in the file, when the service asks to be entered as it installs. Typing
`NAME.SVC [tail]`:

1. enters the one installed service whose ready record has bit 1 and holds
   `NAME`, reading no file;
2. refuses two or more such copies, `NAME.SVC?` with FF00h;
3. otherwise installs the file, then enters it if its record has bit 1, or
   removes it and refuses the line if its `INIT` never set ready.

The entry gets A = FFh when the line came from `STARTUP.CMD`, else 0, and the
tail as a `.COM`'s. A service with no record, or with bit 1 clear, installs
only, and each typing installs another copy. No switch is parsed: an old
`NAME.SVC /E` line enters the service with `/E` as its tail.
