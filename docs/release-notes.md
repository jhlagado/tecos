# Release notes

## First release

Baza compiles 8K Microsoft BASIC, version 2, with the TRS-80 Level II
additions that typed-in and game programs use, into standalone CP/M `.COM`
programs. It runs natively on TEC-OS, or on a CP/M 2.2 system with the
same BDOS behaviour that lets the running program use the restart vectors
`RST 1` to `RST 6`.

### What is in it

- The V2 core: assignment, `PRINT` with `;`, `,`, `TAB(` and `SPC(`, `IF`,
  `GOTO`, `GOSUB`, `ON`, `FOR` and `NEXT`, `DIM` with arrays of any
  dimension, `DATA`, `READ`, `RESTORE`, `INPUT`, `GET`, one-argument
  numeric `DEF FN`, `PEEK`, `POKE`, `FRE`, `POS`, `STOP` and `END`.
- Numbers in f32 with the maths functions `SQR`, `RND`, `LOG`, `EXP`,
  `SIN`, `COS`, `TAN`, `ATN` and `^` at the accuracy Origo P7 BZ-32
  records. `%` integers, relations, `AND`, `OR` and `NOT`.
- Strings with joining, comparison, `LEN`, `ASC`, `CHR$`, `LEFT$`,
  `RIGHT$`, `MID$`, `STR$`, `VAL` and a compacting collector.
- The Level II additions: `IF…THEN…ELSE`, `DEFINT`, `DEFSNG`, `DEFSTR`,
  integer `FOR` variables, `INKEY$`, `INP`, `OUT`, `STRING$`, `CLS`,
  `RANDOMIZE`, `RANDOM`, and the simple `ON ERROR GOTO` with `RESUME n`,
  `ERR` and `ERL`.

[differences.md](differences.md) lists every departure from the reference
behaviour, and the README lists what is not included.

### Sizes

| File | Bytes |
| --- | ---: |
| `BAZA.COM` | 13,952 |
| `BAZA.RTL` | 11,008 |

The compiler occupies 17,015 bytes of memory when it runs, its zero-filled
workspace included. A compiled program holds only the runtime modules it
uses: a `PRINT`-only program is 418 logical bytes in a 512-byte file.

### Requirements and limits

- `BAZA.COM` and `BAZA.RTL` must be on the current drive. Source lines must
  ascend; a program is compiled as written.
- Lines are at most 255 bytes, names keep two significant characters, and
  `IF` statements with an `ELSE` nest eight deep on a line.
- The compiler claims the restart vectors `RST 1` to `RST 6` while it runs
  and puts back what they held when it stops, a resident service's jump
  included: those six belong to the running program. Compiled programs use
  none.
- `CLR` is not included (see the README for the full list).
- Qualification is native, in the pinned TEC-OS emulator: the full native
  group (624 cases, 478 compiled and run) and the corpus. It has not been
  run on hardware (Origo P7 BZ-20).
