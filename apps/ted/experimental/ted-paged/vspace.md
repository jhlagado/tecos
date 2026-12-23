# Optional preflight of private spill space

`vsprobe.asm` is a separate candidate that inserts `VSPREF` into a copy of the
owned append implementation. The earlier append/window/range probes and current
TED stay unchanged. `VSMODE=0` is the default reference; mode 1 enables a
read-only conservative space check before either private payload or index
writes. It uses the same binary and reserved RAM in both modes. This is an
admission experiment, not a physical allocation reservation or adopted policy.

## Accounting and supported contract

The check uses the existing conservative node-ID bound in `VEBUDGET`, not a
second simulation of the edit. For validated tree height H it uses
B=min(H+2,32); the reference bound is (6B+8)B+32 nodes and the coalesced bound
is (18B+24)B+192 nodes. Complete replacement needs one new node; explicit no-op
or complete deletion needs no new allocation. Pure partial deletion still
requires metadata admission. The bound's complete proof and a tighter planner
remain open; selected observed allocations are checked against it.

Current dense index records are `VNEXT-1`, and dense private log records are
`VATAIL/128`. Actual physical file sizes must match before prior allocation is
credited. Ready-state ownership excludes uncertain prior writes. Sparse files,
external mutation and sharing the workload with another allocator are outside
the contract. A size mismatch refuses with context error, not extra credit.

Only the pinned wide-pointer DPBs with BSH=4/EXM=0 (2 KiB) and BSH=5/EXM=1
(4 KiB) are supported, with DSM above 255 and DRM below 4096. This is not a
validator of arbitrary DPB pointers or all geometry fields. Reported free space
is trusted platform data; its divisibility is checked but not its upper bound
against media capacity. Geometry/returned-status corruption is not generally
qualified.

For each file separately, added blocks are ceil(projected records/block)-
ceil(current records/block). Added directory entries are the corresponding
ceilings over eight wide block pointers, with at least one entry for each
already-created empty file. Per-file rounding occurs before summing; one file's
unused allocation does not pay for the other. Counts use 32-bit scratch words.
The private log still has its existing 65,536-record (8 MiB) limit.

The implementation captures the caller's default drive, selects the owned work
drive, queries its DPB and free records, then enumerates every raw directory
slot. Only E5h slots count as free; other users' entries remain occupied. It
checks slot order and exact terminal exhaustion. The default is restored before
file-size queries and ownership is rechecked before success. Insufficient
blocks or entries returns code 9 without freezing or changing accepted state;
space may be reclaimed externally and the same edit retried under the stated
same-media ownership contract.

A failed restore is retried once while retaining error 2. If both attempts fail,
`VSPEND` retains the target and the logical default may remain changed. The next
mutation must finish cleanup, even after disabling preflight. A restart/reset
does not recover this RAM-only pending state. Runtime write failures can still
occur after admission and retain the existing uncertainty/freeze behavior.

## Native evidence and cost

Reports `evidence/vspace.json` and `evidence/vspending.json` record exact source,
runner, fixture, ROM and binary identities. The two-file append/index workload
runs through the pinned TEC-OS ROM. The final report counts, not Node's imported
zero-test summary, count explicit assertions. Source and unused input-file
sentinels are checked by the fixture after each native call.

The admitted profiles cover work drives A/B, 2/4-KiB allocation, whole-window
and changed-interval spills, preflight on/off, exact native rounding versus a
separate host formula, actual block/entry growth and complete virtual-byte
comparison. Other cases cover constrained allocation and a full directory,
selected before/after failures in drive selection, geometry/free-space queries,
raw search, index/log open/size/close, nonmutating rejection and retry, no-op,
partial/complete deletion, synthetic ceiling boundaries through record 65,536,
and two consecutive restore failures followed by cleanup across policy disable.
These are selected returned-status cases, not hardware power-loss evidence.

Run serially from Thorium (fixture imports build shared service artifacts):

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vspace.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vspending.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
```

The combined result is 61 explicit cases: 40 admission/allocation/failure and
21 ceiling/pending-cleanup cases. Synthetic ceiling checks are not 65,536-record
physical file growth tests.

| One-byte insertion into 4-KiB source | Reference seconds | Preflight seconds |
| --- | ---: | ---: |
| A, whole window | 1.070325 | 2.481540 |
| A, changed interval | 0.919883 | 2.331555 |
| B, whole window | 1.068865 | 4.089669 |
| B, changed interval | 0.918316 | 3.937121 |

These are single guest-cycle samples divided by 4 MHz, including the complete
spill and preflight but excluding setup and oracle reads. They are not board
wall times or cold-normalized distributions. Directory scanning adds roughly
1.4/3.0 seconds on these A/B profiles and dominates the improvement sought.

The coalesced height-one estimate allows 426 additional index records. On B,
the two-file budget is 14 blocks (56 KiB) and one directory entry, although the
observed insertion consumes only one block and no extra entry. On A it is 27
2-KiB blocks and three entries. A card prepared with 8 KiB headroom accepts the
reference edit but rejects the guarded edit before writes. This deliberate
false refusal is retained as evidence against adopting the coarse policy.

Code/state is 13,398 bytes, binary SHA-256
`544d4ad3894e5f8f66b1718bd484b260f35d2ffb601cc9ac44c0c2492fd0601e`.
The first 8,848 bytes retain the frozen held-reader prefix. A separate 128-byte
directory DMA buffer occupies `6480H..64FFH`; prior external reservations are
6,229 bytes, totaling **19,755 reserved bytes**. Both modes pay this footprint.
The sparse diagnostic layout and final stack guard do not qualify a combined
Save/UI layout or worst-case stack use. The static catalog covers 30 sources
with no exceptions; earlier reports retain their earlier identities and are
not counted as reruns of this changed probe.

## Next design decisions

Keep preflight disabled by default. A useful production policy needs a tighter
node-growth plan, a cheaper checked allocation/directory budget or actual
reservation mechanism, invalidation rules and measured failure-space allowance.
A cached count cannot silently outlive external filesystem allocation. Repeated
full scans per dirty window are too expensive in these profiles. Compare any
replacement at equal total RAM and include planning cost and premature refusal.

W04/W05 production admission remains open, alongside undo-aware reclamation,
general session lifecycle, fresh source identity/before-image and size-changing
Save integration, required-console UI, practical hardware evidence, independent
review and controlled distribution. Ordinary source text, incumbent TED and
public bundles remain unchanged; this slice does not complete W01–W12.

## Follow-up: nonempty-log refusal

Repeated-edit coverage subsequently found that this historical probe shifts
the scratch word after `VSLOG` because `COPY32` advances HL. The first empty-log
operation is covered here; later nonempty-log edits can refuse with context
error 6 before writes. The 61 retained cases did not cover consecutive
successful admissions. The corrected separate single-span budget candidate
reloads the log address and adds consecutive-edit byte checks; see
[the follow-up](vbudget.md). This optional probe remains disabled and is retained to reproduce
its original evidence, not as a qualified admission implementation.
