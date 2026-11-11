# Development artifacts

`BAZA.COM` and `BAZA.RTL` are the current native compiler and its runtime
library, built by `tools/build-native.mjs` with the pinned TAS under
TEC-OS. `BAZA.RTL` must be on the current drive or on the drive
`BAZA.COM` was loaded from. `HELLO.COM` is
`examples/HELLO.BAS` compiled by this `BAZA.COM` in the native harness. No
host compiler produced any of them. They are development builds, not a
release.

| File | Bytes | Notes |
| --- | ---: | --- |
| `BAZA.COM` | 16,896 | workspace and stack outside the file |
| `BAZA.RTL` | 11,776 | library format 1 |
| `HELLO.COM` | 512 | 418 logical bytes |

The supported language and sizes are in [the README](../README.md) and
[docs/size-account.md](../docs/size-account.md).
