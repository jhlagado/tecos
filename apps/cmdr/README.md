# Commander

Commander has two file panels. A display of 40 columns or more shows
both, and a narrower one shows the active panel alone.

On the 20 × 4 LCD a hollow triangle points to the current file and
fills in when the file is marked. Each row shows the full filename and the space used in
128-byte records. Large sizes appear in K. Each panel keeps its own
cursor, scroll position and marks. The right arrow beside a volume
label shows the active panel, which is the source for a copy or move.
Press Tab to see the destination.

On the GLCD and the VDP at 32 columns, Commander shows one tall panel
of 20-column rows down the left of the display: 8 rows on the GLCD and
24 on the VDP. The top row shows both volumes, the active one's label
reversed, and the files fill every row but the last. On the VDP the bottom
row names the function keys, F1 to F9 and then F10 as 0. A note after an
operation takes that row until the next key. The first column holds `>` at the cursor, the second `*`
for a marked file, and every name starts in the third. The number of
marked files follows the volume's label, as in `A:SYSTEM (3)`. Two
volumes too long for one row cut the one that is not active.

The VDP at 40 and 80 columns shows both panels side by side, each 20
columns wide with its own volume on the top row and 22 rows of files. At
40 columns they fill the width. At 80 columns they sit at columns 10 to
29 and 50 to 69, counting from 0. The active panel has `>` at its cursor
and its volume's label reversed, and the other shows `-` at its cursor. Tab moves
between them. A note after an operation shows on the active panel's
bottom row. Both directories are read at the start and after each program. Both panels
say Reading until then, and keys pressed meanwhile are lost. At the start,
and after a copy to it, the second volume's directory is read too.

On the serial terminal, which has no display, `CMDR` says so and
returns to the prompt. Use SHELL there.

## Use

CMDR.COM is on every A: volume of the starter card. Type `CMDR` at the prompt.
The one file holds the browser and the quick editor. Commander needs
a Tecos ROM of ABI 6.12 or later. On an older ROM it prints
`CMDR: need ABI 6.12` and returns to the prompt.

`CMDR B: C:` opens B: on the left and C: on the right, and `CMDR B: B:`
opens B: on both. A file name on either one, as in `CMDR B: C:NOTE.TXT`,
makes that panel active with the cursor on the file. A command line
can end with `!CMDR` and these words
to come back to the same place after a program. If either drive is
not mounted, Commander starts as it does with no words at all.

## Build and test

`npm run media` builds CMDR.COM from `src/` and puts it on the starter
card. The entry point is `src/cmdr.asm`. On a new starter card, type
`CD C:CMDR` then `CMDR C:CMDR.ASM B:` to browse the source. F3 views
a file and F4 edits it. To rebuild, quit Commander, type `C:` then
`BUILD`. TAS writes `CMDR.COM` and `CMDR.TBG` on C:.

From the repository's top folder run `npm run build` and
`npm run media`, then

```sh
npm run test:cmdr
```

The tests are `test/cmdr*.test.mjs`. They use the matrix keyboard, the
LCD, the GLCD, the VDP and file operations on card images.

| Key | Action |
| --- | --- |
| Up, Down | Move one file |
| Ctrl with Up, Down | Move a page: 4 files on the LCD, 6 on the GLCD, 22 on the VDP |
| Ctrl with Left, Right | First or last file |
| Tab | Switch panels, and on one panel show both volumes, briefly on the LCD |
| Left, Right | Select a panel and show its volume again |
| Space | Toggle a mark and advance |
| Shift with Up, Down | Extend or shrink a marked range |
| Escape | Cancel a question or clear marks on this panel |
| Enter | Run `.COM`, `.CMD`, `.SVC` or `.MN3`, or open another file |
| Ctrl+Enter | Open a command line on the active drive |
| F2 | Rename one file on this volume |
| F3, F4 | View or edit the file under the cursor |
| F5, F6 | Copy or move to the other panel |
| Ctrl with F3 to F6 | Ask for the name first, starting with the current file's |
| Shift with F3 to F6 | Ask for the name first, starting empty |
| F5 on one volume | Copy one file under a new name |
| F7 | Choose a drive and volume for this panel |
| F8 | Delete on this panel |
| F9 | Show the free space and what the marked files need |
| F10 | Leave Commander |
| F1 | Show the browser keys |

On the TEC-1G use Fn+1 to Fn+9 and Fn+0 for F1 to F10. Help opens in
the browser, viewer and editor. In Help, `^` means Ctrl. Help and
the volume list use the full height of the display. Up and Down scroll
through longer lists. Escape or F1 closes Help. Questions and entry
fields use a four-row dialogue. The VDP shows a centred box. The GLCD
has room for lines above and below it. On the LCD it fills the display.
Enter confirms and Escape cancels. The last row shows the main choices.
N skips a replacement or discards edits only where shown. A accepts all
remaining replacements. The status line reports results. During a text
search the match stays visible while you choose what to do.

On the LCD the volume line clears on the next key. That key still works.
On the other displays it stays on the top row.

Press F7 to see the volumes and their drive letters.
`Left`, `Right` and `Both` tell you which panels show each volume. The
arrow marks the volume that Enter will open in the active panel. Ctrl
with Up or Down moves a page of 4, 8 or 24 volumes. A volume without a drive
needs a free mapping. If a replacement is offered, check both labels
before pressing Enter. Escape or F7 leaves the mapping alone. Selecting a
different volume clears that panel's marks.

## Running programs

Enter runs a `.COM` program or loads or enters a `.SVC` service with
its panel's drive as the current drive. Commander then comes back to
the same two drives with the cursor on the file. Marks are cleared.

Enter on a `.MN3` file runs a MON-3 program in the same way. Load
`MON3.SVC` first. Without it the ROM prints `MON3?`, the program
does not run and Commander comes back.

Ctrl+Enter opens a command line on the active drive. If a program is
under the cursor, its name and the other panel's file are supplied once
that panel has been shown. An associated file supplies its configured
command. With neither, the line begins empty. Type or Backspace to
change it, up to 39 characters. Enter runs the line. Escape or Enter
on an empty line returns to the panel.

Enter on a `.CMD` script runs it and leaves you at the prompt. An
explicit `.CMD` as the first command in a line has the same behaviour.
Tecos runs one script at a time.

## Opening other files

Enter on any other file opens it in the editor, unless `TC.EXT` names
a program for its type. `TC.EXT` is a text file on the drive Commander
was loaded from, with one line for each type:

```text
BAS=MBASIC $
ASM=TAS $
*=TED $
```

The type comes first, then `=`, then the command. Each `$` becomes
the file with its drive, as in `B:GAME.BAS`. A `*` line takes every
type not listed above it. A line with no type before `=` takes files
that have none. Letters match in either case. Blanks before the
command are dropped. A line with nothing after `=` keeps its type
in the editor, which is useful above a `*` line. Other lines are
ignored.

The command runs on the file's drive. Commander comes back with the
cursor on the file, except when the first command explicitly names a
`.CMD` script. Ctrl+Enter shows the command first, to change or accept.
F3 views and F4 edits the file directly.

Ctrl or Shift with F3 or F4 asks which file to open on the active
panel's volume. Ctrl starts with the current file's name and Shift with
an empty line. Type or Backspace to change it and press Enter. F4 takes
a new name and starts an empty file, which its first save creates. F3
opens only a file that is listed.

Commander reads the whole lines in the first 1,024 bytes of `TC.EXT`,
in the user area it was started in. A command longer
than 39 characters with the file name in place is not used, and the
file opens in the editor.

The line you type can hold more commands after `!` or `&`, as at
the prompt. A piece after `&` runs only when the one before it
succeeded. Commander comes back after the last piece, unless a
piece ends the line as Ctrl+C or `EXIT` does. When a piece
puts another volume on a panel's drive, that panel returns showing
the new volume.

Commander is a program for the LCD, the GLCD or the VDP and the matrix
keyboard. Ctrl and Shift are read from the board's keyboard.

Commander does not come back when the program stops on a disk error
or Ctrl+C, or hands the system a command line of its own. You are
left at the prompt, on the program's drive while it is mounted.
Type `CMDR` to return, with its drive as in `A:CMDR` when it is not on
the current drive or A:. Under a startup script the script's next
line runs first. A script after the first command in a line runs
after Commander has come back and been left again.

## Copying and moving

1. Press Tab, choose the destination with F7 and check its contents.
   With both panels on screen the destination is the panel whose
   volume's label is not reversed.
2. Tab back. Mark files with Space or Shift and an arrow. With no marks,
   the operation applies to the current file.
3. Press F5 to copy or F6 to move. It starts at once. The cursor
   walks through the files and each one done loses its mark. A block
   flashes in the display's last cell while Commander works, and while
   a file loads or saves. On the LCD it is a line under that cell.
4. When the destination already has a file of that name, Commander
   asks before replacing it. Enter replaces it. N keeps it and goes on
   with the next marked file, which leaves the kept file marked.
   A replaces it and every later one of the batch without asking.
   Escape stops there. A read-only file is refused without a
   question.
5. To interrupt a batch, press a key. Commander finishes the current
   file before stopping. The count shows how many completed. Review
   the remaining marks before retrying.

F2 starts with the old name. Backspace over the part to change, type
the replacement and press Enter. F2 accepts one mark or the current
file when nothing is marked.

F9 shows the free space on both panels' volumes, the marked files' number
and size or the current file's, and `Fits` or `Too big` for the other volume.
Each file takes whole blocks there, so many small files need more than
their size. A file that replaces another needs room for both until the
old one goes. A volume that cannot be read shows `?`. Any key closes it.

With both panels on the same volume, F5 asks for a name for the copy
and starts with the file's own name. Edit it as for F2 and press
Enter. It copies one mark or the current file, refuses a name already
on the volume and puts the cursor on the copy. F6 on one volume is
refused, since F2 renames in place.

Ctrl or Shift with F5 or F6 asks for the destination name first. Ctrl
starts with the file's own name and Shift with an empty line. Each acts
on the file under the cursor alone and leaves the marks as they are.
The other panel's volume receives the file under the name you type, and
Commander asks before replacing a file of that name. With both panels
on the same volume, F5 copies beside the original and F6 renames the
file. Both refuse a name already there. Escape cancels.

F8 deletes all marked files on the active panel, or the current
file. Check the first filename, count and volume, then press Enter to
delete. Escape cancels. Deletion has no undo. File operations can lose attribute bits.

## Quick edits

F3 and F4 load the whole text into memory. On starter 109 the limit
is 17,115 bytes on the GLCD, 17,371 on the VDP and 18,193 on the LCD.
Resident programs can reduce that space. The directory shows the size
rounded up to a whole 128-byte record. If the text will not fit,
Commander shows `File too large` and leaves the file untouched. Use TED for
larger files. The editor accepts printable ASCII, tabs and consistent LF or CR LF line endings.
It returns directly to Commander.

On the GLCD and the VDP the viewer fills the display, 7 rows of 21
columns or 23 rows of 32, 40 or 80, with its messages on the bottom row.
The editor shows four rows of 20 columns at the top left there, with a
message over the last. The LCD shows both that way.

Use the arrows to move and Ctrl with Up or Down for a page. Ctrl with Left or Right goes to the
line's end, and from there to the start or end of the text. Shift with
Left or Right moves 20 characters and stays on the line. Enter
splits a line and Backspace deletes to the left.

Hold Shift and press Up or Down to select whole lines, from the
line you began on to the cursor's line. Each selected row shows `*`
in its last column. Escape or a plain arrow drops the selection. A
character typed with lines selected replaces them with a line that
holds it.

| Key | Action |
| --- | --- |
| Ctrl-C | Copy the selected lines, or the cursor's line |
| Ctrl-X | Copy them, then delete them |
| Ctrl-V | Paste above the cursor's line |
| Backspace | Delete the selected lines without copying |
| Ctrl-Y | Delete the cursor's line or the selected lines |

The clipboard is the file `TC.CLP` on the edited file's drive. It
holds plain lines, each ending CR LF, and stays after you leave. A paste takes the
text's own line ends. A clipboard that is missing, too large for the
memory left or not plain text pastes nothing. When the clipboard
cannot be written, Ctrl-X deletes nothing and the old clipboard
stays, because the new one is written as `TC.$$$` first and takes
the name afterwards. If the card fails at that last step, Commander
says Clipboard not saved and the lines are in `TC.$$$`. A clipboard
too large for one directory entry may then be partly under each
name, so copy the lines again. F3 can select and copy.

Commander keeps some files for its own work: `TC.CLP` and files of
type `$$$`, `$$0`, `BAK` and `BA0`. F4 or Enter on one of these opens
it to view only, so it is never changed or saved. Rename a file of
your own with one of these types to edit it.

Ctrl+F finds literal text in the viewer or editor. Type a search term,
up to 19 characters, and press Enter. Up and Down move to the previous
or next match. Escape or Enter leaves the cursor at the match. Ctrl+R in the
editor asks for the search and replacement text. Use Up or Down to
choose a match and Enter to replace it and move on. An empty replacement
deletes the matched text.

Ctrl+S saves and keeps the editor open at the same cursor and selection.
Escape leaves unchanged text immediately and asks what to do after
edits. Press Enter to save and return to the file panel, N to return without
saving or Escape to keep editing. After a failed save,
read the recovery screen before pressing a key to return to the edited text.
A file may fit in the editor even when there is too little memory to
save and restore both panels.

## Recovery

Keep the card in place during file operations. If the contents are
uncertain, preserve an image of the card before attempting repairs.
Check the contents of a complete copy before deleting any leftover.
A filename alone cannot establish which version survived.

* **Copy or move.** Commander writes a scratch file, closes and flushes
  it, compares it with the source and renames it. F6 then removes the
  source. If copying stops before the rename finishes, the source
  remains complete. If a move ends with Write fail and Kept, the
  destination is complete but the source may have only some of its
  extents left. Check the destination before using F8 on the
  remaining source. Too big refuses a file of 65,536 records or more.
* **Replace.** The old file is removed only after the new copy has
  been written and compared, and the copy is renamed after that. If
  a replace stops, the old file is whole or the new copy is whole
  under its scratch name, shown on the Left row. Split name after a
  replace means the old file or the new name is only partly there. That
  also happens when only a later part of the old file is read-only.
  The source is whole in every case, so delete what is left on the
  destination and copy again.
* **Quick save.** Commander verifies the scratch file before renaming
  the original to a backup. It installs the edit and removes the backup.
  Old and New describe the original and verified edit. Left identifies
  an unchecked or redundant file. File identifies a name already in
  use. Check means the directory could not be read. If two names share
  a role, that version may be split. Preserve both names and use the
  other complete version. A retry after a failed write can clean up
  scratch data created during that edit.
* **Scratch names.** The usual extensions are `$$$` and `BAK`. When
  the original already uses one of these, Commander uses `$$0` or
  `BA0` respectively. A pre-existing scratch or backup can block
  an operation. Check its contents before moving it elsewhere.
* **Split rename.** A large file has several directory entries. If F2
  stops between entries, select the old name and repeat F2 with the
  same new name immediately, in the same session. F6 with Ctrl or Shift
  on one volume recovers the same way. After a reset or
  another operation, preserve both names for manual recovery. Do not
  treat either fragment as a complete file.
* **Interrupted deletion.** Kept can mean only part of the file remains.
  Repeat F8 only if you intend to remove the remaining entries.

The read-back verify after a copy or save reads through the system's
block cache of 30 blocks of 512 bytes. Most of the read-back comes from
that cache, and only blocks of a larger file that have left it are read
from the card, so the verify mainly checks the file system's logic and
does not test the card's media. These checks cannot guarantee recovery after a torn sector
write or physical power loss.
