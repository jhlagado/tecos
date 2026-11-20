# Native same-volume catalog body producer

This W08 slice implements an autonomous native catalog-body producer and native
verification/check entries. It extends the [restarted page reference](dirpage.md)
without assuming a raw directory cursor survives close or arbitrary file I/O.
It does **not** implement prepared replacement intent or authorize a source rename.

## Reservation and caller contract

The diagnostic opens fixed `CATALOG.DAT` on explicit `DPDRIVE=1/2`, in the current
user area. The caller supplies expected `DSNONCE` and `DSSEQ` pins. The file must
already be reserved, fully allocated and closed on a valid filesystem. Native
creation/reservation ownership and global cross-link auditing remain later work;
the runner constructs and structurally verifies these fixtures before boot.
This is not a general command for overwriting preexisting similarly named files.
The COM parks until the diagnostic entry is called.

A 128-byte `DCB1` reservation header follows the body. It binds version, drive,
user, nonce/sequence, directory slot count, body record count and exact file record
count, with zero reserved bytes and CRC32 over its first 124 bytes. Only flag zero
is accepted. The native preflight rejects wrong pins/schema/reserved fields,
readonly files, wrong physical size, unmapped body cells and out-of-range block
pointers. It validates the A/B BSH/EXM/wide-pointer geometry. Global allocation
integrity is a caller precondition, not something this limited map check proves.

The header is **not prepared Save intent**. It lacks source/new-output content
identities, role/partition authority, dual-copy creation/terminal ordering and
persistent completion proof. The producer never modifies this header and never
creates, grows, deletes, renames or changes file attributes. Only allocated body
records may be written. Saved document files and existing TED are unchanged.

## Entries and ordering

- `DSCAP`: check the reservation, capture in one native pass, close/flush, reopen
  and CRC-check every body record, then independently rescan the current catalog
  and compare its CRC. Restore the caller's default drive before reporting good.
- `DSCHECK`: perform reservation checks, body readback and a fresh catalog scan
  without body writes. It can recognize an already complete capture after reset,
  but rejects a partial or stale body. It is not source-save recovery.
- `DSPREP`: validate/open the reserved descriptor for the controlled reference
  caller. It does not claim a checked body. The runner uses it before restarted
  pages/writes, then runs `DSCHECK` for complete native verification.

All entries share the page helper's busy/default-restoration contract. Errors
clear `DSGOOD`/`DSREADY`; pending restoration blocks another attempt. Busy refusal
clears stale result flags and preserves the existing owner. DMA is clobbered.
`DSREADY` denotes successful entry preconditions/result; only `DSPREP` specifically
returns the open body descriptor for its trusted caller.

`DSGOOD=1` means this invocation matched a body to the current catalog by CRC32.
`DSSTATE=1` means a body write may have effects; `DSSTATE=2` means capture finished
and verified in this invocation. A successful read-only `DSCHECK` leaves state
zero. These are RAM results. A reset loses them; there is no on-disk capture or
Save commit marker. CRC32 detects accidental mismatch, not adversarial ownership.

## Why the single pass is bounded

A/B catalogs contain 256/512 slots (8/16 KiB). The prototype permits at most 512
slots, a multiple of four, so the body fits within one 16-KiB virtual file extent.
Four raw entries fill one 128-byte record. Raw slot/status/count checks precede
publication, and exact EOF is consumed **before the last body write**. No target
close or extent-opening operation is allowed while another raw entry is needed.
The reservation header can be in the next virtual extent: its read/close/reopen
occurs before enumeration begins. Both actual layouts are tested.

Readback uses the frozen native CRC engine. The catalog scan and file-readback
passes are separate, avoiding another shared-cursor assumption. A changed catalog
fails verification rather than silently treating mixed pages as a snapshot. This
is still an exclusive-caller operation; it does not establish snapshot isolation
or a filesystem lock.

## Retained checks and comparison

**37 native-driver cases pass**, in `evidence/dstream.json`. They cover complete
A/B capture plus separate fresh-ROM checks, thirteen damaged/foreign/schema/size/
readonly reservation refusals, sixteen selected before/after-effect API errors,
two same-image restarted references, an unmapped-body refusal, two process stops
and stale-result busy refusal. Whole-card byte comparison outside the permitted
body records preserves the header, all other files, padding, allocation metadata
and both drives. The complete body is also compared with a flat host byte oracle.

The first persisted-body-sector stop leaves a partial capture that fresh native
inspection rejects without body writes. A stop after complete close/flush but
before certification is recognized by a new native checker. These are selected
process/API/complete-sector boundaries, not arbitrary tears or power-loss proof.

| Source catalog | Restarted reference seconds | Native stream seconds | Card sector writes, both | Source raw-search calls, restart → stream |
| --- | ---: | ---: | ---: | ---: |
| A, 256 slots | 12.697787 | 8.780408 | 65 | 2,434 → 514 |
| B, 512 slots | 41.883456 | 22.266579 | 129 | 8,962 → 1,026 |

The same load image and RAM are reserved in each comparison. The reference
calls `DSPREP`, uses native 16-slot pages and native writes, closes/flushes once
at the end and calls `DSCHECK`. It has an additional reservation preflight;
its orchestration is host-driven. The producer orchestrates capture/verification
natively. Both check the reservation before writes and verify body/current catalog
before success. Times include these calls and close/flush, but exclude boot/setup,
separate cold checks and host oracles. They are single guest-cycle samples at
4 MHz, not hardware wall times or a complete replacement-Save budget.

Time falls 30.8%/46.8%; actual CMD24 writes remain equal. The remaining approximately
fourfold sector-byte traffic and verification cost are still design concerns.
This result does not claim a reduction in physical card wear or select the final
save architecture. It improves the capture component without weakening ROM I/O
housekeeping or assuming atomic writes.

The new standalone probe is **1,836 bytes**, SHA-256
`ec4aa4921a11f119de619c23fd1d0cc58f2bdc63015fd70c26c92e0c08b31801`.
Both profiles reserve 640 buffer, 1,024 CRC-table and 512 stack bytes, for
**4,012 bytes total**. Existing page/output arenas are reused by lifetime; no
whole-catalog RAM copy is retained by the native producer. This is not yet fitted
into the full editor or a worst-case stack/platform qualification. Static checks
pass for five declared sources with no exceptions; frozen includes are unchanged.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-dstream.mjs
node tools/fmtcheck.mjs experimental/ted-paged/s-style.dat
```

## Remaining W08 work

[New guarded entries](dguard.md) now check reserved-target block ownership
before invoking this frozen producer. This original entry and its report retain
their stated preconditions; applications must not bypass the new guard.

[Replacement work](replace-next.md) still needs safe native reservation/creation,
allocation ownership/alias validation, source/new-output fingerprints, bound
extent-role serialization, independently checked prepared copies and native cold
partition inspection. `DCB1` must never be dispatched as replacement authority.
Ordered namespace publication, original-view binding, successive growing/shrinking
Saves, cleanup and suffix comparison remain open. Hardware, required consoles,
independent review and controlled distribution remain unqualified. No incumbent
TED, TEC-OS or Viewer pin changes are made.
