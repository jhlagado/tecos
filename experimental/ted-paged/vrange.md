# Atomic byte-range metadata edits and optional coalescing

This records the `f2987d6` reference/capability slice. Later optional
[checked bounded staging](vchunk.md) implements owned range chunks; the
per-node reference and the legacy characterization remain available.

`VEDIT` adds insertion, deletion and replacement at arbitrary byte offsets in
the isolated immutable-index candidate. It composes private split/join operations,
checks the complete result, and then publishes one active root and length. It
preserves all older physical nodes and accepted roots on failure. This remains
**reference-interval metadata**: real source/insertion backing and source Save
integration are not implemented here. Ordinary text files, incumbent TED and
public distribution pins do not change.

## Inputs and publication

- `VPOS` and `VECUT`: u32 position and number of bytes to remove.
- `VEHAS=0`: no insertion reference; `VSPEC` is ignored.
- `VEHAS=1`: insert the positive kind/offset/length reference in `VSPEC`.
- `VEMODE=0` (default): use the existing verified AVL join reference.
- `VEMODE=1`: use `VCJOIN` to pack small leaves and coalesce compatible edges.

Invalid selectors, positions, deletion ranges and insertion references reject
before allocation. Range checking compares removal length with the remaining
suffix, avoiding addition overflow. Expected final length must stay below
01000000h; a fresh root check also requires its length to match active `VDOC`.
The original `VPOS` is restored on return. Other search/constructor scratch is
not a public cursor or persistent session protocol.

An explicit zero-change request returns the checked active root without writes.
Deleting the whole document publishes empty without allocation. Whole replacement
(including insertion into empty) needs only one verified leaf. These paths
bypass the conservative compound reserve; no-op and clear work with exhausted
node IDs. Frozen mutation still rejects them through the normal guard.

Other edits first split the accepted root at the position, then split the
remaining suffix by the deletion length. The retained prefix, optional new
reference and final suffix are joined while the old public root/length stay
unchanged. The final root length must match the admitted result before publication.
No intermediate root is selected. `VRESULT` is the accepted root on success.

Failed admitted work returns `VRESULT=0`, restores the input position and retains
the active root/length and old physical prefix. Allocation/write uncertainty
freezes mutation, consuming attempted IDs. The range operation tracks its own
initial cursor rather than the most recent nested constructor's cursor. Busy
entry rejects before clearing an outer batch's result/work fields; other entry
failures clear the result. This is not a persistent undo or recovery registry.

## Packing and coalescing

`VCJOIN` joins known ordered `VLEFT`/`VRIGHT` handles without publishing. Empty
sides reuse a checked existing handle without allocation or an ID reserve.
Compatibility means equal backing kind and exactly contiguous backing offsets;
it does not infer equality of unrelated text bytes.

When both inputs are leaves and total descriptors fit thirteen staged slots,
the existing 117-byte array holds their concatenation. The right data is shifted
before copying the left, avoiding a second right-root read. All compatible
neighbors are merged into `VCHECK`. At most twelve resulting entries form one
verified packed leaf; thirteen incompatible entries fall back to AVL joining.

For larger trees/leaves, the last left reference and first right reference are
checked privately. If compatible, two splits remove those edge references, one
merged leaf replaces them, and retained pieces are rejoined. Otherwise ordinary
AVL join is used. With canonical inputs, boundary coalescing preserves canonical
intervals. It does not globally normalize untouched internal fragmentation in
arbitrary older/noncanonical trees. The small-leaf packing path can normalize
compatible entries inside those leaves.

This is a correctness reference with **per-node close/flush/readback barriers**,
irrespective of the older `VBMODE` setting. The default remains reference mode;
the coalescing mode is a measured experimental alternative, not an adoption.

## Bounds and declared RAM

Conservative compound ID reserves precede interior construction. Let
`B=min(original height+2,32)`. Reference mode reserves `(6B+8)B+32`; coalescing
mode reserves `(18B+24)B+192`. These cover constituent split/join guards and
intermediate nodes, intentionally overestimating actual work. The general
coalescing constructor checks `(6H+8)H+64` for two edge splits, one merged leaf
and two joins. Small-leaf packing uses its single-node constructor's guard.
These formulas can reject near exhaustion even when fewer IDs would fit. They
are not filesystem space/directory admission or exact physical-I/O plans.

Code/state is **6,746 bytes**, 1,477 more than the previous split slice. External
reservations remain 256 node buffers, 96 path bytes, 117 structural bytes,
1,024 CRC bytes and 512 stack: **8,751 reserved bytes**. No new external arena
is added. This remains a sparse diagnostic layout; integration must account for
overlapping existing engine arenas and shared code. It is not a full-editor RAM
claim. Observed range-run stack use is 50 bytes and join depth six, not worst-case
qualification or grounds to shrink the declared stack.

## Same-binary/RAM functional comparison

Two native machines start from the same 196,609-byte logical original reference.
They perform the same 32 disjoint fixed-size patches, then restore those ranges
in reverse order. Only `VEMODE` differs. Every result is compared with an
independent descriptor-array range model, normalized intervals, decoded AVL/
length/order invariants, native route samples and old prefixes/roots. Selected
complete per-descriptor checks and retained snapshots also pass. Tree shape,
history allocation and warmed ROM caches differ by design; caches are not
independently cold-normalized. Setup/oracle/query work is excluded from timings.

| Median emulated seconds at 4 MHz | Reference | Coalescing |
| --- | ---: | ---: |
| 32 patches | 6.014473 | 6.190968 |
| 32 restores | 6.803302 | 7.670661 |

Coalescing is **2.9% slower on patching and 12.7% slower on restoration** in this
workload. It restores the final view to one reference instead of 65 and reduces
allocated retained index space by 7.5%, but is not an immediate edit-speed win.
Both are too costly to treat as accepted interactive performance. These are
functional observations, not best-budget/full-engine or hardware acceptance.

| After 64 edits | Reference | Coalescing |
| --- | ---: | ---: |
| Logical index bytes | 162,048 | 151,552 |
| Allocated index bytes | 163,840 | 151,552 |
| Directory entries | 5 | 5 |
| Stored records | 1,266 | 1,184 |
| Live descriptors | 65 | 1 |

Both begin with one 128-byte node in a 4-KiB allocation. Historical nodes remain;
compaction is absent. Lower fragment count does not establish bounded history,
qualified undo ownership, or improved complete-file Save latency.

## Native evidence and limits

`test/native-vrange.mjs` passes **226 checks**, including the paired workload,
variable-size edits at record/64-KiB/EOF boundaries, growth beyond 256 KiB,
shrinking, empty/full replacements, packing/coalescing across larger roots,
selected mutation/readback failures and guard/ID/full-card cases. A watcher
requires the old root/length through construction and the full expected model
at final publication. Every actual write/flush in selected replacement scenarios
fails before and after its effect; selected reads/closes and damaged/checksum-
valid unexpected new readbacks fail without publishing. Postallocation failures
freeze further edits. Source sentinels remain unchanged after every native call.

`test/native-vbounds.mjs` adds **13 checks** for the logical maximum 00FFFFFFh,
length overflow, invalid optional selector and coalescing entry guards/empty-ID
reuse. Huge ranges there are synthetic metadata, not allocated text/backing or
a production capacity result. Host interval models are not native byte
materialization or independent human review. Selected BDOS effects are not
arbitrary directory/sector/controller/reset or hardware qualification.

Reports `evidence/vrange.json` and `vbounds.json` retain exact source/runner/
shared-fixture/ROM identities and binary SHA-256
`5e5227fb827927e9742bdcaeadd13ad696d25acfd7ee2e5a98cbd80bd0922eb4`.
Node's imported zero-test summary is not the explicit native assertion-case count.
All **1,716 existing candidate checks** pass on this binary: **1,955 candidate
checks** including the 226 range and 13 arithmetic cases. The separate writer
characterization adds 32 checks, kept distinct from runtime qualification.
Regression reports are `vindex-range-ref.json`, `vbatch-range-ref.json`,
`vpack-range-ref.json`, `vsplice-range-ref.json`, `vstruct-range-ref.json` and
`vsplit-range-ref.json` in `evidence/`. The fourteen-file static manifest passes;
historical evidence is unchanged. Mature editor-engine source stays on its
separate baseline.

## Checked staging is the next performance experiment

The separate [writer-FCB characterization](vstaged.md) finds that the pinned ROM
can read provisional records through their still-open writer FCB. This does not
enable batching here. A new native read path must check a staged node against
its expected payload identity before derived metadata uses it. Its own CRC alone
cannot detect a different self-consistent payload. Final expected-payload checks,
whole-operation root publication and failure/context guards must remain intact.

Investigate bounded chunks with expected-node CRC state and verified barriers,
plus native internal entries that preserve public busy rejection. Measure them
against this per-node reference at the same total RAM. Also avoid constructing
discarded split pieces when trimming ranges, rather than trusting a temporary
subtree merely because its records were written. Any replacement needs fault,
sector/boundary and complete-operation comparisons before adoption.

Real source/insertion backing and an independent materialized-byte oracle are
next integration work. Thousands of mixed edits, production admission,
persistent root/undo ownership and compaction, source Save/recovery, required
consoles, practical/hardware results, independent review and controlled
distribution remain open. No incumbent or public bundle changes here.
