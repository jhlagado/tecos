# BASEC editor and interpreter

Run `BASE` on the TEC-OS VDP console to start a new program. Use
`BASE TRIANGLE` to edit TRIANGLE.BAS. Type this in the editor.

```basic
10 DEF FNH(X)=SQR(X^2+9)
20 INPUT "SIDE";A
30 PRINT FNH(A)
```

Press Ctrl-R, enter 4 and check that the answer is 5. At [Edit], press
a key to return. An unhandled error prints its message and line number.
Press a key to return to the first statement on that line. The header
shows the filename, or Untitled for a new program. An asterisk marks
unsaved changes.

## Editing

| Keys | Action |
| --- | --- |
| Arrows | Move through the source |
| Home, End (Fn-Left, Fn-Right) | Go to the start or end of the line |
| Ctrl-Left, Ctrl-Right | Go to the line boundary, then the program boundary |
| Ctrl-Up, Ctrl-Down or Page Up, Page Down | Move one screen of source |
| Shift-Up, Shift-Down | Select whole lines |
| Escape or plain arrow | Clear the selection |
| Ctrl-C, Ctrl-X | Copy or cut the selection or current line |
| Ctrl-V | Paste above the current line |
| Ctrl-Y | Delete the selection or current line |
| Return | Split the line |
| Backspace | Remove the preceding character |
| Ctrl-R | Run from the beginning with fresh variables |
| Ctrl-B | Save the .BAS file and compile it to a standalone .COM |
| Ctrl-S | Save the current file. An untitled program asks for a filename. |
| Ctrl-K | Save As, entering a filename such as B:TRI.BAS |
| Ctrl-O | Open a file by its full name |
| Ctrl-Q | Quit to TEC-OS |

Up and Down remember the column across shorter lines. A long line
scrolls by half a screen as the cursor crosses the visible edge.

Selected lines appear in reverse video. Type to replace them or use
Backspace to remove them. The RAM clipboard survives Run and Open.
It holds plain text, with one byte per character plus one carriage
return per line.
Pasted lines keep their BASIC numbers. Adjust them before running.

When opening, answer Y to discard edits. When quitting, Y saves and
quits, N discards and quits, and Esc stays. A blank filename
cancels. Ctrl-C cancels filename entry. During Run, hold Ctrl-C to break
out of a loop, WAIT or console INPUT. Break bypasses ON ERROR and
discards unfinished disk output. A blocking TTY: read or native CALL
must return before the interpreter can check for a break. On a serial
console, break checks buffer up to eight ordinary characters for GET,
INKEY$ and INPUT. When full, the buffer keeps the earliest eight.

A compiled program stops the same way and prints the same `Break in`
line, then returns to the shell.

INPUT reads a line the same way in both. It accepts text, Backspace and
Return and stops at Ctrl-C. Other control keys, Delete and escape
sequences do nothing. A line longer than 80 characters gives
`?REDO FROM START` and is asked for again.

Use increasing BASIC line numbers and up to 255 bytes per line.
The editor stores each line as tokens when the cursor leaves it, and
Run uses the same tokens. A line it cannot tokenise is kept as text, and
Run reports it as an unfinished line. The executor checks statement
syntax. Files are ASCII text. Saving preserves case, spacing and
comments and uses CR LF and CP/M text EOF. A variable name keeps its
first two characters and its type suffix, so `COUNT%` becomes `CO%`.
The name after FN keeps its first two as well.
Passing a string backed by source text to CALL or VARPTR makes a
writable copy. The program, its names, the clipboard, variables, frames,
arrays and strings share the available memory. Open keeps the old
program until the new file has loaded successfully.

## Program size

With the top of memory at B600h, a fresh editor has 33,768 bytes for the
tokens and the names they use. Opening another file also needs room for
the old program and clipboard.
Save your changes, quit and start BASE with the new filename to use
the full space.

Run needs room for variables, arrays, strings and control frames, so
there is no single runnable limit. A large program has 30,306 bytes for
itself, its names, the clipboard and all of those. If the variables do not
fit beside the program, Run reports Out of memory and stays in the editor.
CAVERNS opens and runs. Use the shell compiler for larger listings.

## Running from memory and from the card

The editor and the interpreter both stay in memory while the program, its
names and the clipboard take no more than 17,015 bytes together. Run then
starts at once, the return is as quick and neither needs the card. The
data of such a program shares what the two leave, from about 3,900 bytes at
that size to about 21,000 for a small program. A program that needs more
reports OUT OF MEMORY.

BASE keeps only one of them for a larger program and reads the other from
BASE.COM. Run takes about 1.9 seconds and the return about 1.3. All the
remaining memory is then free for data. Your program and the clipboard
stay in memory throughout. A program that has just been opened or cut down to size
loads once more before it runs from memory.

Run saves a changed program first if the editor will not be in memory
during the run, which is so for every larger program. It uses the
program's own name and the title shows `Save:` with the name. An untitled program asks for
one, and Return alone goes back to the editor. If the save fails, the
program does not run. A card pulled out during the run then loses no work.
A smaller program is not saved by Run.

Leave the card in and BASE.COM in place while you edit a larger program.
If the file is missing, cannot be read or is not the one that BASE was
started from, the message at the top of the page is

```
Cannot load BASE.COM
```

Press a key to go on editing. The editor comes back even if the card fails
part way through the load, as long as the program, its names and the
clipboard take no more than about 22,470 bytes. For a larger program, or
when the run is over, the message can go on:

```
Program kept. Key retries, Esc leaves
A removed card needs a reset
Esc or reset loses the program
```

Arrow and function keys count as any other key. Only Escape by itself leaves.
A key can succeed if the card has stayed in and the fault has passed.
Tecos prepares a card only when it starts, so a card that has been out
cannot be read again before a reset, even if it is the same one. The
program can only be saved once the editor is back and the card can be
written. Save before you take a card out.

### Memory a program must leave alone

`POKE` and machine code can write anywhere. BASE does not check the address,
and it cannot tell that a part of itself has been changed. In this version,
with the top of memory at B600h, a running program finds

| Addresses | What is there |
| --- | --- |
| 0100h to 3FC0h | BASE's own code, the interpreter, its work area and stack |
| 3FC1h to 6303h | The editor, waiting for the end of the run, when both are in memory |
| Above that | Variables, then control frames and arrays, then free memory, then strings |
| Up to B5FFh | The clipboard, the names and the program |

A write over the waiting editor does no harm until the run ends. Then the
editor may fail and the program can be lost. A larger program has no editor
in memory and its variables start at 3FC1h. A program can't choose between
the two and these addresses change with each version, so don't write to a
fixed address outside page zero.

Use an array for memory of your own. `DIM M%(99)` sets aside 200 bytes and
`VARPTR(M%(0))` is the address of the first. An array stays where it is for
the whole run. To see where free memory is, take the address just past the
last element of the array you dimensioned last. `FRE(0)` bytes are free from
there.

```basic
10 DIM M%(99)
20 P=VARPTR(M%(99))+2
30 IF P<0 THEN P=P+65536
40 PRINT P;FRE(0)
```

BASIC takes that memory for the next array or string, so anything a program
puts there can be overwritten.

Each run starts and ends on the drive and in the user area where BASE was
started, whatever the program selects while it runs.

A card error while opening or saving gives FILE I/O and keeps the
program.

## Sequential I/O

```basic
10 OPEN 1,"B:SCORE.DAT","W"
20 PRINT#1,"FRED"
30 PRINT#1,12500
40 CLOSE 1
50 OPEN 1,"B:SCORE.DAT","R"
60 INPUT#1,N$
70 INPUT#1,S%
80 CLOSE 1
90 PRINT N$;S%
```

Choose a channel number from 1 to 255. One disk file and one serial
connection can be open together. Use R for reading or W for replacement.
Write one value per line or put literal commas between fields. A PRINT
comma advances to a print zone. INPUT# accepts lines up to 80 bytes.
GET# reads one character per target. End of file or a channel error
raises FILE I/O (52). Close a writer to commit it. Normal program end
also closes it. An unhandled error discards a pending write.

An open file has its own control block and record. The default ones at
005Ch and 0080h are free for POKE and for machine code, which finds the
DMA address at 0080h after each file statement.

```basic
10 OPEN 2,"TTY:"
20 PRINT#2,"READY"
30 INPUT#2,A$
40 PRINT A$
50 CLOSE 2
```

TTY: uses the TEC-OS punch and reader. Serial input waits for data.
Use the VDP console to keep the keyboard separate from serial input.

Use CP/M 8.3 names with letters, digits, underscores and hyphens.
The writer reserves sibling extensions .~B1 for the pending file and
.~B2 for the previous version during replacement. If interrupted during
a rename, check those files before retrying. Save refuses to overwrite
either recovery file.

## Language

Use numbered lines with LET, PRINT, INPUT, IF…THEN…ELSE, GOTO,
GOSUB, FOR…NEXT, DATA, READ, RESTORE, DIM and DEF FN. Use % for
integer variables and $ for strings. The language includes SQR,
powers, trigonometry, string functions, arrays and sequential I/O.
See [native calls](call.md) for DEF CALL, CALL and REG.

* `SWAP A,B` exchanges two variables or array elements of one kind.
* The interpreter has no TED session or error file.
  BASIC programs can use ON ERROR GOTO, ERR, ERL and RESUME with a line
  number. Bare RESUME and RESUME NEXT raise SYNTAX.
* PEEK and POKE use memory. INP, OUT and WAIT use Z80 I/O ports.
  `WAIT p,m,f` reads port p until the byte XOR f ANDed with m is
  nonzero. The optional flip mask f defaults to zero.
* `ON CHANGE`, `YIELD` and `KEY` are for programs that react to what
  changes. See [changes and keys](#changes-and-keys). They act the same in
  the interpreter and in a compiled program.
* A function's name can contain a keyword, as FNINT does. Its body can make
  strings, as in `DEF FNL(X)=LEN(STR$(X))`, but its argument and its result
  are numbers, so the name takes no `$` or `%`. A later DEF of the same name
  replaces the earlier one.
* A statement ends at a colon, an ELSE or the end of its line. Other text
  after it is a syntax error, as after the line number of a GOSUB. What
  follows a GOTO is never reached. RUN, LOAD, SAVE, VERIFY, LIST, NEW, CONT,
  CLR, CMD, SYS and USR are kept words that give NOT IMPLEMENTED. BASEC
  reports these mistakes as it compiles and BASE when it reaches them,
  or before the run if a line number or a type list is unfinished.
* Decimal input accepts at most nine significant digits, including
  trailing zeros, and three exponent digits. Longer fields raise
  OVERFLOW. This applies to literals, VAL, DATA read as numbers and
  numeric INPUT. Results use 32-bit floating point with seven displayed
  digits. See [maths accuracy](differences.md#d7-maths-functions-bz-14-bz-31-bz-32).
  Whole powers of exact powers of two also use repeated squaring for
  exponents beyond 64. Large trig arguments lose accuracy above about
  6,400 radians.
* Each DEF takes 18 bytes more than its text. A running program has a
  CPU stack of 768 bytes, as a compiled one has. That allows about 25
  function calls inside one another, or about 90 brackets or signs. An
  expression has 32 value slots. Exhausting either raises OUT OF MEMORY.

### Changes and keys

`ON CHANGE X, A$, P(3) GOSUB 500` watches the values it lists. `YIELD`
compares each with what it was at the last YIELD, and calls line 500 if any
of the list differs. Several changes in one list make one call. A list is
also called at the first YIELD after its ON CHANGE, which draws a screen for
the first time.

```basic
10 ON CHANGE X GOSUB 100
20 YIELD
30 IF KEY("A") AND X > 0 THEN X = X - 1
40 IF KEY("D") AND X < 30 THEN X = X + 1
50 IF KEY("Q") THEN END
60 GOTO 20
100 CLS: PRINT TAB(X); "*"
110 RETURN
```

* Nothing is called between one YIELD and the next. Lists are looked at in
  the order their statements ran. After each call YIELD looks at them all
  again, and it goes on when nothing differs.
* A routine may change what it watches, to keep X in range for instance. If
  the value never settles, YIELD never ends. Ctrl-C stops it.
* An item is a number, a string or one element of an array. `P(I)` is the
  element that I chooses when ON CHANGE runs. DIM the array first. The
  statement can run again, and an item its list has already is not added
  twice.
* Each item takes 15 bytes of the free memory, or 22 for a string, and the
  text of a string as it was stays in memory until the next YIELD.
* In a compiled program the first ON CHANGE or YIELD adds about 300 bytes to
  one that has an array, or 1,800 to one that has none. The first KEY adds
  about 130.
* POKE or machine code that writes into the text of a string is not seen.
  Watch a number too, and add 1 to it after such a write.

`KEY(x)` is -1 while a key is held and 0 while it is not. It sees the matrix
keyboard only, so it is 0 on a serial console. `KEY("A")` takes a letter of
either case, a digit, a space or one of `, - . / : ; =`, and it means the
key, whatever Shift does. `KEY("?")` is the same key as `KEY("/")`, and
`KEY(">")` the same as `KEY(".")`. A number from 0 to 63 is a key by its
place, eight to a row: 0 is Shift, 1 Ctrl, 2 Fn, 3 up, 4 down, 5 left and 6
right. `KEY(1) AND KEY("S")` is Ctrl with S. To act once for each press,
keep the result in a variable and watch it:

```basic
10 ON CHANGE F GOSUB 100
20 F = KEY(2) AND KEY("A"): YIELD: GOTO 20
100 IF F THEN PRINT "Fn-A"
110 RETURN
```

AND works out both sides, so `IF KEY("A") THEN IF X > 0 THEN X = X - 1`
takes half the time of the same test with AND while A is up.

INKEY$ still gives each typed character once. A key pressed and let go
between two looks at it is missed by KEY. `KEY(`, CHANGE and YIELD are
reserved. No name can contain CHANGE or YIELD, and no array's name can end
in KEY. Write `KEY(` without a space, as with `TAB(`, or it is an array.

[CATCH.BAS](../examples/CATCH.BAS) is BOUNCE.BAS with these statements.
[SEAM.BAS](../examples/SEAM.BAS) is a larger game for the VDP. Its score,
lives, gems, air and messages each change in several places, and lines 455
to 475 say once which routine shows each of them.

## Compile a program

Start with `BASE` and type

```basic
10 PRINT 42
10 PRINT 7
```

Press Ctrl-B and enter `B:TRIAL.BAS`. The compiler reports that line
numbers must ascend. Press a key to return to the body of the second
line. Go to its start and change the second 10 to 20. Press Ctrl-B
again. After COM WRITTEN, press a key, quit with Ctrl-Q and run
`B:TRIAL` from the shell. It prints 42 and 7.

Ctrl-B saves the current document, replacing its named file. For a
new document, enter a .BAS name or press Return to cancel. To build
a copy, use Ctrl-K first. The COM goes alongside the source. A failed
compile can leave an earlier executable on disk. Run it only after
COM WRITTEN. Avoid BASE, BASEC, BAZ and BAZC as output names.

Keep BASE.COM and BASEC.COM together under those names. The compiler
needs BASEC.RTL.
The generated program runs independently. Compilation restarts BASE,
so the clipboard and selection are lost.
A source diagnostic selects the physical row even for duplicate BASIC
numbers. With no source location, BASE restores the cursor. A changed
source checksum cancels the jump.

The sequential I/O examples above work with both Ctrl-R and Ctrl-B.
Save the score example as B:SCORES.BAS, compile it and type
`B:SCORES` at the shell. Both runs should print FRED and 12500.
The compiled program includes the channel routines it needs. Programs
without channel statements use the original runtime modules.

Ctrl-C at an INPUT while a compiled program has a disk writer open
discards the pending write, as it does anywhere else. Use an explicit
CLOSE if an ON ERROR handler needs to catch a full disk. A failed final
write at END terminates the program.

## Shell compilation

Use `BASEC [drive:]name[.BAS]` on a saved source file. The compiler
returns to the shell and writes the COM beside the source. For
example, `BASEC B:TRIAL` builds B:TRIAL.COM. Use Ctrl-B inside BASE
to return to the editor with the source location of an error.

## Starter card

The BASIC volume of the Tecos starter card holds BASE.COM, BASEC.COM and
BASEC.RTL from dist/, with the TIMES, LIFE, BOUNCE and CAVERNS listings.
Start a fresh copy of the card on the VDP console and type

```
CD A:BASIC
BASE TIMES
```

Press Ctrl-R. Enter PAT and then 3. Check that the total is 234.
Press a key to edit again. Use Ctrl-K and enter `B:TRIAL.BAS` to
save a copy on WORK. After Ctrl-Q, type `BASE B:TRIAL.BAS` to reopen.
After a cold boot, select BASIC again with `CD A:BASIC`.

Try `BASE LIFE` or `BASE BOUNCE`, press Ctrl-R and use Q to finish
the game. `BASE CAVERNS` opens the adventure. If Open reports
FILE I/O, press a key to return to your existing document.

To create a fresh image, run these commands from the top of the
repository. The card is dist/starter.img there. A program in
apps/basec/dist that differs from the size and hash in build.json stops
the build.

```sh
npm run build
npm run media
```

From apps/basec, `node tools/res-card.mjs ../..` checks the three
programs on a copy of that card, with a cold start between saving and
reopening. `npm run test:card` uses test/card.mjs to check the
[baseline](../test/baseline/) editor, the one before the token program,
and accepts only starter revision 48. Run `node test/card.mjs TECOS`
with the path of a Tecos d554dba checkout that has its media built.

## Build and test

Use Node 20 or later with the dependencies of Tecos installed and its
media built. Run these commands from apps/basec.
The build takes its assembler from [apps/tas](../../tas/README.md): the tools
there and the TAS.COM in its dist folder.

```sh
npm run build
node test/base.mjs ../..
node test/maths.mjs ../..
```

The build assembles the baseline editor, the compiler and the token
program twice, regenerates the library and checks the outputs against
dist/ and test/baseline/. Keep the checkout’s symbolic links intact.
The build writes the token program as build/packed.com, and
build/BASE.COM is the baseline editor that the next two commands test.
`node tools/res-test.mjs ../.. ../tas ../tas/dist/TAS.COM` checks the token
program, and tools/res-all.mjs with the same arguments runs every check
of it in turn. Among them, res-switch covers runs from memory and from
the card, with BASE.COM missing, changed or unreadable, res-card tests the
published dist/BASE.COM with the compiler on the real card, res-stack and res-depth cover the stack of
a running program and res-play plays CAVERNS through. The tests
boot disposable copies of the Tecos starter disk, exercise BASIC programs
and time statements. A simulated port supplies changing input for WAIT.
Run the test command with `--editor` for editing checks or `--games`
for LIFE and BOUNCE with timing and memory measurements. Use
`--sharing` to test source references and saving after a run. Each game
runs to three keyboard checks. Extra DATA lines test the memory limit.
The maths test runs the project's 108 reference vectors through the Z80
routines. It compares extreme trig inputs beyond the documented accuracy
range with the archived BAZ interpreter. It reports those results separately.
