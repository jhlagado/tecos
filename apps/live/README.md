# Tecos LIVE

**LIVE Interactive Visual Environment** brings editing, assembly and
symbolic debugging together on the TEC-1G. The Editor and the Debugger
take turns above one program in RAM. LIVE draws on the 20 x 4 LCD and
reads the matrix keyboard, while the program keeps the other display.

## Build and test

The card's LIVE files are built here by `npm run media` at the top of the
repository, with the TAS in [apps/tas](../tas/README.md). To test LIVE, use
Node 24, prepare Tecos and build its starter card as the
[main README](../../README.md#build-and-test) describes. Then, in this folder:

```sh
npm run build
npm test
```

These tests are not part of the main `npm test`.

`npm run build` puts every file of LIVE that goes on a card into
`build/live` and lists the size and SHA-256 of each. It takes about ten
seconds. `npm test` runs the services just built in the emulator.
[The tests of LIVE](test/README.md) describes the tests.

## Files on the card

| File | Holds |
| --- | --- |
| LIVE.SVC | The part that stays in memory and swaps the services below |
| LIVEDBG.SVC | The Debugger |
| LIVEED.SVC, LIVEOV1.SVC to LIVEOV4.SVC | The Editor and its banks |
| LIVEDSK.SVC | Opening a project |
| LIVESAV.SVC | Saving a project |
| LIVE.HLP | The help pages |
| LIVEX.COM | Writes a project out as assembly source |
| HELLO.COM, HELLO.TBG | A small example, built from [HELLO.ASM](examples/HELLO.ASM) |

Keep the LIVE files together and replace them as one set. LIVE.HLP is read
from drive A and the Editor's banks from the current drive.

## Projects

`TAS NAME` builds NAME.COM and NAME.TBG. Add `/C` to keep comments. LIVE
reads version 4 of the TBG format, so assemble older sources again with the
matching TAS. Keep the COM and the TBG together when moving a project.

`LIVE NAME` opens the project. If both files are absent, Y creates a
runnable RET. If only the COM exists, LIVE shows its bytes as data. Use a
single origin at 0100h.

Keep the project name unique on its volume. While it is open LIVE uses the
same stem with temporary extensions such as X01 and $$$. Leave those files
alone during use and after an interruption. Opening the name again recovers
a pending save and clears the rest.

## Create, edit and save

1. Type `LIVE MARK` and press Y to create the pair. The Debugger opens at
   0100h.
2. Press E to edit the selected instruction. Enter opens a line and Enter
   again accepts it and starts the next. Esc cancels a draft or clears a
   selection first. Esc from the listing returns to the Debugger.
3. Hold Shift and press Up or Down to select whole lines. Ctrl+C copies,
   Ctrl+X cuts and Ctrl+V pastes. Ctrl+Y deletes a line and Ctrl+Enter adds
   one above. While typing, Tab shows the next completion.
4. In the Debugger, `*` in the title means unsaved changes. Press S to save
   both files and wait for the message before copying them.
5. Press L to reload the saved pair. F10 restarts the program in memory with
   your edits intact. Q offers to save outstanding changes and quits.

If an unresolved name prevents leaving the Editor, Esc shows the error and
asks `Lose all edits? Y/N`. N keeps your work so you can fix the line. Y
reloads both files and loses **everything since your last save**.

F1 opens help for the current view, prompt or error. Left and Right turn its
pages. F2 shows or hides addresses and F3 switches between hex and decimal
in both tools.

## Debugging

F7 steps over, F8 steps in, F6 runs out of a call and F5 runs to the
selected line. Space toggles a breakpoint and P returns to the stopped
instruction. Tab turns the views: Code, Registers, Names, Stack, Memory and
Text. N, R, K, M and T open them directly.

In Registers and Stack, M follows the selected word as an address. In
Memory, M follows the word at the cursor, low byte first. C opens Code at the
selected address and Esc retraces a jump.

A call that waits for a serial byte, such as BDOS function 3, holds the
processor. The Debugger cannot read a key until a byte arrives.

### Finding a line

F finds in the Debugger and Ctrl+F in the Editor. Type the start of a name
or a bare hex address, choose a match with Up and Down and press Enter. Esc
cancels. After choosing a name, Ctrl+Down and Ctrl+Up visit its uses and its
definition in program order. `Wrapped` marks a jump past either end.

### Changes in RAM

Memory and Text write directly to RAM. To keep changed data, return to Code
with C and press E. If only literal data changed, answer Y to
`Keep RAM data?`, then save with S. If you see `Code or refs changed`, LIVE
cannot safely turn the changed bytes into instructions. N restores the
latest Editor version and ends the run.

## Hexadecimal numbers and names

In LIVE, write `LD A,FF` or `CALL FACE`. Hexadecimal operands have no prefix
or suffix, so a label needs at least one character outside `0–9` and `A–F`.
`FACE_` is a name and `FACE` is a number. When a TAS project contains a label
like `FACE`, LIVE shows an available name such as `FACE_` for it.

## Writing source with LIVEX

`LIVEX NAME` writes NAME.ASM from the pair. Move an existing NAME.ASM out of
the way first, as LIVEX leaves it alone. The listing keeps comments and blank
lines recorded by TAS with `/C` and writes hexadecimal values with a dollar
sign. It includes the assembled code of included files and leaves out
inactive branches.

Some changes run in LIVE but have no source that TAS would take. Save refuses
them and names the reason, as
[What Save and the Editor refuse](test/README.md#what-save-and-the-editor-refuse)
describes. Keep your original sources.

## Source layout

[src](src) holds the assembly source of every file, in one folder with 8.3
names and no file over 24,576 bytes. TAS assembles these roots, which include
the rest.

| Root | Makes | Its own files |
| --- | --- | --- |
| live.asm | LIVE.SVC | lv*.asm |
| debug.asm | LIVEDBG.SVC | db*.asm |
| editor.asm | LIVEED.SVC and LIVEOV1.SVC to LIVEOV4.SVC | ed*.asm for the part always in memory, e1*.asm to e4*.asm for the banks |
| disk.asm | LIVEDSK.SVC | dk*.asm |
| save.asm | LIVESAV.SVC | sv*.asm |
| livex.asm | LIVEX.COM | lx*.asm |
| help.asm | LIVE.HLP | |

The Disk, the writer and LIVEX share files.asm, cache.asm, work.asm and
txwork.asm. LIVEX and the writer share list.asm, and both share forms.asm with
the Editor. Each root sets DISK, SAVE, LIVEX and EDITOR to 0 or 1, and `%IF`
chooses the lines that differ.

[tools/live.mjs](tools/live.mjs) runs TAS and packs the result. Three parts of
the files come from the packer:

- A service can load at any page. TAS assembles each root at 0100h and again
  at 0200h, and the bytes that differ are the high bytes to adjust. A service
  carries them as a list after its image, and LIVEX.COM as a list its loader
  reads.
- The Editor's banks run in one window below the Editor. They are assembled
  together with it, each in its own stretch of the source, and the packer
  moves their addresses to the window.
- The Editor checks each bank it loads against a table of CRCs, one for each
  page the window may start at, and a table of lengths.

LIVE is under the [GNU General Public License](../../LICENSE).
