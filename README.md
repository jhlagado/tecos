# BASEC

**BASIC Editor Compiler** is a BASIC development environment for the
Z80 TEC-1G running TEC-OS. The main program is `BASE.COM`, a full-screen
editor with a resident interpreter. `BASEC.COM` compiles the same
source to a standalone Z80 program.

## Edit and run

Copy the [three product files](dist/README.md) to one Tecos drive and type `BASE`.
On the [BASEC development card](docs/guide.md#development-card),
type `CD A:BASIC` first. Enter these lines in the editor.

```basic
10 INPUT "SIDE";A
20 PRINT SQR(A^2+9)
```

Press Ctrl-R, enter 4 and check that the result is 5. Press a key to
return to the source. Try changing the expression and running it again.
On a runtime error the editor takes you back to the BASIC line that
reported it. Ctrl-S saves your program as text and Ctrl-O opens it again.

The [BASE guide](docs/guide.md) covers editing, BASIC file operations,
serial I/O, language limits and emulator checks.

## Native compilation

Press Ctrl-B and enter `B:TRIAL.BAS`. After COM WRITTEN, press
a key, quit with Ctrl-Q and run `B:TRIAL` from the shell. If the
compiler reports a source error, press a key to edit the offending line.

Use `BASEC B:TRIAL` to build a saved listing from the shell. This
also works for programs too large to open in the editor. The CAVERNS
sample does not yet fit in the editor. It is about 5.1 KB short and
will return after the size work.

## Repository

- [src](src/) contains the editor, interpreter, compiler and runtime.
- [tools](tools/) builds the product into the ignored build directory.
- [test](test/) contains the emulator checks, host tests and fixtures.
- [examples](examples/) and [bench](bench/) contain BASIC listings.
- [docs](docs/) covers usage, building and implementation details.
- [dist](dist/) contains the three files for the BASIC volume.

BASEC is the sole supported BASIC. BAZ and BAZC are deprecated.
The [reference copies](oracle/) remain available for comparisons.
Keep them off starter disks.
