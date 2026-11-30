# Tecos MON3

`MON3.SVC` is a resident MON-3 compatibility service for Tecos. It provides
a loader and the MON-3 `RST 10h` API. TBUG or another runner controls program
execution.

## Build and test

Use a built Tecos ABI 5 or ABI 6 checkout with its pinned TAS inputs prepared. The build
uses Tecos's assembler, service packer and ABI declarations. The tests also
use the Tecos ROM and emulator fixtures. The packaged binary was reproduced and tested with Tecos ABI 5 at
[90ec6e83](https://github.com/jhlagado/tecos/tree/90ec6e83) and ABI 6 at
[ca68aa5c](https://github.com/jhlagado/tecos/tree/ca68aa5c).

```sh
export TECOS_SRC=/path/to/tec-os
node build.mjs
node --test-isolation=none --test test/service.test.mjs
```

Tecos pins the packaged binary in `artifacts/MON3.SVC`.

Put `dist/MON3.SVC` on the card and enter `MON3.SVC` at the Tecos prompt.
Install it before the runner if the runner is itself a resident service.
Tecos stages the file at `0100h` as part of installation. MON3's INIT only
registers the entry table, with no restart slots or compatibility workspace
initialized.

## Client interface, version 1

Find the table with Tecos `TNFIND` for the eight-byte name `MON3    `.
Request version 1. The table contains callable three-byte jumps.

| Offset | Entry | Input | Result |
| --- | --- | --- | --- |
| 0 | Activate | None | Carry clear, A=0 on success. Carry set, A=1 if another handler occupies `0010h`. |
| 3 | Load | HL points to an uppercase, NUL-terminated `[drive:]name.BIN [address]` or `[drive:]name.HEX [address]`. BC is the exclusive load ceiling. DE is the caller's DMA address to restore. | Carry clear, A=0, HL is the entry and lowest loaded address, DE is the exclusive upper bound. Carry set, A=2 on failure. |

Treat registers other than SP and the documented results as clobbered.
Use the normal Tecos memory mapping and call serially while the guest is
stopped. Keep caller data and stack outside the destination ranges. The
caller should look up the table again after a return to Tecos if service
unload was possible.

Load reads a BIN in whole CP/M records at `4000h` unless given an override.
HEX uses its addressed data records. An override rebases them relative to the
lowest data address. The bounds cover sparse images, with gaps left in place.
The loader uses the lowest loaded address as the entry and does not use
start-address records or relocate machine operands. It checks destination
ranges against page zero, `0800h`–`0EFFh` and the lower of the caller's ceiling
and Tecos's TPA limit. A failed load gives the caller no entry to execute.
An I/O failure during copying can leave a partial image.

Call Activate after a successful Load and before entering the guest. Activate
initializes MON-3's low-memory workspace and installs `RST 10h` at `0010h`.
It leaves `RST 30h` available for TBUG. Normal Tecos warm boot clears the
restart slot and leaves the service discoverable, so the next launch calls
Activate again. A MON-3 reset call takes the guest through its warm-boot
vector, which a debugger can intercept.

This initial checkpoint covers the registered loader and `RST 10h` activation.
TBUG integration, additional legacy restart handlers and routing MON-3 LCD
calls through the shared Tecos LCD interface are follow-up work.

The compatibility routines and loader were adapted from Tecos's
`drivers/mon3*.asm` under the [GPL-3.0 license](LICENSE).
