# Native reservation allocation audit

The new guarded entries establish that a checked diagnostic reservation's blocks
are exclusively referenced by its one expected directory entry before body writes.
They wrap the frozen [catalog producer](dstream.md); its old source/executable
and historical evidence remain unchanged. This is a pre-write allocation gate,
not native creation ownership, replacement intent or source Save.

## Guarded interface and scope

`agprobe.asm` links `dguard.asm` with the existing producer, CRC engine and page
helper. Future guarded capture integration must use `DGCAP`, `DGCHECK` or
`DGPREP`. The underlying `DSCAP`/`DSCHECK`/`DSPREP` entries remain internal
primitives in this diagnostic and retain their original preconditions; calling
them directly bypasses the new gate.

Each guarded entry first runs the checked reservation preflight, then performs a
complete native raw-directory audit. It invokes the producer/checker only after
audit success. `DGPREP` returns the checked descriptor for a controlled caller
without writing a body. `DGOK` is a transient RAM audit result, not a persistent
ownership token. Errors clear it and the producer's ready/good flags. Existing
wrapper/page busy ownership is preserved. Drive restoration must complete before
permission is published; pending restoration blocks another scan, even when the
next request's parameters are invalid.

The qualified profiles are explicit A/B with 256/512 directory slots, BSH 4/5,
EXM 0/1 and wide block pointers. The directory allocation mask must reserve the
first four blocks (`AL0=F0H`, `AL1=00H`). The reservation occupies exactly one
physical directory entry: 65/129 physical records, including its header. Other
geometries/multi-entry reservation files are not generalized by this slice.

## Native audit rules

The audit copies all eight 16-bit reservation pointers from the validated FCB.
Every needed body/header pointer must be mapped, at or above the data-block
boundary, within DSM and distinct. Unused pointers must be zero. It then scans
**every** raw directory slot with checked status, slot order and exact EOF:

- Exactly one current-user canonical `CATALOG.DAT` entry must match the expected
  extent/count, zero S1/S2, clear attribute bits and the complete pointer array.
- Any other live entry referencing any reservation block refuses, including a
  different user or pointers beyond that foreign entry's declared record count.
- Deleted E5H slots do not own blocks. Live user values 0..31 are inspected;
  unknown nondeleted slot types refuse rather than being treated as free.

Tests use reservation user 0 and sample cross-user references in areas 1/15.
A same canonical name in another area with disjoint blocks is valid. This is a
reservation-target audit, not a whole-volume fsck: unrelated corruption or aliases
that do not involve the reserved file are not comprehensively diagnosed.

The operation assumes an exclusive caller and stable medium throughout the
preflight/audit/capture chain. It is not a filesystem lock. A caller must rerun
validation after shell/run return or other permitted external changes; it cannot
cache `DGOK` as indefinite authority. No raw directory or data repair is attempted.

## Native evidence

`evidence/dguard.json` retains **56 native-driver cases** with exact source,
runner, assembled image, ROM and runtime hashes:

- Four equal-image guarded/unguarded capture and separate fresh-check baselines.
- Twenty-four damaged-allocation/namespace cases: cross-links in both directions,
  other-user references, duplicate blocks/owner slots, directory blocks, extra
  pointers, foreign ghost pointers, owner attributes, unknown slots and a valid
  header residing in another live file's block.
- Four valid deleted-reference/other-user-name cases, four final-slot owner/alias
  cases and four high-block cases using block numbers above 255.
- Ten selected before/after-effect audit errors, three silent-EOF/slot anomalies,
  two different-drive restoration errors and a read-only prep/busy-result case.

Every damaged fixture retains a valid reservation cookie where applicable.
Refusal must issue zero body-record writes, clear authority and leave the whole
card byte-for-byte unchanged across the guarded call. Successful captures compare
every body byte and every card byte outside the permitted body records. A fresh
checker must preserve the body/header and issue zero body writes. The high-block
cases also distinguish full-word block matches from equal low bytes.

Initial fixture placement/corruption occurs before boot; host code does not
repair the card after boot. The new raw audit and all producer/checker operations
execute through the real ROM. Selected errors are supplied at native BDOS return
boundaries. These are not arbitrary controller, directory-tear or power-loss
qualification, automatic session recovery or an independent review.

## Measured cost

Both profiles use the same load image and reserved RAM. The frozen baseline
runs only on valid fixtures and characterizes the added cost; the guarded path
includes another reservation preflight and the complete read-only audit.

| Source | Frozen capture seconds | Guarded capture seconds | Card sector writes, both | Guarded fresh check seconds |
| --- | ---: | ---: | ---: | ---: |
| A, 256 slots | 8.814232 | 9.965736 | 65 | 4.205152 |
| B, 512 slots | 22.296187 | 25.404502 | 129 | 12.351852 |

The gate adds about 1.15/3.11 emulated seconds with unchanged write traffic.
These single guest-cycle samples at 4 MHz include preflight, capture, close/flush
and native verification, excluding boot/setup and separate host oracles. They
are not hardware timings or an accepted whole-Save latency budget.

Directory placement still matters: moving the valid reservation entry to the
last directory slot gives 13.473843/55.085562 seconds for guarded A/B capture.
Those are sensitivity samples, not an equal-placement strategy comparison.
Repeated filename scans and verification remain practical performance issues.

The new image is **2,581 bytes**, SHA-256
`f644a65804b1faa06035729f887025b8cb5883a58e1e5493771509704b0bc362`.
With 640 buffer, 1,024 CRC-table and 512 stack bytes, its standalone reservation
is **4,757 bytes**. The gate adds 745 code/state bytes to the prior probe and
reuses its external arenas. This is not a full-editor fit or worst-case stack
proof. Static checks pass for six declared files with no exceptions.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-dguard.mjs
node tools/fmtcheck.mjs experimental/ted-paged/g-style.dat
```

## Remaining work

The `DCB1` file is still constructed by the fixture, not by a qualified native
reservation factory. Initial allocation exclusivity is now checked for this
reserved target; creation/partial-creation ownership, persistent session identity,
source/new-output fingerprints, duplicate prepared copies and native partition
recovery remain open. [Replacement work](replace-next.md) retains those obligations.
No new rename/delete/truncate or source-file allocation is implemented. Existing
TED and all public TEC-OS/Viewer pins remain unchanged. W08 and the full roadmap
remain open, including required consoles, hardware, review and distribution.
