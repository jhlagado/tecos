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
- Calling machine code: `DEF CALL`, `CALL` and `REG` reach the TEC-OS ROM's
  services, a service's entries and machine code at an address, which is
  how a program drives the PICO9918 or makes a sound (see
  [call.md](call.md) and `examples/BOUNCE.BAS`).

[differences.md](differences.md) lists every departure from the reference
behaviour, and the README lists what is not included.

### Sizes

| File | Bytes |
| --- | ---: |
| `BAZA.COM` | 13,056 |
| `BAZA.RTL` | 12,032 |

`BAZA.COM` is self-extracting: it unpacks the 17,024-byte compiler image
in place before it starts, which takes about a quarter of a second. The
compiler occupies 20,675 bytes of memory when it runs, its zero-filled
workspace included. A compiled program holds only the runtime modules it
uses: a `PRINT`-only program is 418 logical bytes in a 512-byte file.

### Requirements and limits

- `BAZA.RTL` must be on the current drive or on the drive `BAZA.COM` was
  loaded from, which TEC-OS's CCP records at `0050h` as CP/M 3's does.
  Source lines must ascend; a program is compiled as written.
- A good compile replaces `NAME.COM`; a failed one leaves it, and a
  read-only one is never replaced. While the new one is put in place the
  old one is renamed to `BZnnnnnn.$$B`, and it gets its name back if the
  new one can't take it.
- A disk error, such as a read-only drive, prints the BDOS's message and
  ends the compile as a failure. BAZA sets CP/M 3's error mode FEh, so the
  compiler always leaves through its own exit, which restores `RST 1` to
  `RST 6`. Under TED, with `THOR.SES` present, a
  failure writes `THOR.ERR` with the line in the file, and a good compile
  deletes it (see the README).
- Lines are at most 255 bytes, names keep two significant characters, and
  `IF` statements with an `ELSE` nest eight deep on a line.
- The compiler claims the restart vectors `RST 1` to `RST 6` while it runs
  and puts back what they held when it stops, a resident service's jump
  included: those six belong to the running program. So nothing that
  claims one of them, a debugger's breakpoint for one, may be entered while
  the compiler runs. Compiled programs use none.
- `CLR` is not included (see the README for the full list).
- Qualification is native, in the pinned TEC-OS emulator: the full native
  group (704 cases, 542 compiled and run) and the corpus. It has not been
  run on hardware (Origo P7 BZ-20).
