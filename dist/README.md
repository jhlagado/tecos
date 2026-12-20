# Development artifacts

[BASE.COM](BASE.COM) contains the full-screen BASIC editor and
interpreter. It runs without BAZC.RTL. See the [BASE guide](../base/README.md)
for the build, keyboard commands and development card.
Ctrl-B loads [BASEC.COM](BASEC.COM), the editor companion built
by base/compiler.mjs. Keep both files together with BAZC.RTL.
The companion compiles sequential disk and TTY channels. Generated
programs run without the editor, compiler or runtime library.

`BAZC.COM` and `BAZC.RTL` are the current native compiler and its runtime
library, built by `tools/build-native.mjs` with the pinned TAS under
Tecos. `BAZC.RTL` must be on the current drive or on the drive
`BAZC.COM` was loaded from. `HELLO.COM` is
`examples/HELLO.BAS` compiled by this `BAZC.COM` in the native harness. No
host compiler produced any of them. They are development builds, not a
release.

`BAZ.COM` is the interpreter, built by `tools/build-baz.mjs` from
`src/baz` with the harness's build TAS, `9f3fa5c` (SHA-256 `570b7670…`),
the TAS the Tecos card pins. None of these files needs TAS to run.
It runs a `.BAS` file straight from disk,
`BAZ NAME`, with the runtime library built in, so it needs no
`BAZC.RTL`. It runs every statement and function BAZC compiles,
`DEF CALL`, `CALL` and `REG` included. What BAZC refuses as not
implemented BAZ refuses too. Integer values stay 16-bit words in
expressions, BAZ's and compiled ones alike, through the runtime's words
module, falling back to f32 where a result would pass a word, so every
result is the one the f32 arithmetic gives. On the
emulated TEC-1G, BAZ runs the `bench` programs and the Rugg and
Feldman benchmarks 1.4 to 4.4 times as fast as MBASIC, except those
dominated by `SIN`, `LOG` and `^`, which run at about MBASIC's speed.

With `SHELL.SVC` resident, BAZ loads and runs the card's 26,804-byte
`CAVERNS.BAS`, which still plays with the ceiling lowered to A800h. The
statements and functions few programs use are in a tail at the end of
`BAZ.COM`: the maths functions and `^`, `DEF FN`, `DEF CALL`, `CALL`,
`REG`, `PEEK`, `POKE`, `OUT`, `WAIT`, `INP`, `FRE`, `POS`, `ON ERROR`,
`RESUME`, `ERR`, `ERL`, `SWAP`, `HEX$` and `VARPTR`. A program that uses
none of them loads over the tail; one that uses any has the tail read
back from `BAZ.COM`, on the drive it was loaded from, so `BAZ.COM` must
keep that name. `FOR` and `GOSUB` frames have 1,024 bytes, about 146
deep, as a compiled program has, when 8 KB or more are free above the
variable cells, and 512 otherwise.

| File | Bytes | Notes |
| --- | ---: | --- |
| `BAZC.COM` | 18,048 | workspace and stack outside the file |
| `BAZC.RTL` | 13,824 | library format 1 |
| `HELLO.COM` | 640 | 516 logical bytes |
| `BAZ.COM` | 23,296 | the interpreter |

The supported language and sizes are in [the README](../README.md) and
[docs/size-account.md](../docs/size-account.md).
