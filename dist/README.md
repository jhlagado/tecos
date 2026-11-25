# Development artifacts

`BAZA.COM` and `BAZA.RTL` are the current native compiler and its runtime
library, built by `tools/build-native.mjs` with the pinned TAS under
TEC-OS. `BAZA.RTL` must be on the current drive or on the drive
`BAZA.COM` was loaded from. `HELLO.COM` is
`examples/HELLO.BAS` compiled by this `BAZA.COM` in the native harness. No
host compiler produced any of them. They are development builds, not a
release.

`BAZ.COM` is the interpreter, built by `tools/build-baz.mjs` from
`src/baz` with the TAS the TEC-OS card carries, TAS `fdd21f5`
(`dist/TAS.COM`, SHA-256 `78541bbd…`), given as its fourth argument. The
harness's own TAS gives the same bytes. It runs a `.BAS` file straight from disk,
`BAZ NAME`, with the runtime library built in, so it needs no
`BAZA.RTL`. It is a preview: `DEF CALL`, `CALL`, `VARPTR`, `HEX$`
and the other statements and functions it does not yet run stop the
program with NOT IMPLEMENTED.

With `SHELL.SVC` resident, a TPA of 41,984 bytes, BAZ loads and runs the
card's 26,804-byte `CAVERNS.BAS` with a few hundred bytes to spare. The
statements and functions few programs use are in a tail at the end of
`BAZ.COM`: the maths functions and `^`, `DEF FN`, `PEEK`, `POKE`,
`OUT`, `WAIT`, `INP`, `FRE`, `POS`, `ON ERROR`, `RESUME`, `ERR`, `ERL`
and `SWAP`. A program that uses none of them loads over the tail; one
that uses any has the tail read back from `BAZ.COM`, on the drive it was
loaded from, so `BAZ.COM` must keep that name. BAZ gives `FOR` and
`GOSUB` frames 512 bytes, about 73 deep, where a compiled program has
1,024.

| File | Bytes | Notes |
| --- | ---: | --- |
| `BAZA.COM` | 13,440 | workspace and stack outside the file |
| `BAZA.RTL` | 13,056 | library format 1 |
| `HELLO.COM` | 512 | 509 logical bytes |
| `BAZ.COM` | 19,584 | the interpreter, a preview |

The supported language and sizes are in [the README](../README.md) and
[docs/size-account.md](../docs/size-account.md).
