# Native compiler source

`bazc.asm` is the root of `BAZC.COM`. It includes the compiler's modules in
link order, and `tools/build-native.mjs` assembles it with the pinned TAS
running under TEC-OS. `runtime/` holds the code copied into generated
programs: the console, transfer and control helpers and the f32 library.
`generated/` holds include files written by the `prepare-*` tools from that
runtime, each carrying the hash of its source.

The source follows the compact TEC-OS assembly binding, which
`npm run check:asm` enforces. The supported language and the measured sizes
are in [docs/native-int.md](../docs/native-int.md) and
[docs/size-account.md](../docs/size-account.md).
