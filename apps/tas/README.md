# TAS

A one-pass Z80 assembler for Tecos on the TEC-1G. It runs on the machine
itself, from the CCP, and assembles a source with its includes to a `.COM`,
`.BIN`, `.SVC` service or Intel `.HEX` file. Intel HEX output
(`TAS NAME OUT.HEX`) is supported, with the limits in
[docs/language.md](docs/language.md). It also writes a `NAME.TBG` symbol file for
the TBUG debugger, beside the COM: on the output's drive when one is named,
otherwise on the source's.

```
A>TAS NAME           NAME.ASM to NAME.COM and NAME.TBG
A>TAS NAME OUT.TYP   NAME.ASM to OUT.TYP and NAME.TBG
```

When a build fails and TED's session is present, TAS writes its diagnostic to
`TED.ERR` as `NAME.EXT:line:col: text`, so that TED opens the source at the
error.

TAS builds itself and Tecos. This folder needs nothing else from Tecos: it
has its own package file, lock, seed `dist/TAS.COM`, build and tests, and can
be copied elsewhere and built there. The starter card carries `dist/TAS.COM`.
The ROM and the other programs are assembled by an older TAS, pinned in
`test/inputs.json` at the top of the repository.

## Documents

- [docs/language.md](docs/language.md): the source language, directives and limits.
- [docs/tbg4.md](docs/tbg4.md): the program file, `.TBG`, read by TBUG and TEA.
- [docs/readtas.md](docs/readtas.md): a reading order for the source.
- [docs/source-style.md](docs/source-style.md): the assembly source style.
- [demo/chain](demo/chain): several statements on a line.

## Build and test

`dist/TAS.COM` is the built assembler. TAS assembles itself: `tools/tas.mjs`
runs a `TAS.COM` on the host under a plain CP/M 2.2 BDOS.

In this folder:

```sh
npm ci
tools/build-tas.sh
npm test
```

`tools/build-tas.sh` checks the source style, assembles `src` with
`dist/TAS.COM`, checks that the new `TAS.COM` assembles its own source to
itself byte for byte, and compares it with `build.json`. After a source change,
`tools/build-tas.sh --record` records the new figures.

`node tools/tas.mjs DIR ROOT [OUT]` assembles any source on the host;
`node tools/dbg-sym.mjs NAME.TBG OUT.sym` lists a `.TBG` file's globals.
