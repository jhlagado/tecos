# BAZ and BAZC reference copies

These programs are deprecated. Use [BASEC](../README.md) for new work.
I keep these binaries and their original instructions for comparison.
Run historical commands from the repository root on disposable media.

BAZ is a BASIC for Tecos, in two parts that run the same language the
same way. `BAZ` is the interpreter: a program is written in TED and run at
once, as often as it takes to get it right. `BAZC` is the compiler, the
step after that: it turns the finished program into a standalone `.COM`
that loads at `0100h` and runs faster, needing neither the compiler nor
its library. Both run on Tecos, or a CP/M 2.2 system with the same BDOS
behaviour that lets the running program use the restart vectors `RST 1`
to `RST 5`. The project was called Baza until November 2026, and its
compiler BAZA, so older records use those names.

The language is the classic 8K Microsoft BASIC of the late 1970s, version
2 of the 6502 line: the dialect that Microsoft licensed to Commodore for
the PET and the C64, to Apple as Applesoft, and in its Z80 form to Tandy
for the TRS-80. BAZ implements that common language, not any one
machine, with a few TRS-80 Level II additions that game programs use. Its behaviour is checked against a pinned source of Commodore
BASIC V2, chosen as the reference only because it is a complete and
readable implementation of the dialect. Graphics, sound, cassette and disk
commands of those machines are not part of it; programs run on a Z80
CP/M system and use its console.

```
A>BAZC HELLO
COM written
A>HELLO
HELLO FROM BAZC
```

While it works, `BAZC` turns a progress mark, `|`, `/`, `-` and `\` in
turn, at the start of the line, about twice a second on BOUNCE's compile.
Each mark is followed by a backspace, so the compiler's message writes
over the last one. The marks go to the console only, never into
`TED.ERR`, and the compiled program is the same with or without them.

`BAZC HELLO` reads `HELLO.BAS` and
writes `HELLO.COM` on the same drive. The program is written under a
temporary name and replaces an existing `HELLO.COM` only when the compile
succeeds, so a failed compile leaves the old one. A read-only `HELLO.COM`
is not replaced. A failure sets the return code FF00h, as TAS does, so in
a Tecos command line an `&` piece after it is skipped: `BAZC BAD &TIMES`
runs `TIMES` only when the compile succeeds. A `!` piece always runs. The
compiler needs two files, on the current drive or on the drive `BAZC.COM`
was loaded from:

| File | Holds |
| --- | --- |
| `BAZC.COM` | The compiler, 18,048 bytes, self-extracting |
| `BAZC.RTL` | The runtime library the compiler copies into programs, 13,824 bytes |

Line numbers must ascend in the source file. A program is compiled as
written, so a repeated or out-of-order line is an error, not an edit.

### Under TED

TED's build key runs `BAZC NAME.BAS` for a `.BAS` file. When TED's session
file `TED.SES` is on the current drive, a failed compile writes `TED.ERR`
as TAS does: one record holding the printed line, with the place in front,
`NAME.BAS:line:1: message`, where the line is the one in the file, counted
from 1. TED opens the source at that line. A good compile deletes
`TED.ERR`. A read-only `TED.ERR` is left as it is, and without `TED.SES`
the file is not touched.

## What it compiles

The language is the V2 core with the TRS-80 Level II additions that typed-in
and game programs use. [docs/differences.md](../docs/differences.md) lists
every departure from the reference, and
[docs/release-notes.md](../docs/release-notes.md) summarises the release.

- **Statements:** `LET` (or implicit assignment), `PRINT` with `;`, `,`,
  `TAB(` and `SPC(`, `IF…THEN…ELSE` and `IF…GOTO`, `GOTO`, `GOSUB`,
  `RETURN`, `ON…GOTO`, `ON…GOSUB`, `FOR…TO…STEP` and `NEXT`, `DIM`,
  `DATA`, `READ`, `RESTORE`, `INPUT`, `GET`, `DEF FN`, `POKE`, `OUT`,
  `CLS`, `RANDOMIZE`, `RANDOM`, `DEFINT`, `DEFSNG`, `DEFSTR`,
  `ON ERROR GOTO`, `RESUME n`, `WAIT`, `SWAP`, `END`, `STOP` and `REM`.
- **Numbers:** f32 values printed to seven significant digits, and `%`
  integers, with `&H` constants. `+ - * / ^ \ MOD`, relations, `AND`, `OR`,
  `XOR`, `NOT`, and `SGN`, `INT`,
  `ABS`, `SQR`, `RND`, `LOG`, `EXP`, `SIN`, `COS`, `TAN`, `ATN`, `PEEK`,
  `INP`, `FRE`, `POS`, `VARPTR`, `ERR` and `ERL`.
- **Strings:** joining, comparison, `LEN`, `ASC`, `CHR$`, `LEFT$`,
  `RIGHT$`, `MID$`, `STR$`, `VAL`, `HEX$`, `STRING$` and `INKEY$`, with a
  compacting collector.
- **Arrays** of numbers, integers and strings with any number of
  subscripts.
- **Machine code:** `DEF CALL` names a Tecos ROM service, an entry of a
  service in memory or an address, `CALL` runs it with registers loaded
  and `REG` reads what it returned. `VARPTR` gives a variable's address.
  This is how a program drives the VDP and calls ROM services. See
  [docs/call.md](../docs/call.md) and `examples/BOUNCE.BAS`.
- **Speed:** integer variables in simple statements compile to 16-bit
  code. [docs/speed.md](../docs/speed.md) says which forms are fast and what
  each operation costs. `examples/LIFE.BAS`, Life on the VDP,
  runs about nine times as fast compiled as under BAZ
  ([docs/life.md](../docs/life.md)).

Not included: `USR` (use `CALL`), `CLR`, `PRINT USING`, `LINE INPUT`, `WHILE…WEND`,
`INSTR`, double precision and `DEFDBL`, `DEF FN`
with several or string arguments, plain `RESUME`, `RESUME NEXT` and
`ERROR n`, files and channels, the interactive commands (`LIST`, `RUN`,
`CONT` and the like) and the graphics, sound and device statements of
particular machines.

## How a program is laid out

A compiled program starts with a jump to the runtime's startup code. The
application follows at `0103h`, and only the runtime modules it uses come
after it: the console core always, the transfer, control and numeric modules
when the program needs them. `examples/HELLO.BAS` is 423 logical bytes in a 512-byte file.

In memory the program's CPU stack, 768 bytes, follows the image. Above it
come the FOR and GOSUB frames and the arrays, growing up, and the strings,
growing down from the top of the TPA. The stack stays low because Tecos maps
its block cache over 8000h to BFFFh during its own disk work, and whatever
runs then pushes on SP. `BAZ` keeps its stack the same way, after its
resident code, and `BAZC` keeps a 256-byte stack after its workspace.

[Compact native emission](../docs/compact-emission.md) records the source-location
encoding change and paired Caverns size, behaviour and collection measurements.

## Building and testing

Host checks need Node 20 or later and no packages: `npm test` and
`npm run check`. They check the specification, the stored evidence and the
persisted native outputs; they do not run the compiler.

The native build and tests run the pinned Tecos ROM and TAS assembler in
an emulator. Prepare them once with Node 24.22.1 first on `PATH`:

```bash
tools/setup-native.sh WORK path/to/complete-output.tar.gz
```

then build `BAZC.COM` and `BAZC.RTL` and run the native qualification:

```bash
node tools/build-native.mjs WORK/tecos-root WORK/packet/output build/BAZC.COM build.json
```

```bash
node tools/qualify-native-slice.mjs WORK/tecos-root WORK/packet/output build/BAZC.COM build.json report.json all
```

[docs/native-harness.md](../docs/native-harness.md) describes the harness and
the archive it needs. Assembly follows the compact Tecos style that
`npm run check:asm` enforces, described in
[docs/assembly-style.md](../docs/assembly-style.md).

The study records, decisions, gates and review findings are in
[Origo P7](https://github.com/jhlagado/origo/tree/main/studies/p7-baza).
Some documents in `docs/` describe the BZ1 specification and BZ2 design
history; Origo P7 BZ-22 and BZ-25 record where the current design departs
from them.

[Runtime linking and measured size reductions](../docs/runtime-linking.md) describes
the separate RND and string-input modules and their native regression checks.
