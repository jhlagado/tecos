# BASEC

**BASIC Editor Compiler** is a BASIC development environment for the
Z80 TEC-1G running TEC-OS. The main program is `BASE.COM`, a full-screen
editor with a resident interpreter. `BASEC.COM` compiles the same
source to a standalone Z80 program.

## Edit and run

Copy the [three product files](dist/README.md) to one Tecos drive and type `BASE`.
On the [BASEC development card](base/README.md#development-card),
type `CD A:BASIC` first. Enter these lines in the editor.

```basic
10 INPUT "SIDE";A
20 PRINT SQR(A^2+9)
```

Press Ctrl-R, enter 4 and check that the result is 5. Press a key to
return to the source. Try changing the expression and running it again.
On a runtime error the editor takes you back to the BASIC line that
reported it. Ctrl-S saves your program as text and Ctrl-O opens it again.

The [BASE guide](base/README.md) covers editing, BASIC file operations,
serial I/O, language limits and emulator checks.

## Native compilation

Press Ctrl-B and enter `B:TRIAL.BAS`. After COM WRITTEN, press
a key, quit with Ctrl-Q and run `B:TRIAL` from the shell. If the
compiler reports a source error, press a key to edit the offending line.

Use `BASEC B:TRIAL` to build a saved listing from the shell. This
also works for programs too large to open in the editor.

## Source layout

[base/](base/) contains the editor, interpreter, compiler integration
and emulator checks. The compiler uses shared assembly sources in
[src/](src/) with a checked [build receipt](base/compiler/compiler-build.json).
[examples/](examples/) contains BASIC listings.

BASEC is the sole supported BASIC. BAZ and BAZC are deprecated.
The [reference copies](oracle/) remain available for comparisons.
Keep them off starter disks.
