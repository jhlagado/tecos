# TED successor handover — 23 November 2026

> **Continued after handover:** the read-only native partial-partition
> inspector named under "Precise continuation boundary" now exists; see
> [ppart.md](ppart.md). Prepared/terminal flags and the native moves follow in
> [ppmove.md](ppmove.md), which argues why one header copy suffices. Editor
> integration and every later item below remain open.

This is the close-out requested by the owner on 23 November 2026
(Australia/Melbourne): round off current work, push it, and hand it over.
The current development run ends here. **The W01–W12 roadmap is not complete.**

## Actual position

There is useful native backend implementation and a substantial body of
emulator evidence. There is **no finished, interactive larger-file editor** and
no promoted replacement for TED. Existing `ted/` and `dist/TED.COM` are unchanged
by this work. No TEC-OS/Viewer starter image or public deployment was updated
for these prototypes. Source files remain ordinary text; private indexes,
backups and catalog/intent files are separate implementation state.

The work progressed through a read cache, disk-backed text/index experiments,
RAM typing windows, selective fixed-size Save/recovery probes, checked text
export, namespace audits and persistent metadata. Numerous experiments pass
selected tests while still failing practicality, integration or full acceptance
criteria. A passing slice is not completion of its whole roadmap item.

The last slice now persists an immutable **single-copy RPI1 recorded request**
with caller-pinned old/new identities, exact catalog-carrier slot/geometry and
complete snapshot proof. It has a fresh native metadata reader and a native
pristine-state inspector. **Flag 0 grants no replay authority.** There is no
qualified redundant prepared/terminal protocol, native partial-partition
recovery or source-publication operation.

## Repository and publication state

Both repositories use task branch `ted-paged-complete`:

- Product: `jhlagado/thorium`, `experimental/ted-paged/`.
- Tracking: `jhlagado/origo`, `studies/p2-thorium/stages/ted-paged/`.
- Original work-item order: [Origo roadmap](https://github.com/jhlagado/origo/blob/ted-paged-complete/studies/p2-thorium/stages/ted-paged/roadmap.md).
- Detailed item state: [Origo progress](https://github.com/jhlagado/origo/blob/ted-paged-complete/studies/p2-thorium/stages/ted-paged/progress.md).

The closing product commit contains this document, the RPI1 implementation and
its retained evidence. Origo's dated handover pins that exact product commit.
These are review branches, not a merged release or installation recommendation.
No force push was used. Remote heads and clean worktrees are checked after push.

Recent previously published product slices:

| Commit | Delivered slice | Native cases |
| --- | --- | ---: |
| `47c490a` | RAM-only proposed old/new identity binding, global map/ALV agreement, dense families, size-hint comparison | 72 |
| `a912bce` | DCS1 persisted catalog seal and fresh read-only checker | 79 |
| `d70ccec` | Native reservation creation/preallocation/readback | 63 |
| `2079bd8` | Namespace/allocator consistency and creation admission | 54 |
| `1873462` | Complete target allocation ownership audit before capture | 56 |
| `b8f2ba9` | Native same-volume single-pass catalog capture | 37 |

The closing RPI1 slice adds **107 passing native cases**. Earlier slices have
separate reports and limitations; these counts are not one combined current-
binary regression count. The imported fixture prints Node's zero-test summary;
case counts refer to explicit native-driver assertions in the retained JSON.

Main branches have newer unrelated work, fetched without merging into these
experimental branches: Thorium main was `2c91573` (TDB removal/TBG separation),
Origo main `0a041da8` (P8/TB4 completion). Preserve that work when reconciling a future PR or release.
Do not treat this old experimental branch as the current product release base.
No TDB development, Baza optimization or speculative OS eviction work was added.

## W01–W12 status at handover

| Item | Actual state / major remainder |
| --- | --- |
| W01 | Ordinary-text/operation contract complete for the stated prototype |
| W02 | Current native API audit and baseline comparisons complete; future platform changes need requalification |
| W03 | Native buffered typing/window slice implemented; no interactive frontend |
| W04 | Disk-backed index, structural edits, byte backing and caching exist; production admission, reclamation and full-engine performance remain open |
| W05 | Reference planner/cost comparison implemented; production adoption remains open |
| W06–W07 | Selected journaled fixed-size Save/rollback/cold checks pass; broader fault, ownership, integration and performance qualification remain open |
| W08 | Checked growing/shrinking export, namespace capability audits, catalogs and recorded requests exist; actual resizing source Save, native partial recovery, redundant/terminal protocol and engine rebinding remain open |
| W09 | Lifecycle, persistent undo/redo, file block operations and safe GC remain open |
| W10 | Separate interactive candidate and all required-console workflows remain open |
| W11 | Many guest-cycle measurements exist; practical budgets, representative interactive workloads and real-board/card results remain open |
| W12 | Independent review, compatibility qualification, controlled distribution and explicit promotion remain open |

Required consoles remain PICO 32/40/80, serial ANSI and LCD 20x4. GLCD is optional.
The minimum usable milestone is an editor that edits and safely saves a 64-KiB
ordinary text document, including growth past 65,536 bytes. 128/256 KiB are scaling
probes, not a new first-release requirement. That usable milestone is not met.

## Last slice: files, interfaces and evidence

Start with [RPI1 design/results](rrecord.md) and
[retained report](evidence/rrecord.json).

| Location | Purpose |
| --- | --- |
| `src/rrecord.asm` | Recorded-request writer, metadata reader and pristine inspector |
| `src/rpprobe.asm` | Standalone linked diagnostic root |
| `test/native-rrecord.mjs` | Native setup, independent identity/format/card oracles, status and interruption tests |
| `rp-style.dat` | Exact compact-source identities/protected data rows; fifteen files, no exceptions |
| `evidence/rrecord.json` | 107-case result with source/runner/runtime/ROM/image hashes and measurements |
| `replace-next.md` | Remaining replacement protocol implementation brief |

`RPWRITE` requires `RPINOLD` and `RPINNEW` expectations (25 bytes each). It freshly
checks both files and compares all identity bytes before writing only the
preallocated private header, then closes/flushes and reloads it. The live editor
and export coordinator are not yet wired to supply those expectations.

`RPLOAD` validates stored schema/body, original dense metadata and allocation,
current carrier ownership and its exact slot. It does not prove current source
content or a name partition. `RPFRESH` additionally reads both ordinary files
and compares their current identities and full current catalog fingerprint with
the persisted record. Cold tests start with expected-identity RAM zero, proving
that the reader uses persisted tuples rather than a host fixture manifest.

All positive flags are invocation-scoped. `RPOK=1` alone is never permission to
rename or delete. After source names move, `RPLOAD` may still succeed while
`RPFRESH` deliberately refuses. No entry reconstructs split versions or resumes
moves. Failed/unknown private files are retained, not deleted by suffix.

The 107 cases include 64/32-KiB and 128/256-KiB pairs, empty files, expectation
mismatches, malformed records with recomputed CRCs, changed source bytes, exact
slot relocation, status errors, completed header-sector stops, selected torn
prefixes, complete/interrupted native source renames, actual full data volumes
and directories, user 15, busy-owner preservation and pending-context cleanup.
Writer oracles allow only the private 128-byte header to differ; cold readers
compare the entire card before/after and issue zero sector writes. These are
selected emulator observations, not arbitrary controller/power-loss qualification.

RPI1 probe image: 8,665 bytes; SHA-256
`605a0e29baa9c8291127bed9b2f3ce3738a7b974ab9c04b8f21add85aaa7066d`.
Total standalone reserved footprint: 10,841 bytes, including external scratch,
CRC table and stack. This does not prove an integrated editor memory fit.

## Reproduce the closing checks

Tested runtime in this workspace:

- Thorium: `/workspace/jhlagado/thorium`.
- TEC-OS fixture checkout: `/workspace/jhlagado/tec-os-viewer/tec-os`, HEAD
  `a6ece5a9e774fe2383877fa4918745394ad833f6`.
- Node `v24.22.1`; existing installed fixture dependencies.
- ROM SHA-256:
  `35893cab810bf6757e5992ec492ec37a113828674e33d10da2e48dfa706b0bc8`.
- Incumbent TED SHA-256:
  `c6c8374a8f3499e974503083e543738db4ad13aff96a7ae3c52c717d220a5573`.

From the Thorium root, in this workspace:

```sh
TECOS=/workspace/jhlagado/tec-os-viewer/tec-os TECOS_TAS_HOST=/workspace/jhlagado/thorium node experimental/ted-paged/test/native-rrecord.mjs
node tools/fmtcheck.mjs experimental/ted-paged/rp-style.dat
sha256sum dist/TED.COM
```

The native runner assembles the probe, builds isolated test cards and exercises
real ROM services. It produces `build/ted-paged/rrecord.json`. Match source,
runner, runtime, ROM and image identities before replacing retained evidence.
Use the compatible pinned checkout/dependencies; a different ROM is a new
qualification target. Serialize fixture imports because they rebuild shared
GLCD/SHELL artifacts. Do not edit source/runner during a run: footer identity
checks deliberately reject that. A lost process without a final report is not a
pass; check process/report state before retrying.

## Performance and practical limits

At an illustrative 4 MHz, the 64/32-KiB RPI1 request takes 47.44 seconds on A or
57.57 on B to write and verify. Cold metadata loading takes 3.31/8.47 seconds;
cold pristine checking takes 41.08/47.96. The B 128/256-KiB pair takes 165.54
seconds to record and 155.51 to inspect. These are guest-cycle samples with
stated cache context, not hardware wall times. They reject practical adoption.

Earlier equal-image/RAM work did identify useful reductions: block-start
reservation creation reduced A/B sector writes 69/134→9/10, and a one-way native
size hint reduced oversized-file refusal 201.88→8.83 guest seconds. Neither is a
claim of fast successful Save. Successful verification still repeatedly scans
whole physical files, though it streams bounded buffers rather than loading the
whole document into RAM. Read service counts and actual completed write counts
are retained; actual SD read-command counts are not yet collected here.

## Precise continuation boundary

Do not add a namespace writer immediately. First implement a read-only native
partial-partition inspector using persisted expectations and exact captured
slots/maps. It must reconstruct both complete versions when extent zero or later
extents are under different names, check every byte/CRC and refuse unknown or
cross-family overlap states. Finish old-to-prior before allowing any new-to-source
publication; a visible new SOURCE is not a terminal commit receipt.

Before selecting a streaming implementation, measure raw-directory cursor
preservation across same-volume snapshot reads with separate FCBs and explicit
DMA restoration. Close/flush and cross-drive operations already destroy cursor
continuation in prior evidence. Compare a streaming approach with bounded restart
costs rather than assuming independent BDOS search state. With persisted expected
identities, investigate a direct checked content pass versus recapture/reread;
that is an optimization hypothesis, not qualified code.

Then specify and qualify redundant prepared/terminal proof. Reserve/certify all
carriers before capturing their own directory layout; do not infer ownership
from suffixes. RPI1 flag 0 must not silently become a prepared certificate.
Integrate the live owned-map engine only with an explicit first-original backing
binding distinct from latest-before PRIOR/current SOURCE. Prove retained roots
across two growing/shrinking Saves and a subsequent fixed-size Save before GC.

Finally complete lifecycle/undo/block operations, required-console UI,
TAS/toolchain compatibility against current product repositories, practical and
hardware qualification, independent review and controlled distribution. Keep
correctness/data preservation first and measured I/O efficiency second. No
hardware, review or promotion gate may be completed from the current reports.
