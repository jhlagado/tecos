# Tecos MON3

`MON3.SVC` is a resident MON-3 compatibility service for Tecos. It provides
a loader and the MON-3 `RST 10h` API. TBUG or another runner controls program
execution.

## Build and test

Build with Tecos ABI 6.1 or later and its pinned TAS inputs. MON3 uses the
Tecos assembler, service packer and ABI declarations. The test command uses
the ROM and emulator fixtures from `TECOS_SRC`. The same binary was tested
on ABI 5.6, 6.0 and 6.1.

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

## Tecos ROM calls

On ABI 6.1, MON-3 calls 12–15 (character LCD busy wait, zero-terminated
string, byte and command) use `TNLWAIT`, `TNLSTR`, `TNLBYTE` and `TNLCMD`
through `TEC_SVC`. MON3 adapts the register conventions, including advancing
HL past the terminator after a successful string write. On an LCD timeout,
a string returns carry with HL at the first unsent byte. Wait, byte and
command keep their legacy register results.

Tecos rejects zero and function-set commands (`20h`–`3Fh`). MON3 uses its
legacy port path for these commands and for all character LCD operations
under ABI 5.4–5.x or 6.0. A debugger hook at `TEC_SVC` sees the calls sent
through the ROM, including entry-mode, cursor, display and address changes.
Intercepting function-set commands would require a Tecos API for the
supported bus and function settings.

MON3 also uses `TNJOY` for its joystick call and `TNPARSE` for loader filenames.
The loader still rejects wildcards. On ABI 5.4–5.x, MON3 uses the ROM's documented service jump for these calls.

TBUG integration and additional legacy restart handlers remain pending.

The compatibility routines and loader were adapted from Tecos's
`drivers/mon3*.asm` under the [GPL-3.0 license](LICENSE).
