# Baza

Baza is a native Z80 compiler for programs in Microsoft BASIC. It runs on
TEC-OS, or any CP/M 2.2 system with the same BDOS behaviour, and turns a
numbered BASIC source file into a standalone `.COM` program that loads at
`0100h`. The compiled program needs neither the compiler nor its library.

The language is the classic 8K Microsoft BASIC of the late 1970s, version
2 of the 6502 line: the dialect that Microsoft licensed to Commodore for
the PET and the C64, to Apple as Applesoft, and in its Z80 form to Tandy
for the TRS-80. Baza implements that common language, not any one
machine, with a few TRS-80 Level II additions that game programs use. Its behaviour is checked against a pinned source of Commodore
BASIC V2, chosen as the reference only because it is a complete and
readable implementation of the dialect. Graphics, sound, cassette and disk
commands of those machines are not part of it; programs run on a Z80
CP/M system and use its console.

```
A>BAZA HELLO
COM written
A>HELLO
HELLO FROM BAZA
```

`BAZA HELLO` reads `HELLO.BAS`, or `HELLO.BAZ` when there is no `.BAS`, and
writes `HELLO.COM` on the same drive. An existing `HELLO.COM` is never
overwritten. The compiler needs two files on the current drive:

| File | Holds |
| --- | --- |
| `BAZA.COM` | The compiler, 13,952 bytes |
| `BAZA.RTL` | The runtime library the compiler copies into programs, 10,880 bytes |

Line numbers must ascend in the source file. A program is compiled as
written, so a repeated or out-of-order line is an error, not an edit.

## What it compiles

The current compiler handles `PRINT` with `;` and `,`, `LET` and implicit
assignment to numeric, integer (`%`) and string scalars, `GOTO`, `GOSUB`,
`RETURN`, `END` and `REM`, numeric expressions with `+ - * /`, unary signs
and parentheses, `SGN`, `INT`, `ABS`, `SQR`, `RND`, `LOG`, `EXP`, `SIN`,
`COS`, `TAN`, `ATN` and `^`, relations, `AND`, `OR` and `NOT`,
`IF…THEN` and `IF…GOTO`, `ON…GOTO` and `ON…GOSUB`, `FOR…TO…STEP` with
`NEXT`, `DIM` and arrays of numbers, integers and strings with any number of
subscripts, and string expressions: `+` joins strings, the relations
compare them, and `LEN`, `ASC`, `CHR$`, `LEFT$`, `RIGHT$`, `MID$`, `STR$` and `VAL` work
on them. String space is reclaimed by a compacting collector. `DATA`,
`READ`, `RESTORE`, `INPUT` and `GET` work on numbers and strings, and
`DEF FN` defines one-argument numeric functions. Numbers are
f32 values printed to seven significant digits. The rest of the Baza Core
language is being added stage by stage, as listed in the Origo P7 roadmap.

## How a program is laid out

A compiled program starts with a jump to the runtime's startup code. The
application follows at `0103h`, and only the runtime modules it uses come
after it: the console core always, the transfer, control and numeric modules
when the program needs them. A `PRINT`-only program is 418 bytes.

## Building and testing

Host checks need Node 20 or later and no packages: `npm test` and
`npm run check`. They check the specification, the stored evidence and the
persisted native outputs; they do not run the compiler.

The native build and tests run the pinned TEC-OS ROM and TAS assembler in
an emulator. Prepare them once with Node 24.22.1 first on `PATH`:

```bash
tools/setup-native.sh WORK path/to/complete-output.tar.gz
```

then build `BAZA.COM` and `BAZA.RTL` and run the native qualification:

```bash
node tools/build-native.mjs WORK/tecos-root WORK/packet/output dist/BAZA.COM build.json
```

```bash
node tools/qualify-native-slice.mjs WORK/tecos-root WORK/packet/output dist/BAZA.COM build.json report.json all
```

[docs/native-harness.md](docs/native-harness.md) describes the harness and
the archive it needs. Assembly follows the compact TEC-OS style that
`npm run check:asm` enforces, described in
[docs/assembly-style.md](docs/assembly-style.md).

The study records, decisions, gates and review findings are in
[Origo P7](https://github.com/jhlagado/origo/tree/main/studies/p7-baza).
Some documents in `docs/` describe the BZ1 specification and BZ2 design
history; Origo P7 BZ-22 and BZ-25 record where the current design departs
from them.
