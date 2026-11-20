# Splitting a known root at an arbitrary byte offset

`VSPLIT` takes `VTARGET` (a known immutable root) and `VPOS` (an inclusive byte
boundary), returning verified prefix and suffix handles in `VSLEFT`/`VSRIGHT`.
The prefix has length `VPOS`; the suffix has the remaining length. `VRESULT` is
zero on success because the result is a pair. Neither the active `VROOT` nor its
`VDOC` changes, even when the supplied root belongs to a different retained
snapshot. Returned handles are meaningful only with `VERR=0` after return.

This is a separate candidate metadata operation. It splits **reference intervals**,
not native text backing yet. Saved files stay ordinary text; incumbent TED and
the existing mature engine/Save implementation remain unchanged. There is no
range-replacement UI, undo persistence, compaction or distribution change.

## Construction and failure contract

The existing search routine now has a private-root entry (`VSROOT`, root in HL).
The public search path still loads `VROOT`. The split constructor searches the
supplied root without selecting it or temporarily publishing a different root.
Known empty input accepts only position zero. Zero/EOF on a nonempty input check
its root and reuse the existing handle without writing nodes or checking ID
reserve; an exhausted cursor does not prevent these endpoint results.

For interior positions, a reference can become two positive references with the
same backing kind and correctly adjusted offsets/lengths. Existing descriptors
before and after it retain their order and values. The 117-byte structural array
holds at most thirteen references distributed across two leaves, each with at
most twelve entries. A split at a leaf's start reuses that whole leaf as the
right result. Empty pieces use handle zero; zero-count block copies are skipped.
Legacy singleton leaves stay readable and are canonicalized only in new nodes.

While walking back up the selected path, a split in a left child rejoins the
right result with the old right sibling; a split in a right child rejoins the
old left sibling with the left result. Existing AVL joining verifies every new
node separately. The other result is retained. Both final root lengths are
checked against the original length and byte position before exposing the pair.
Old physical records are never rewritten.

Admission uses the deliberately generous ID bound
`(3 * original root height + 1) * selected path depth + 10` before constructing
interior results. It bounds each possible ancestor join conservatively rather
than claiming an exact allocation plan, and can reject near exhaustion even
when a smaller operation would fit. It reserves no actual filesystem space.
The join itself also checks its local reserve. Production space/admission and
more precise costing remain open.

After construction fails, both output handles and `VRESULT` are zero. Busy
entry rejection returns before clearing any shared result/output/work state,
so it cannot overwrite an outer batch's state; `VERR=4` invalidates the result.
Other entry guard failures clear this constructor's outputs. A failure before any
allocation leaves the mutation state usable unless another guard rejects it.
An allocation/write uncertainty freezes mutation while preserving the active
root and old physical prefix; attempted IDs are not reused. The mutation guard
also applies to endpoint operations. A later read can still use an accepted
root while mutations are frozen. This is not a restart/ownership protocol.

No new external arena is needed: split shares the existing structural scratch,
record buffers, path and CRC table, with the declared 512-byte stack. Code/state grows 690 bytes to **5,269 bytes**. Together with the unchanged
256 node buffers, 96 path bytes, 117 structural bytes, 1,024 CRC bytes and 512
stack, the total is **7,274 reserved bytes**. This remains a sparse diagnostic
layout, not full-editor integration accounting.

## Native checks

`test/native-vsplit.mjs` uses independent descriptor-array slicing and interval
normalization. It checks every byte and boundary in a twelve-entry leaf,
legacy/packed references across 64 KiB, and mixed large references/totals beyond
256 KiB. Multi-leaf boundary positions exercise both ancestor directions;
seeded split/rejoin sequences preserve the same logical reference intervals and
retain earlier roots. Complete decoded trees must retain correct AVL heights,
child ordering and lengths. Native start/middle/end samples and exclusive seek
EOF are checked, with full per-descriptor checks on selected cases. No native
materialization of the backing bytes is claimed by this interval oracle.

A step watcher checks that active root and document length never change. Output
fields remain zero through construction; only successful completion exposes the
complete expected pair after all barriers and final checks. Source sentinels are
unchanged after every call, and the old index prefix is identical. Endpoints
allocate nothing, including at exhausted IDs. Invalid positions/handles, frozen
mutation, changed drive, and a genuinely preboot-full empty workspace are
covered without an invented postboot allocation state.

For two selected structural split scenarios, every actual node write and flush
fails before and after its effects. Selected first/middle/last reads and closes
fail after effects; the first new-node readback is damaged or substituted with
a checksum-valid unexpected payload. Failures return no pair, preserve the
active document and original prefix, and freeze after allocation. These are
selected BDOS effects, not arbitrary directory/sector/controller/reset or
physical-hardware qualification. Host models are not independent human review.

All **307 new checks** pass, including the busy-state preservation case. The
new run observes 48 stack bytes and join depth six; these are observations,
not worst-case qualification or justification to shrink the 512-byte reserve.
The twelve-file static manifest passes.

The 48 seeded split calls over a 156,965-byte logical view observe 6–16 node
writes/flushes, 1.635164–5.335040 emulated seconds at 4 MHz and a 2.991931-second
median. Samples exclude companion rejoins, setup and oracle checks. They are
functional observations, not a paired engine benchmark or practical/hardware
acceptance. Repeated splits/rejoins grow 64 descriptors to 112 despite identical
normalized intervals; five prior roots remain checked. Coalescing and structural
barrier reduction are concrete requirements before adopting this candidate.

The new report is `evidence/vsplit.json`, binary SHA-256
`80b14938e231ffe4344d36a9836049109e22964e2a9ec7602d91e7a8d84ea108`,
with exact source/runner/shared-fixture/ROM hashes. Node's imported zero-test
summary is not the explicit native assertion-case count.

After the shared search entry changed, all **1,409 existing candidate checks**
were rerun on this binary and pass: **1,716 native candidate checks** in total. The
regression reports are `vindex-split-ref.json`, `vbatch-split-ref.json`,
`vpack-split-ref.json`, `vsplice-split-ref.json` and `vstruct-split-ref.json` in
`evidence/`. Earlier evidence stays tied to its original source
identities. The mature editor engine source does not change and retains its
separate qualification baseline.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vsplit.mjs
```

## Next work

Compose range insertion/replacement/deletion using private split and join,
including empty insertion and deletion to empty. Coalesce adjacent compatible
references across boundaries. Attach actual source/insertion backing, compare
every materialized byte with an independent reference through thousands of
mixed edits, and measure complete operations with equal declared RAM.

Per-node structural barriers and retained-history growth still require redesign
before adoption. The conservative ID bound is not a production reservation
system. Persistent ownership/undo/compaction, source Save/recovery integration,
required-console UI, practical/hardware performance, independent review and
controlled distribution remain open. No W04 or later acceptance gate is closed
merely by this constructor.
