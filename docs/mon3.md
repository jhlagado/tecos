# MON3.SVC: MON-3 programs on Tecos

## Running a program on the starter card

An `.MN3` file is raw MON-3 code assembled for 4000h, entered at its first
byte. On the starter card try

```text
CD A:ASM
TAS HELLO3 HELLO3.MN3
MON3.SVC
HELLO3
```

Watch the LCD and the digits. Press a key to see its code, then Esc to return
to Tecos. The service stays for the next program. For Snake9, use
`TAS SNAKE9 SNAKE9.MN3` and then `SNAKE9`.

The file can be on any drive: `B:GAME` runs it from B:. A COM or SVC
file of the same name runs first. Type `GAME.MN3` to choose this one.
The ROM loads the program, asks [the service](../services/mon3/README.md) to
install `RST 10h` and starts it on MON-3's stack at 0880h. A `ret` warm boots,
which takes `RST 10h` away. `MON3?` means the service isn't loaded or another
program holds `RST 10h`.

## Memory footprint and TPA

On the starter card it takes **12 pages**, 3,093 bytes as a file with its
relocation data. The starter card's transient `SHELL.COM` keeps no resident
pages, and its four drives take the bare ROM's word at `0006h` to `B936h`, so
`MON3.SVC` takes it to `AD00h` and the TPA from 47,158 bytes to **44,032**. On
a board with a VDP, where the starter card's `VDP.SVC` line loads the VDP's
console too, it is `AA00h`, a TPA of **43,264**, and on a board with the GLCD
and no VDP, where its `GLCD.SVC` line loads the GLCD's, `A900h`, **43,008**.

## Interface and tests

`MON3.SVC` is built from `services/mon3/src/` (`tools/lib/mon3.mjs`). See
[services/mon3/README.md](../services/mon3/README.md) for the registry table,
the BIN and Intel HEX loader and the ROM LCD calls. `test/mon3-service.test.mjs`,
`test/mn3.test.mjs`, `test/snake9.test.mjs` and `test/tas-hex.test.mjs` hold
the service and its loader in the emulator.
