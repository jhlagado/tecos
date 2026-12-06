# The shell: SHELL.SVC and the ROM's shell hook

The CCP in ROM holds the primitives a prompt needs. It runs a `.COM` or a
`.SVC`, changes drive, and has CP/M's built-ins `DIR`, `ERA`, `REN` and
`TYPE`, with `CON`, `CD`, `UNLOAD` and `CLS`. Its prompt shows the drive's
volume, `A:SYSTEM>`; its line input keeps a history, recalled with Up/Down and
^W/^N; and `TYPE` and `DIR` pause at `[more]` one row short of a full screen,
or on the LCD after all four rows, with its blinking block.
It reads one line of `A:STARTUP.CMD` after a reset.

`SHELL.SVC` is a resident service that takes over the prompt through the
ROM's shell hook, for the power user. It adds:

- script-drive protection for `CD`, which the ROM runs;
- `DIR` with each file's size, `COPY`, `DEL`, `SERVICES`, `ECHO` and `PAUSE`,
  the first three from the overlay at the back of `SHELL.SVC`;
- lines of several commands joined by `!` and `&`;
- `.CMD` scripts, and the rest of `STARTUP.CMD`.

The ROM's history, pager, `CLS` and prompt serve the shell too: it pages
`DIR` through `TN_PAGE` and shows its prompt through `TN_PRMPT`, both at ABI
5.6, and its prompt is the ROM's.

Every other command it hands back to the ROM to run. The starter card's
`STARTUP.CMD` starts with `SHELL.SVC`, so the shell is in after every reset.
A key held through reset skips `STARTUP.CMD`, and the bare prompt comes back.

`SHELL.SVC` occupies 8 pages: a 2,048-byte allocation containing its image
and extra RAM. `DIR`, `COPY` and `SERVICES` are its overlay, read into the TPA
when one runs ([below](#the-overlay)). Its own stack
is 48 bytes, of which the census's workload uses 16 and the deepest path, the
prompt's reading of the volume labels with every cache line changed and
kept, 34 (`test/shell.test.mjs` and `test/shell2.test.mjs`, which read a guard
pattern laid under it); no path may use more than 36. It declares none of
the BDOS's, BIOS's or CCP's stacks, so `VDP.SVC`, `GLCD.SVC` and `MON3.SVC`
install beside it. With the shell alone the word at 0006h is B100h on the
starter card, a TPA of 45,056 bytes. It parses names with the ROM's `TN_PARSE`, pages
with `TN_PAGE` and shows its prompt with `TN_PRMPT`, and its `INIT` refuses a
ROM before ABI 5.6.

## With no shell

The bare prompt behaves as a CP/M 2.2 CCP:

- `!` and `&` are ordinary characters. `DIR!TYPE X` is one word, refused as
  `DIR!TYPE?`.
- `COPY`, `DEL` and `SERVICES` are names like any other: `NAME?` with FF00h,
  unless a `.COM` of the name exists.
- A bare `NAME` tries `NAME.COM` then `NAME.SVC`. COM searches the current
  drive then A: unless a drive was named, and so does SVC: `tbug step` at
  `B:WORK>` finds `A:TBUG.SVC`. With the shell, a missing executable also
  allows `NAME.CMD`, from the named or current drive only.
  A built-in always wins: `TYPE`, `ERA`, `REN`, `CON`, `UNLOAD` and `CLS` go
  to the ROM, `COPY`, `DEL`, `SERVICES`, `CD`, `DIR`, `ECHO` and `PAUSE` to
  the shell, and a script of the same name runs only as `NAME.CMD`.
  A found but unloadable executable stops the search. `NAME.` retains its
  COM-only meaning. An explicit `.COM` or `.SVC` selects only that type.
  Other explicit extensions produce `NAME.EXT?` with
  FF00h before any COM load. `NAME.CMD` requires the shell script reader
  and cannot run `NAME.COM` at the bare prompt.
- A function 47 line is echoed after the prompt and runs whole, as one
  command: `TYPE X!TYPE Y` is `TYPE` with the tail `X!TYPE Y`.
- `DIR` is the ROM's wide listing, and it and `TYPE` pause at `[more]` as
  with the shell. The wide listing pads each name to 12 columns where two
  such columns fit, and on the LCD's 20 columns or the GLCD's 21 packs them,
  `NAME.TYP` with a space between, a new row when the next would not fit.
- The prompt is the same with the shell and without: the drive and its
  volume, `A:SYSTEM>`, or `C:>` for a drive with none. `CD` queries, lists
  and changes directory selections; `ECHO` and `PAUSE` require the shell.
- The history and its keys, Up/Down and ^W/^N, work at the bare prompt.
- Only the first line of `STARTUP.CMD` runs.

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

Typed with the shell, `NAME.CMD` runs a script. Bare `NAME` also selects it
when neither COM nor SVC has priority. A ready resident service retains its
priority even after its source file is removed. For example, `MON3` starts
`MON3.SVC` when no `MON3.COM` exists. Explicit `NAME.CMD` always selects the
script, even alongside `NAME.COM` and `NAME.SVC`.

Script handling follows these rules:

1. The file is read from the drive named, else the current one, with no
   fallback to A:. With no file the shell says `NAME.CMD?`, with FF00h.
2. It is text, read 128 bytes at a time, as many records as it has. It ends at
   1Ah, a zero byte or the end of its last record.
3. A line ends at CR, LF or CR LF. Its first 127 characters are kept; the rest of
   it is read and dropped.
4. Empty lines, lines of only blanks and `!`, and lines whose first character is
   `;` are passed over and not echoed. A `;` after blanks is not a comment: the
   CCP refuses it as a bad name.
5. Each line is echoed whole after the prompt, then runs as a typed line, so no
   startup quiet path holds.
6. Scripts do not nest yet: a `NAME.CMD` piece in a script, or one with pieces
   after it, is refused (`NAME.CMD?`, FF00h) and the next line runs. Text after
   `NAME.CMD` is ignored.

Programs read the keyboard as usual while a script runs, and the shell takes no
typed line until the script ends. The script's record is read again by number
into 0080h at each line, so programs and `COPY` may use 0080h between lines.

## `STARTUP.CMD`

After a reset, and never at a warm boot, the ROM reads the first record of
`A:STARTUP.CMD` and runs its first line that is neither empty nor starting with
`;`: at most 127 characters, ending at CR, LF, 1Ah, a zero or the record's end.
That line has the startup line's quiet paths: a device's absence and the VDP
width line are not refused. A keypad key held through reset skips the file.

A first line of only spaces or tabs is neither empty nor a comment, so it is
the ROM's one line, and a `SHELL.SVC` on the line after it never loads. Spaces
run as an empty line; a tab is refused as a bad name, `?` with FF00h. Keep
`SHELL.SVC` on the file's first line, or after lines that are empty or start
with `;`.

When that line installs `SHELL.SVC`, the shell reads the rest of the file, every
record, from the line after it, with the same quiet paths. A later `SHELL.SVC`
line enters the shell again and the file goes on from the line after it. Without
the shell only the first line runs. Typing `STARTUP.CMD` runs the whole file
again, as a typed script.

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
selection, so after `CD A:` to a volume with no `SHELL.SVC` (`CD A:WORK` on
the starter card) a reset gives the bare prompt on that volume, `A:WORK>`, and before a
reset the shell's `DIR` is the ROM's and `COPY` and `SERVICES` are refused, as
their overlay is read from A:. The ROM's `CD` remains available. Type `CD ?`, `CD A:SYSTEM` and `SHELL.SVC`
to restore the shell.
Power off and on gives the card's own drives and the shell again; on the
web page, Power cycle.

**`CD` in a script.** `CD` of the drive a script is read from is refused, `CD?`
with FF00h, and the script goes on: its next record would be read from another
volume. `CD C:GAMES` in `STARTUP.CMD` works, and the file goes on. A script's
own drive is fixed when it opens, so a drive change in a script of more than
one record still reads it from its own drive.

## `DIR`

`DIR`, `DIR NAME.EXT`, `DIR D:` and `DIR D:F?.DAT` list one file per row,
with the complete filename followed by its size in bytes. The filename is
left-aligned in twelve columns, with no gap before its real extension;
an extensionless name has no trailing dot. The size is right-aligned in
another eight columns. For example:

```
SHELL.SVC       4224
SAY.COM          128
X.DAT         128128
```

Sizes have the same meaning as BDOS 35: the highest logical end record times
128, including sparse extents and the final record's padding. The summary
gives the file count and total bytes, then free space from BDOS 46 times 128
and the drive's volume. Hidden (SYS) files are omitted, as in the ROM's
`DIR`. With no visible match, an empty drive or a pattern that matches
nothing, the summary says `0 files, 0 bytes` with the free space, and `DIR`
succeeds; the ROM's `DIR` says `0 files` and its free space. Rows retain the existing
two-group directory order. A row remains 20 columns, within the LCD's 20 and the GLCD's 21,
and long listings stop at `[more]`, or on the LCD at its blinking block after
four rows. `DIR /W` goes directly to the ROM's wide listing, with no overlay
read; with no shell, `DIR` is the ROM's listing too. On the LCD and the GLCD
the wide listing packs the names, two or three to a row.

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

- `CLS`, the ROM's, sends `ESC [ H ESC [ 2 J`: the VDP's screen, the
  GLCD's, the LCD's or the terminal's then holds only the prompt, on its top
  row.
- `ECHO text` prints the text as typed. The shell folds only a piece's first
  word to match its built-ins; `COPY`, `CD` and `DIR` fold their own
  operands, and a piece handed to the ROM is folded by the ROM, so a program's
  tail is upper case as before.
- `PAUSE` shows `[more]`, the pager's word, and `PAUSE text` the text; either
  waits for a key. Any key goes on; ^C ends the script and the rest of the
  line, with FF00h.

## The built-ins

- `COPY SOURCE DEST` copies one file, as it did in ROM
  ([compatibility.md](compatibility.md)).
- `DEL` is `ERA` by another name: the shell hands `ERA` to the ROM.
- `SERVICES` lists each loaded service, the newest first: its name and its
  pages.
- `CD`, `DIR`, `ECHO` and `PAUSE`, above.

## The ROM's pager and history

Both are the ROM's, at the bare prompt and under the shell alike.

- The pager pauses `TYPE` and `DIR` one row before a full screen, with the
  console's size (80 by 24 on the serial terminal). Each prompt starts a new
  page. At `[more]` any key goes on; Esc or Q stops the listing; ^C stops it
  and drops the rest of the line. The shell's own `DIR` pages through it, as
  `TN_PAGE`. On the LCD's console, where `[more]` would take one of four
  rows, a page is all four: the pager stops before the line feed that would
  scroll the first away and blinks the controller's block cursor on the
  bottom-right cell until the key, whose meaning is the same
  ([console.md](console.md#lcd)).
- The history keeps the lines typed at the prompt, 96 bytes of them with a
  zero after each; ^W shows the one before and ^N the one after. A line equal
  to the newest is not kept again, nor one of 95 characters or more, which
  with its zero would fill the ring. A program's line input receives ^W and ^N
  as characters.
- Plain Up and Down (CSI or SS3) perform the same older/newer history actions
  as ^W and ^N. Recall replaces partial input, with an empty line past the
  newest. Modified arrows and other navigation remain ignored. Programs
  reading raw characters can handle arrows themselves.

## The overlay

`DIR`, `COPY` and `SERVICES` are not resident. Their code, 1,401 bytes, is
assembled for the TPA at 2300h and kept at the back of `SHELL.SVC`, from a
record of its own, after the relocation data the loader reads; the loader
ignores what follows. When one of them runs, the shell opens the file it was
installed by, on the drive and in the user area it was read from, reads the
overlay's 12 records into 2300h, checks that the overlay's stamp is the one
built with this shell, adds its own page to each byte that holds a resident
address, and enters it. The user area and the DMA are put back first. Each of
the three commands reads the file first: at 4 MHz on the starter card about
80 ms with A:'s blocks in the cache, over a second with them out of it. It
overwrites the TPA from 2300h, as
`DIR`'s table does from 0100h; a built-in runs only at the prompt.

If the file can't be opened or read, or its overlay is another build's, `DIR`
goes to the ROM's `DIR`, with no sizes, and `COPY` and `SERVICES` say
`NO OVERLAY` with FF00h. The build, `packShell` in `tools/lib/svc.mjs`, writes
the stamp, the record count and the relocation list: a gap of 1 to 254 from the
byte before 2300h or from the last byte marked, 255 to move on 254 with nothing
marked, and 0 to end it.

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

The ROM keeps the table's address in its workspace, not published. The release
sweep in `PZSWP`, at every warm boot and every release of pages, drops a table
lying below `PZTOP`'s page, so a `REMOVE` that leaves the hook gives the bare
prompt back.

A shell's stack declarations are a share of the loader's allowance, `SVCLIM`'s
8 (BDOS), 12 (BIOS) and 6 (CCP), summed over the residents. `SHELL.SVC` declares
none and `VDP.SVC` 2, 0 and 6, so a second shell beside both may declare up to
6 of the BDOS's and none of the CCP's.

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
