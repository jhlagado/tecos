# BASEC

**BASIC Editor Compiler** is a BASIC development environment for the
Z80 TEC-1G running TEC-OS. The main program is `BASE.COM`, a full-screen
editor with a resident interpreter.

## Edit and run

Copy [BASE.COM](dist/BASE.COM) to a Tecos disk and type `BASE`.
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

The goal is to develop and debug a program in BASE, then compile it to
a standalone Z80 executable from the editor. The compiler should link
only the runtime routines the program uses. Its packaging and interface
are open design decisions.

The existing [BAZ interpreter and BAZC compiler](BAZ.md) have their own
command-line workflow and binaries in `dist/`. BAZC is the starting
point for the future compiler. The integrated prototype currently runs
programs through the interpreter.
