# Direct service loader implementation

The Z80 candidate extends the host model on `direct-service-loader` from
`ed27b11`. It remains off main for review. Service commands now open the file
and transfer its image directly into its final pages. COM loading continues
through `LOADCOM`. The v4 file format and public ABI are unchanged.

Those are the direct-loader checkpoint's compatibility and cost figures.
The subsequent [optional supervisor](supervisor.md) appends the ABI 6.8
resident-control bridge while retaining the earlier selectors and v4 format.
Its current ROM, session and workspace accounts are recorded separately.

## Bounds and lifetime

`SVCGO` uses the ordinary `0100h` lower bound and the existing `7A00h` service
floor. Private `svcLive` takes HL as the exclusive upper bound of the live
image, stack and workspace. It includes the caller's two-byte return frame
when the entry SP is below WSBASE. Only the OS workspace stack region is
excluded from that bound. A bound at or above PZTOP refuses before file I/O.
The caller remains responsible for including every other live byte and any
desired stack reserve in HL. A base equal to the bound fits.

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

## Measurements

The direct-loader checkpoint `5127ac8` uses 16,256 ROM bytes, 486 more than the 15,770-byte
baseline, leaving 128 of 16,384 bytes free. Immutable ROM data is unchanged;
the increase is code. Added resident workspace is zero. The existing 128-byte
scratch record is reused, and temporary dependency bytes occupy phase-dead
workspace and the command FCB's unused random-record fields. Only the registry
lookup needs the dependency name contiguous, for which it uses eight stack
bytes. Sequential extent changes leave those FCB random fields unchanged.

The original TPA bounds are preserved: 47,093 bytes on the two-volume reference
card, 47,157 on the starter card and 46,389 with four G8M drives. The service
floor remains `7A00h`. Stack reservations and service allowances are unchanged.
The loader reconstructs its resident header register after metadata refills
and close rather than relying on BDOS or BIOS hooks to preserve IY.

`CON VDP` now reaches 20 bytes on the CCP stack, up from 14. I accept that
measured cost for this experiment rather than recovering it through local
optimisation. Paired traces retain identical console output and file records;
the DMA destinations change to scratch and final pages, and the final EOF
probe disappears. The regression fixture checks the complete new call digest
and the exact 20-byte peak. The stack reservation and service allowances stay
in place. [The measurement record](direct-service-z80-evidence.json) retains
both traces and ROM accounts.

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
ceiling before target DMA. Interrupted strict-run logs remain in
`build/direct-service-inputs/` for diagnosis.

## Qualification

Thirteen focused checks pass, including the updated `CON VDP` trace, the
deterministic ROM count, executed direct transfers, caller-frame boundaries,
sequential extent crossing, IY clobbering, callback stack use, short execution
records and remote service inputs. The guarded run peaked at 236 MB.

The first full strict run stopped at the 768 MB process-tree limit, with an
observed peak of 779 MB. It had reported the old `CON VDP` fixture and ROM
count as failures; the focused run above verifies their updated measurements.
I deferred comprehensive qualification while the ROM and service boundaries
are still under development. A second run used strict mode, a 64 MB Node heap
and one test file per process. Its 17 completed files passed all 160 tests,
with no failures or skips, before I stopped it during the next file. Its
observed process-tree peak was 320 MB. This is a partial regression result.
This branch is experimental; the measurements do not establish a supervisor
interface or main qualification.

The subsequent [whole-ROM inventory](rom-recovery.md) records a 43-byte BIOS
entry-layout saving, leaving 171 bytes free with unchanged RAM and TPA. Its
45 focused housekeeping and video checks pass. The later ECHO/CLS move saves
another 47 bytes while SHELL remains within five pages; the current ROM has
218 bytes free. Supervisor policy is intended to live in SHELL, with ROM
retaining its core CP/M and loading mechanisms.

## Next development steps

I will first measure the whole ROM by responsibility and dependency, accounting
for code, constants, workspace and stack separately. I will use that inventory
to distinguish boot and recovery requirements, compatibility obligations and
optional facilities. The present byte count records a cost rather than setting
a local optimisation target.

The next design decision is the smallest core that can boot, access the card,
recover from a missing or failed optional service and load extensions. Richer
command processing, startup scripting, volume-selection interfaces and display
conveniences are candidates to assess, not agreed removals. Any move must count
its loader, interface and recovery costs as well as the ROM bytes removed.

I will then reorganise or move one coherent facility at a time and prove a
usable path through the smaller core and its optional services. The direct
loader still needs public live-application integration and explicit service
ownership before it constitutes a supervisor. Comprehensive regression and
hardware qualification follow that usable increment.
