# Direct service loader implementation

The Z80 candidate extends the host model on `direct-service-loader` from
`ed27b11`. It remains off main for review. Service commands now open the file
and transfer its image directly into its final pages. COM loading continues
through `LOADCOM`. The v4 file format and public ABI are unchanged.

## Bounds and lifetime

`SVCGO` uses the ordinary `0100h` lower bound and the existing `7A00h` service
floor. Private `svcLive` takes HL as the exclusive upper bound of the live
image, stack and workspace. It includes the caller's two-byte return frame
when the entry SP is below WSBASE. Only the OS workspace stack region is
excluded from that bound. A bound at or above PZTOP refuses before file I/O. The caller remains responsible for including every other live
byte and any desired stack reserve in HL. A base equal to the bound fits.

The first record goes through `LOADBUF`. Subsequent full image records use
the final allocation as DMA. A partial image record uses scratch and copies
only its image prefix. Dependency and relocation reads consume the remaining
scratch suffix and refill it as needed. No file metadata is copied into extra
RAM or a neighbouring allocation. Failed reads may dirty only the uncommitted
image. Owner and registry publication still follows INIT and the existing
validation and recovery rules.

`src/svcfile.asm` contains record I/O and lookup helpers. The existing
`src/loader.asm` retains the private staged `SVCLOAD` entry for compatibility
and regression probes. Both entries use the same validation, relocation and
installation path. The file closes before INIT and on ordinary early refusal.
Warm boot clears the transient file state. As before, a nonlocal disk abort
abandons the load and restores the accepted ceiling.

## Provisional measurements

The initial assembled candidate uses 16,167 ROM bytes, 397 more than the
15,770-byte baseline, leaving 217 free. Added workspace is 12 bytes: one open
flag, a two-byte bound and nine dependency bytes. The existing 128-byte scratch
record is reused. The two-volume reference bare TPA is 47,081 bytes, 12 fewer.
Full stack, regression and performance qualification is still in progress.

The existing 110 service tests and six new executed-transfer tests pass.
Unchanged TEA and TBUG from the remote revisions in the host-model evidence
match resident bytes before INIT through actual BDOS reads, then install and
unload successfully. The stack-declaration comparison now includes a loader
baseline with a callback that uses no extra stack, so transfer frames are
accounted separately from a service's declared use. Resource bounds and guards
remain unchanged.

The new tests are in `test/direct-service-z80.test.mjs`. Remote service tests
require the disposable files under `build/direct-service-inputs/` described
in the host-model note and report an explicit skip when both are absent.
This branch adds no supervisor, release, deployment or pin change.

The page-aligned caller-frame regression fails against `8048f89` at entry
SP=PZTOP-2, reaching image transfer instead of refusal. The corrected path
rejects that frame, both adjacent byte boundaries and starts just above the
ceiling before target DMA. All six executed-transfer tests pass. Interrupted
strict-run logs remain in `build/direct-service-inputs/` for diagnosis.
