# Structural immutable-index operations

This extends the separate localized-index candidate with native AVL joining,
full-leaf splitting and removal of empty leaves/parents. The existing bounded
`VINSERT`/`VDELETE` APIs remain reference operations. New `VXINSERT`/`VXDELETE`
accept descriptor-boundary edits across a growing balanced tree, falling back
to the existing fast path when a leaf's count stays within its bounds.

These remain **logical span mappings**, not native reads from real original or
insertion backing. User files stay ordinary text, incumbent TED stays unchanged,
and the mature Save/recovery engine is not modified. This is not W04 completion
or a production-backend selection.

## Join and structural publication

`VJOIN` takes ordered `VLEFT`, `VRIGHT` known immutable handles, with zero as an
empty subtree. It returns a verified result handle without changing `VROOT`.
It follows only the taller spine, builds a balanced branch at compatible heights,
and reconstructs ancestors with single or double AVL rotations. Old records are
never rewritten. Every resulting parent's lengths/heights are built from checked
child roots. A depth counter refuses recursion beyond 32; the diagnostic reserves
512 stack bytes, rather than the earlier 256. This is a bounded implementation,
not a full-tree import validator for arbitrary CRC-valid foreign metadata.

Join checks summed logical length and a conservative `3 * height difference + 1`
node-ID reserve before construction. Empty joins need no reserve. An error after
allocation retains the accepted root, returns no successful result handle and
freezes further mutation. Partial new nodes are retained, not reclaimed/reused.

`VXINSERT` splits a full twelve-descriptor leaf into six and seven entries after
inserting the new descriptor at any of its thirteen boundaries. A 117-byte scratch
array at 4200h holds the new descriptor list while verified node writes reuse the
record buffers. Both children are constructed, joined, and rejoined with every
unchanged ancestor sibling. `VXDELETE` removes the parent of a newly empty leaf,
keeps its verified sibling, then rejoins ancestors. A root parent can collapse
to its sibling without writing any node. Deleting the final document descriptor
continues to publish an empty root through the earlier guarded operation.

Structural admission checks final length and a conservative `4 * path depth + 10`
remaining node-ID budget before writing. A rejoin can create one intermediate
branch plus three rotation nodes, hence four per ancestor rather than three.
The margin also covers initial leaves and the joins' own conservative local
reserves. It is an ID guard, not filesystem space reservation. Each join also checks its local reserve; conservative refusal near
ID exhaustion is intentional. Final result length must match the admitted
logical length before root publication. Unsupported interior positions and
out-of-domain lengths still refuse; normal seek EOF remains exclusive.

## Barrier choice and efficiency

The new structural path deliberately uses **verified per-node writes**, including
close/flush/readback after each newly written node, regardless of `VBMODE`.
The current batch implementation cannot safely read provisional generated nodes
through its separate reader while the writer is still open; rotations need those
child nodes. Reusing that batching path without redesign would weaken the checked
publication contract. Structural root publication waits until all constituent
operations verify. Normal within-leaf changes retain their selectable per-node/
whole-path implementation.

This is a correctness reference with an explicit efficiency limitation.
The isolated binary/state is 4,579 bytes. With 256 record buffers, 96 path bytes,
117 structural scratch bytes, 1,024 CRC bytes and 512 stack, **6,584 bytes** are
reserved: 1,626 more than the prior count-edit slice. This is a sparse diagnostic
layout, not a full-engine/editor footprint.

Twenty-three successful multi-flush operations in the growth/mixed sequence
observe 3–9 node writes/flushes and 0.645690–2.872481 emulated seconds at 4 MHz,
with a 2.324359-second median. These are selected functional observations,
excluding normal one-flush and zero-write operations; they are not a paired
benchmark or hardware/practical latency acceptance. They make barrier reduction
a concrete requirement before adoption. After the final empty document, the
native allocation cursor still records 2,526 appended nodes (323,328 logical
index bytes), with seven old roots rechecked. This is derived logical history,
not a new measured filesystem-allocation result; collection is not implemented.

 It does
not claim practical editing latency, lower complete-Save time or an equal-budget
win over the existing full engine. A subsequent version should carry verified
child metadata or use a qualified staging/readback strategy, measure both with
the same total RAM, and reduce redundant root reads/barriers. Retained-history
space, root/undo ownership and compaction remain essential design work.

## Native evidence

`test/native-vstruct.mjs` compares joins of empty, leaf, perfect and mirrored
asymmetric AVL roots with an independent descriptor-array oracle and full host-
decoded tree/height/length invariants. Native sample mappings and exclusive EOF
are checked; old physical prefixes remain identical. Execution watches require
an unchanged accepted root throughout calls, a stack within the reserved arena,
and execution of double rotations/tall-spine joining.

All thirteen full-leaf insertion slots produce the exact six/seven split and
cross the 64 KiB length boundary. Further sequences grow both ends, make seeded
mixed edits and drain alternating ends back to empty. Complete decoded models
are compared after every operation, native sample routes/EOF after each, full
native per-descriptor checks periodically, and prior roots are checked after
later structural edits. The ordinary source sentinel is checked every call.

Fault cases cover every actual node write and flush in the selected split and
deep-parent-removal scenarios, failing before or after their effects. Selected
first/middle/last reads and closes fail after actual effects. The first new-node
readback is also damaged or replaced with a different checksum-valid payload.
All failures retain the accepted root and old physical prefix; failures after
allocation freeze further structural mutations. ID exhaustion rejects before
writes. These are selected operation/BDOS cases, not arbitrary card-sector,
directory/controller/reset qualification or independent human review.

All **949 new checks** and **460 existing checks** pass: **1,409 native candidate
checks**. The new run observes join depth six, 46 bytes of stack and 71 entries
to the double-rotation routine. These observations do not establish a worst-case
stack bound or justify reducing the declared 512-byte arena. The depth guard is
still 32. The eleven-file static manifest passes.

Reports are `evidence/vstruct.json`, `vindex-struct-ref.json`,
`vbatch-struct-ref.json`, `vpack-struct-ref.json` and `vsplice-struct-ref.json`,
all on binary SHA-256
`084a93e74f687179daba677bc3f928d938659fb55bf895aa46253adb10da44cd`.
They retain exact source/runner/shared-fixture and ROM identities. Node's imported
fixture summary of zero tests is not the explicit native assertion-case count.

Historical evidence stays tied to its original binary. The four previous
candidate suites are rerun with the new source identities and declared 512-byte
stack/117-byte structural arena. Mature engine source is unchanged, retaining
its separate qualification baseline. No performance conclusion follows by
mixing the new functional samples with earlier binary measurements.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vstruct.mjs
```

## Next work

The next implementation slices are:

1. Split a known root at an arbitrary byte offset into two verified handles,
   including zero/EOF and a split inside a backing reference. Keep the public
   root unchanged even while constructing results.
2. Replace/delete multi-leaf byte ranges through those split/join primitives,
   coalesce adjacent compatible references, and retain old roots on every failure.
3. Attach actual source/insertion backing and compare every materialized byte
   against an independent reference through thousands of mixed edits, including
   64/128/256 KiB documents, boundaries and growth within a fixed RAM budget.
4. Compare complete operations with the existing index at equal RAM, including
   native window spill, metadata/barriers, allocated history and actual disk I/O.

 Qualify production disk-space admission, persistent root ownership,
undo-aware retention and safe compaction. Optimize structural barriers from
measurements while preserving the reference implementation.

Size-changing Save/recovery, lifecycle/undo/file blocks, required-console UI,
practical/hardware performance, independent review and controlled distribution
remain open. No incumbent promotion or downstream pin is changed here.
