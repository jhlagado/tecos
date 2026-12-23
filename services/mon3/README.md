# Tecos MON3

`MON3.SVC` is a resident MON-3 compatibility service for Tecos. It provides
the MON-3 `RST 10h` API, which the ROM uses to run `.MN3` programs, and a
BIN and Intel HEX loader for debuggers.

## Build and test

The sources are in `src/`, where `mon3.asm` includes the other files. It
takes the Tecos ABI from the repository's `src/abi.inc`.
`tools/lib/mon3.mjs` assembles it with TAS and `npm run media` puts it on the
starter card. With the ROM built, run

```sh
node --test --test-concurrency=1 test/mon3-service.test.mjs test/mn3.test.mjs
```

Enter `MON3.SVC` at the Tecos prompt. Tecos stages the file at `0100h` as part
of installation. MON3's INIT only registers the entry table, with no restart
slots or compatibility workspace initialized.

## Running a program

```text
MON3.SVC
SNAKE9
B:GAME
```

An `.MN3` file is raw code for `4000h`, entered at its first byte. The ROM
finds it by its bare name when no COM or SVC file has that name, or by
`NAME.MN3`. It loads it from any drive, calls Activate below and starts it with a MON-3 stack
at `0880h`. When the program returns or warm boots, Tecos clears `RST 10h` and
keeps MON3 installed for the next run. Programs that need other legacy restart
handlers may require further support.

## Client interface, version 2

Find the table with Tecos `TN_FIND` for the eight-byte name `MON3    `.
The table contains callable three-byte jumps. The first two are compatible
with version 1. The ROM uses Activate alone.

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

MON3.SVC requires Tecos ABI 6.1 or later within ABI 6. MON-3 calls 12–15 (character LCD busy wait, zero-terminated
string, byte and command) use `TN_LWAIT`, `TN_LSTR`, `TN_LBYTE` and `TN_LCMD`
through `TEC_SVC`. MON3 adapts the register conventions, including advancing
HL past the terminator after a successful string write. On an LCD timeout,
a string returns carry with HL at the first unsent byte. Wait, byte and
command keep their legacy register results.

Tecos rejects zero and function-set commands (`20h`–`3Fh`). MON3 uses its
direct port write for these commands and uses Tecos for the busy wait. A debugger hook at `TEC_SVC` sees the calls sent
through the ROM, including entry-mode, cursor, display and address changes.
Intercepting function-set commands would require a Tecos API for the
supported bus and function settings.

MON3 reads the joystick locally and uses Tecos `TN_PARSE` for loader filenames.
The loader still rejects wildcards.

TBUG integration and additional legacy restart handlers remain pending.

The compatibility routines and loader were adapted from the older session
service, `services/mon3.asm` and the files it includes, under the [GPL-3.0 license](../../LICENSE).
