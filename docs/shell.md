# Shells and the ROM prompt

## The transient shell

The starter card's `STARTUP.CMD` starts `SHELL.COM` on every volume that
can be mounted on drive A. From revision 43, `SHELL.COM` is the only shell supplied.
Cards from revision 40 or 41 keep the resident shell they were
saved with. `npm run transient` writes the built `SHELL.COM` and a copy of
`dist/starter.img` to `build/transient/`. Given an earlier card, its tool
`tools/transient.mjs` adds `SHELL.COM` and replaces each `SHELL.SVC` line.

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
transient shell again. On a card of your own, put the built
`build/transient/SHELL.COM` in user area zero of A and run it from the
bare prompt or name it in `STARTUP.CMD`.

The CCP splits the line in its 128-byte buffer. During a command, the
input count byte holds the offset of the next piece, with bit 7 set for
a conditional command. The same rules for `!`, `&`, function 47 and
return codes apply as in the resident shell. The CCP reloads the shell
for the next prompt or piece, including after a shell built-in. Skipping
several failed conditions takes one load. A new selection of the same
transient shell keeps the remaining commands. `EXIT` or a resident shell
taking the prompt cancels them. Unloading that resident returns to the
bare prompt.

A COM program starts at 0100h with 0000h on the stack. A final `ret`
with the original stack pointer, `jp 0` and BDOS function 0 all reach
warm boot. A program that changes stacks must restore the original SP
before relying on that return word. The program may use memory right
up to the usual limit at 0006h, overwriting the entire transient shell.

## A replacement SHELL.COM

The file must resolve to A:SHELL.COM. A different name or an ordinary
COM without the signature takes the normal program entry. On an automatic
reload, a missing file, read failure or invalid header returns control
to the bare CCP. Keep a valid copy on each volume you select as A.

| Address | Contents |
| --- | --- |
| 0100h | C9h, a return when launched as an ordinary COM |
| 0101h | The two ASCII bytes `TS` followed by version 2 |
| 0104h | Little-endian address just beyond the file image, before record padding |
| 0106h | Jump to the input routine |
| 0109h | Jump to the command routine |

The CCP calls 0106h with DE pointing to 128 bytes. Read the next script
line with TN_SCRPT or, if none is pending, read the keyboard. The first
BDOS 10 call has access to history. Use a private counted input buffer
and return up to 127 characters followed by zero at the original DE.
Return FFh in A for a startup line and zero otherwise.

At 0109h DE points to one zero-terminated command. A is 1 for a piece
to echo after the prompt and zero for one already shown. B holds the lowest
resident page or zero and C the stub page. Return A equal to zero to
pass the command to the CCP, 1 after completing it and setting the result
through BDOS 108, or 2 to exit. Leave the text beyond its terminator
alone. Both routines must restore the stack before returning. Keep any
state needed across loads outside the transient image. The ROM checks
the signature and record count. It cannot check the behaviour of the
replacement code.

The [standard implementation](../programs/shell.asm) shares its command
handlers with the resident shell. Its directory table occupies
1000h–313Fh with an FCB and stack above it. The directory table described
below at 0100h belongs to the resident version.

## The resident shell on older cards

The CCP in ROM holds the primitives a prompt needs. It runs a `.COM`, a
`.SVC` or a `.CMD` script, changes drive, and has the built-ins `DIR`, `CD`,
`CON`, `UNLOAD`, `CLS`, `ECHO` and `PAUSE`. Its prompt shows the drive's
volume, `A:SYSTEM>`. Its line input is an editor with a history, recalled
with Up and Down. `DIR` pauses one row short of a full screen at `[more]` on
serial, and on a screen after every row, with a block on its bottom-right
cell. After a reset it runs `A:STARTUP.CMD`, every line.

`SHELL.SVC` is a resident service that takes over the prompt through the
ROM's shell hook. It adds:

- lines of several commands joined by `!` and `&`;
- `DIR` with each file's size, `TYPE`, `ERA`, `REN`, `COPY`, `DEL` and
  `SERVICES`, from the overlay at the back of `SHELL.SVC`;
- script-drive protection for `CD`, which the ROM runs.

The ROM's editor, history, pager, scripts, `CLS` and prompt serve the shell
too: it pages through `TN_PAGE`, shows its prompt through `TN_PRMPT` and
reads each script line through `TN_SCRPT` (ABI 6.7).

Every other command it hands back to the ROM to run. Typing `SHELL.SVC`
installs it, and a `STARTUP.CMD` that starts with `SHELL.SVC`, as starter
cards 40 and 41 have, puts it in after every reset. A key held through reset
skips `STARTUP.CMD`, and the bare prompt comes back.

`SHELL.SVC` occupies 5 pages: a 1,280-byte allocation holding its image, 1,021
bytes, and 149 bytes of extra RAM. Its six commands are its overlay, read into
the TPA when one runs ([below](#the-overlay)). Its work FCB and its 48-byte
stack are in the TPA too, at 2240h–22FFh, between `DIR`'s table and the
overlay: none of them holds anything from one prompt to the next. The
census's workload takes 12 to 24 bytes of that stack, and no path may take
more than 36 (`test/shell.test.mjs` and `test/dir-aggregation.test.mjs`, which
watch the stack pointer). It declares none of the BDOS's, BIOS's or CCP's
stacks, so `VDP.SVC`, `GLCD.SVC` and `MON3.SVC` install beside it. With the
shell alone the word at 0006h is B400h on the starter card, a TPA of 45,824
bytes, five pages below the 47,157 bytes the starter card leaves with
`SHELL.COM`. It parses names with the ROM's `TN_PARSE`, and its `INIT` refuses a ROM
before ABI 6. On a ROM before 6.7, which has no `TN_SCRPT`, it runs no
script lines.

## With no shell

The bare prompt behaves as a CP/M 2.2 CCP:

- `!` and `&` are ordinary characters. `DIR!TYPE X` is one word, refused as
  `DIR!TYPE?`.
- `TYPE`, `ERA` and `REN` are the shell's: the ROM refuses each, `TYPE?`,
  `ERA?` or `REN?` with FF00h. `COPY`, `DEL` and `SERVICES` are names like any
  other: `NAME?` with FF00h, unless a `.COM` of the name exists.
- A bare `NAME` tries `NAME.COM`, then `NAME.SVC`, then `NAME.CMD`. COM
  searches the current drive then A: unless a drive was named, and so does
  SVC: `tbug step` at `B:WORK>` finds `A:TBUG.SVC`. CMD is read from the named
  or current drive only. A built-in always wins: `DIR`, `CD`, `CON`,
  `UNLOAD`, `CLS`, `ECHO` and `PAUSE` are the ROM's, and with the shell
  `TYPE`, `ERA`, `REN`, `COPY`, `DEL` and `SERVICES` are its own, so a script
  of the same name runs only as `NAME.CMD`. A found but unloadable executable
  stops the search. `NAME.` keeps its COM-only meaning. An explicit `.COM`,
  `.SVC` or `.CMD` selects only that type; other explicit types produce
  `NAME.EXT?` with FF00h before any load.
- A function 47 line is echoed after the prompt and runs whole, as one
  command: `ECHO X!ECHO Y` is `ECHO` with the text `X!ECHO Y`.
- `DIR` is the ROM's packed listing ([below](#dir)).
- The prompt is the same with the shell and without: the drive and its
  volume, `A:SYSTEM>`, or `C:>` for a drive with none.
- The editor and the history work at the bare prompt.
- Scripts and every line of `STARTUP.CMD` run.

TED's build line, `A:TAS NAME!A:TED`, needs the shell to come back to TED. With
no shell the ROM runs such a line whole: TAS gets the rest as its tail and
still builds, and the prompt comes back in place of TED.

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
`NAME.CMD` runs a script, and a bare `NAME` selects it when neither a COM nor
an SVC of the name comes first. A ready resident service keeps its priority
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
   name. Under the shell, a line of only blanks and `!` is passed over too.
5. Each line is echoed whole after the prompt, then runs as a typed line, so
   no startup quiet path holds.
6. Scripts do not nest: a `NAME.CMD` in a script is refused (`NAME.CMD?`,
   FF00h) and the next line runs. Text after `NAME.CMD` is ignored. Under the
   shell, the pieces after `NAME.CMD` on its line run first, then the script.

Programs read the keyboard as usual while a script runs, and no typed line is
taken until the script ends. The script's record is read again by number at
each line, so programs and the shell's commands may use the record buffer and
0080h between lines. `TN_SCRPT` gives a shell the next line
([rom-services.md](rom-services.md)).

## `STARTUP.CMD`

After a reset, and never at a warm boot, the ROM opens `A:STARTUP.CMD` as a
script of startup origin and runs every line. Its lines have the startup
line's quiet paths: a device's absence and the VDP width line are not
refused. A keypad key held through reset skips the file.

The standard card starts `SHELL.COM`, which reads subsequent lines through
the ROM script service. The CCP handles chaining between commands.
When a line installs `SHELL.SVC`, the shell takes the prompt and reads the
file's next lines from the ROM, with the same quiet paths. A later `SHELL.SVC`
line enters the shell again and the file goes on. Typing `STARTUP.CMD` runs
the file again, as a typed script.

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

`CD` is the ROM's, which the shell hands it after its script check: it uses
the ROM's volume services (`TN_MOUNT` and `TN_DESC`,
[rom-services.md](rom-services.md)), and the mount writes every changed cache
line first, puts the volume on the drive and resets it, and on the drive you
are on selects it again. `CD ?` lists without the pager. Each prompt reads the
drive's label afresh from the ROM's volume table, which is in memory, so a
program that calls `TN_MOUNT` or `TN_UNMNT` itself is shown at the next prompt.

The drive you are on is written behind, and logging onto another drive or
`CD` moves it ([recovery.md](recovery.md)). A program that selects a drive by
BDOS 14 and comes back with no warm boot leaves the prompt on that drive and
the logged drive where it was, so the drive shown is written through until the
next drive change or warm boot; nothing on the starter card does it.

**`CD` on A:.** The commands found on A: follow its volume: after `CD A:WORK`,
`SAY` is `SAY?`, and `CD A:SYSTEM` brings them back. A reset keeps the drives'
selection, so after `CD A:` to a volume with no `SHELL.COM` or `SHELL.SVC`
(`CD A:WORK` on the starter card) a reset gives the bare prompt on that volume,
`A:WORK>`. The transient shell is reloaded from A: for each prompt, so on such
a volume the next prompt is the bare CCP's. With the resident shell, before a
reset its `DIR` is the ROM's and its other commands say `NO OVERLAY`,
as their overlay is read from the file it was installed by. The ROM's `CD` remains available. Type `CD ?`, `CD A:SYSTEM` and `SHELL.COM`,
or `SHELL.SVC` for the resident shell, to restore the shell.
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
SHELL.COM       2176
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

The ROM's `DIR`, at the bare prompt and as `DIR /W` under the shell, with no
overlay read, packs the names a space apart, `NAME.TYP`, a new row when the
next would not fit the console's width, with no summary. When nothing
matches it says `NO FILE`.

**Its cost.** A first search combines each name's extent sizes in a table.
Two more searches then produce the rows, with no BDOS 35 scan and search
restart for each large file. The table holds up to 512 names, as many as a
G1M, G2M or G8M directory holds, so it never fills. It takes 8,512 bytes of the
TPA, 0100h–223Fh, while `DIR` runs, and the overlay the TPA from 2300h; a
service never takes the TPA below 7A00h.

`DIR` takes about twice `DIR /W`'s time, its rows holding about twice the
characters, whatever the files' sizes. On a G8M volume at 4 MHz on the serial
console: 452 files, all but one of a single record, 41.9 s against 21.5 s; 352
files, 100 of them of 40 KiB, 33.7 s against 16.9 s; 181 files, 180 of them of
40 KiB, 17.8 s against 9.0 s (`test/dir-cost.test.mjs`). Those include reading
the overlay from A:, about 1.3 s with A:'s blocks out of the cache, as after a
listing that large. So a file over 32 KiB
on a G2M or G8M volume, or over 16 KiB on a G1M, which has more than one directory
entry, no longer slows `DIR`. `DIR /W` is the fast listing, at half the time.

Ordinary drive and read errors keep their BDOS handling.

## `CLS`, `ECHO` and `PAUSE`

All three are the ROM's, with the shell or without.

- `CLS` sends `ESC [ H ESC [ 2 J`: the VDP's screen, the GLCD's, the LCD's or
  the terminal's then holds only the prompt, on its top row.
- `ECHO text` prints the text as typed. The ROM folds the rest of a line to
  upper case, but not `ECHO`'s or `PAUSE`'s text; the shell folds only a
  piece's first word to match its built-ins, and its commands fold their own
  operands.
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
- `DIR`, above. `CD`, `CON`, `UNLOAD`, `CLS`, `ECHO` and `PAUSE` go to the ROM.

## The ROM's editor, pager and history

All three are the ROM's, at the bare prompt and under the shell alike.

- The editor is BDOS 10's, for the prompt and for programs. Left and Right
  move the cursor; a printable key or tab goes in at it; BS or DEL takes the
  byte before it. CR or LF ends the line, and so does filling it. ^C on an
  empty line drops the rest of the line and warm boots, with no echo; on a
  line with text it is ignored. ^P toggles the printer echo. Other keys,
  modified arrows among them, are ignored.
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

## The overlay

`DIR`, `TYPE`, `ERA`, `REN`, `COPY` and `SERVICES` are not resident. Their
code, 1,727 bytes, is assembled for the TPA at 2300h and kept at the back of
`SHELL.SVC`, from a record of its own, after the relocation data the loader
reads; the loader ignores what follows. When one of them runs, the shell opens
the file it was installed by, on the drive and in the user area it was read
from, reads the overlay's 14 records into 2300h, checks that the overlay's
stamp is the one built with this shell, adds its own page to each byte that
holds a resident address, and enters it. The user area and the DMA are put
back first. Each command reads the file first: at 4 MHz on the starter card
about 80 ms with A:'s blocks in the cache, over a second with them out of it.
It overwrites the TPA from 2300h, as `DIR`'s table does from 0100h; a
built-in runs only at the prompt.

If the file can't be opened or read, or its overlay is another build's, `DIR`
goes to the ROM's `DIR`, with no sizes, and the others say `NO OVERLAY` with
FF00h. The build, `packShell` in `tools/lib/svc.mjs`, writes the stamp, the
record count and the relocation list: a gap of 1 to 254 from the byte before
2300h or from the last byte marked, 255 to move on 254 with nothing marked,
and 0 to end it.

## Loading, `UNLOAD` and recovery

`SHELL.SVC`'s execution record asks to be entered when it installs, so typing
`SHELL.SVC`, or naming it in `STARTUP.CMD`, installs it and enters it. Its entry
claims the hook. The first entry keeps the table it replaced; a later one, typed
or from a later line of `STARTUP.CMD`, takes the hook back from any shell
installed after it and changes nothing else.

`UNLOAD` removes the lowest resident only. With the shell installed last it goes,
and the prompt returns to the shell or the bare prompt it replaced. Installed
earlier, the services installed after it go first, and the shell keeps the
prompt meanwhile. Its `REMOVE` gives its kept table back only if it holds the
hook; with another shell holding it, the hook stays with that one.

If a shell crashes, hangs or is overwritten, a reset recovers: cold boot clears
the hook and forgets every service, and a key held through reset skips
`STARTUP.CMD`.

## The shell hook

`TN_SHELL`, service 16 through `TEC_SVC` at BF40h (`src/abi.inc`, and
[rom-services.md](rom-services.md)), sets the hook. HL is a shell's table, or 0
to give the prompt back. A table must lie in a resident's pages, at or above
`PZTOP`'s page and below the stub's page, and must not cross a page (L at most
F8h); any other nonzero HL returns `TN_EBAD` with carry, and the hook is
unchanged. Otherwise it returns HL = the table it replaced (0 for none), A = 0,
carry clear. BC, IX and IY are kept; DE changes. It makes no BDOS call.

The table is one word in the shell's own pages, `LINE`. Before ABI 5.6 it was
four, `LINE`, `PAGE`, `HREC` and `HSTORE`; from 5.6 the ROM pages and keeps the
history itself and reads only the first word, so an older shell's table still
works.

**`LINE`: the next command line.** The ROM calls it at every prompt in place of
its own prompt and line input: after each warm boot, built-in, drive change and
empty line.

- On entry A holds the ROM's flags, which are then cleared: 1 when a function 47
  line is in the buffer, 2 when the rest of the line was dropped (^C at a
  program's line input, a BDOS error, a write lost at warm boot), and 0
  otherwise. B is the lowest owner's page (0 for none) and C the stub's page. DE
  is the ROM's 128-byte line buffer. SP is the CCP's stack, two words below its
  top; a shell takes its own stack at once.
- The last command's code is read with BDOS 108, DE = FFFFh.
- On return: a zero-ended line of at most 127 characters at DE, and A = its
  origin, FFh for a line of `STARTUP.CMD` so that its quiet paths hold, and 0
  otherwise. The ROM writes a zero at the buffer's last byte, then runs the line
  as a typed one. An empty line brings the next prompt. `LINE` must return.
  It must return with the user area as it found it: the ROM runs the line in
  that area, and only the next prompt puts it back to area 0.
- The first BDOS 10 after a `LINE` call offers the ROM's history, as the bare
  prompt's line input does. A program's BDOS 10 has none.
- A shell's own listings page through `TN_PAGE`, and its prompt is `TN_PRMPT`'s
  drive and volume, then `>`.
- A shell reads the open script's next line with `TN_SCRPT` (ABI 6.7) before
  it reads a typed line, so `STARTUP.CMD` and typed scripts go on under it.

The ROM keeps the table's address in its workspace, not published. The release
sweep in `PZSWP`, at every warm boot and every release of pages, drops a table
lying below `PZTOP`'s page, so a `REMOVE` that leaves the hook gives the bare
prompt back.

A shell's stack declarations are a share of the loader's allowance, `SVCLIM`'s
8 (BDOS), 12 (BIOS) and 12 (CCP), summed over the residents. `SHELL.SVC`
declares none, and `VDP.SVC` and `GLCD.SVC` 2, 0 and 6 each, since `CON GLCD`
after `CON VDP` leaves both resident; a second shell beside them may declare
up to 4 of the BDOS's and none of the CCP's.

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
