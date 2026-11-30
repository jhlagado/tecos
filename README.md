# Tecos MON3

`MON3.SVC` is a resident MON-3 compatibility service for Tecos. It provides
a loader and the MON-3 `RST 10h` API. Its `MRUN.COM` client loads and
runs MON-3 programs from the Tecos prompt.

## Build and test

Build with Tecos ABI 6.1 or later and its pinned TAS inputs. MON3 uses the
Tecos assembler, service packer and ABI declarations. The test command uses
the ROM and emulator fixtures from `TECOS_SRC`. The same binary was tested
on ABI 5.6, 6.0 and 6.1.

```sh
export TECOS_SRC=/path/to/tec-os
node build.mjs
node --test-isolation=none --test test/*.test.mjs
```

The matched binaries are in `artifacts/`. Tecos pins service builds from
this directory.

Put `dist/MON3.SVC` on the card and enter `MON3.SVC` at the Tecos prompt.
Install it before the runner if the runner is itself a resident service.
Tecos stages the file at `0100h` as part of installation. MON3's INIT only
registers the entry table, with no restart slots or compatibility workspace
initialized.

## Running a program

Put `MON3.SVC` and `MRUN.COM` from the same build on the card.

```text
MON3.SVC
MRUN SNAKE9.BIN
MRUN DEMO.BIN 5000
MRUN DEMO.HEX
```

MRUN loads the target, activates MON3, and enters the guest with a MON-3
stack at `0880h`. A BIN defaults to `4000h`. HEX uses the file's data
addresses. An optional hexadecimal address overrides either format's load
base. MRUN excludes its own code, argument buffer and stack from load
destinations. When the guest returns or warm boots, Tecos clears `RST 10h`
and keeps MON3 installed for the next run. The first build uses MON3's
current `RST 10h` compatibility API. Programs that need other legacy
restart handlers may require further support.

## Client interface, version 2

Find the table with Tecos `TNFIND` for the eight-byte name `MON3    `.
The table contains callable three-byte jumps. The first two are compatible
with version 1. MRUN requests version 2.

| Offset | Entry | Input | Result |
| --- | --- | --- | --- |
| 0 | Activate | None | Carry clear, A=0 on success. Carry set, A=1 if another handler occupies `0010h`. |
| 3 | Load | HL points to an uppercase, NUL-terminated `[drive:]name.BIN [address]` or `[drive:]name.HEX [address]`. BC is the exclusive load ceiling. DE is the caller's DMA address to restore. | Carry clear, A=0, HL is the entry and lowest loaded address, DE is the exclusive upper bound. Carry set, A=2 on failure. |
| 6 | Load in range | Same as Load, with IY giving the inclusive minimum destination address. | Same as Load. |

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
