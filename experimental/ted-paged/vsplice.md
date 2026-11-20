# Local descriptor-count edits in the isolated index

`vsplice.asm` adds `VINSERT` and `VDELETE` to the packed immutable-index
candidate. They operate on **span descriptors at exact logical boundaries**,
not arbitrary text bytes. A descriptor refers to a positive contiguous range
in original or insertion backing; these tests still use synthetic mappings,
not actual native materialization of backing bytes. Ordinary text files and
incumbent TED remain unchanged. This is a bounded W04 slice, not adoption of a
new editor backend.

## Contract and publication

`VINSERT` takes `VPOS` and the existing nine-byte `VSPEC` (kind, offset, length).
It inserts before the selected descriptor, or appends at inclusive document EOF.
The target leaf must have room: at most twelve descriptors after insertion.
An empty document accepts only position zero and creates one packed leaf.
Legacy singleton leaves are canonicalized to packed leaves in RAM before writing
a new immutable node; previously accepted nodes remain byte-identical.

`VDELETE` takes `VPOS` and removes the descriptor starting there. Deleting the
sole descriptor of the root publishes the empty root without disk writes; its
old node remains available to retained handles. Removing the last descriptor of
a nonroot leaf refuses pending parent removal/rebalancing. Deletion at EOF or
inside a descriptor refuses, as does insertion inside a descriptor. Boundary
routing picks the right child; a full target leaf refuses even if a neighboring
leaf has room. There is no silent redistribution or special public text format.

Insertion and nonempty deletion clone one leaf and its ancestor path. Shared
`VBEGIN` checks root-length domain and the complete path's node-ID budget before
any allocation; `VASCEND` performs checked ancestor reconstruction and final
publication. Reference mode verifies every node separately. Whole-path mode
retains the old public root throughout staged writes, drain and readback, then
publishes only after all expected payloads verify. Errors/uncertainty follow the
existing freeze rules; further mutations refuse while accepted roots remain
readable. Invalid/unsupported requests leave root, logical length and allocation
cursor unchanged. An empty-root deletion still requires the mutation guard.

Insertion uses bounded rightward overlap copying; deletion shifts following
entries left and clears the vacated trailing slot. Zero-byte shifts explicitly
skip block-copy instructions. No new external buffers or input arenas are
reserved. The binary is 3,326 bytes including state, up 531 bytes. With the same 256-byte
record buffers, 96-byte path arena, 1,024-byte CRC table and 256-byte stack, the
reserved total is **4,958 bytes**. The standalone arenas still require a disjoint
integration layout and full-engine shared-code accounting.

## Native checks and scope

`test/native-vsplice.mjs` runs independent descriptor-array models with 120
seeded edits in **each** publication mode, checking every descriptor's native
start/middle/end mapping and exclusive seek EOF after each change. Complete
host-decoded trees, old physical prefixes and prior-root semantic snapshots are
checked after accepted edits. The ordinary source sentinel is checked after
every native call. Node-write and flush counts are checked against the selected
path, with no new writes for deleting the final root descriptor.

Additional cases cover all twelve deletion/insertion slots, zero-byte shifts,
legacy and packed start/EOF insertion across 64/128 KiB, mixed leaf trees,
ancestor routing/length updates, empty/reinsert cycles, full-leaf/interior/EOF/
nonroot-underflow refusal, invalid references, total-length overflow and complete
ID exhaustion. Both publication modes and operations are tested with selected
write, close, flush, failed/damaged readback and checksum-valid unexpected
payloads; these retain the old root and freeze mutations. A genuinely full
**preboot** card refuses the first insertion in both modes. There is no claim
here of an existing-root disk-full deletion test or arbitrary sector/reset
coverage. An initial postboot host-image fill was discarded as invalid because
the running filesystem retained cached allocation state.

All **317 new checks** pass, along with **143 regressions** (47 node, 53 batch,
43 packed): **460 native candidate checks** on this binary. Retained reports
are `evidence/vsplice.json`, `vindex-splice-ref.json`, `vbatch-splice-ref.json`
and `vpack-splice-ref.json`. The nine-file static manifest passes.
Exact source/runner/shared-fixture/ROM hashes are retained with each result.
Node's zero-test summary comes from imported fixtures; explicit case rows count
these native assertions. Host models are useful separate algorithms, not an
independent human review. No performance comparison is inferred from the
correctness sequences or earlier binaries' latency samples.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vsplice.mjs
```

## Remaining work

Split full leaves and insert/remove/rebalance parent paths atomically, then add
arbitrary byte-boundary splitting, multi-leaf range edits and coalescing. Qualify
failure admission, disk-backed root/undo ownership and safe compaction. Connect
real backing bytes and compare complete engine operations at equal declared RAM,
including retained-history disk traffic. These are prerequisites to adoption;
small local operations alone do not solve the measured source-Save latency.

Size-changing Save/recovery, lifecycle/undo/blocks, required-console UI, practical
hardware measurements, independent review and controlled distribution remain
open. This does not qualify W04 or W06–W12 as complete.
