# Localized immutable index: isolated native reference

`src/vprobe.asm` is a separate native candidate for W04, alongside the existing
whole-generation index. It implements checked immutable node storage, balanced
binary chunk-tree construction, 32-bit seek, known-root selection and localized
**exact-leaf replacement**. It does not implement general byte insertion,
range deletion, leaf splitting, automatic rebalancing or editor integration.
Existing engine/TED source and all production pins remain unchanged.

This proves a path-copy primitive, not W04 completion or a chosen index format.
The candidate's current timing and retained-node cost require redesign before
adoption. `v32.asm` retains an isolated copy of the reference arithmetic body;
integration should reuse the existing primitives instead of linking duplicates.

## API and storage contract

The private `VINDEX.VXP` file contains append-only 128-byte records. IDs are
1-based 16-bit record handles; zero is the empty root. The current counter
reserves at most 65,534 nodes (almost 8 MiB of logical private file). This is an
explicit node-store bound, not a 16-bit document-position limit. Logical lengths
and reference offsets are 32-bit, constrained to the current <16-MiB domain.
A 96-byte path buffer holds at most 32 three-byte parent/side frames.

Each record contains type/height, self ID, total logical length, either two child
IDs plus left-subtree length or a kind/reference offset, and CRC32 over bytes
0–123 stored at 124–127. Child IDs must precede the parent, preventing cycles.
Type, height, length, offset domain, child ordering and selected child's expected
length are checked. This is accidental-integrity detection, not authentication.
The new per-record format is a private candidate, never a user text-file format.

| Entry | Inputs / successful behavior |
| --- | --- |
| `VINIT` | Explicit `VDISK` (default B), current user; refuses an existing name, creates/drains empty private file |
| `VLEAF` | `VSPEC`: kind u8, offset u32, positive length u32; returns a checked immutable handle in `VRESULT` |
| `VBRANCH` | `VLEFT` / `VRIGHT` known handles; validates both and refuses height difference >1 before creating a parent |
| `VSELECT` | `VTARGET` known handle, or zero; validates root metadata and updates RAM `VROOT` / `VDOC` |
| `VSEEK` | `VPOS` u32 in `VROOT`; returns kind, adjusted offset and remaining span length in `VSPAN` |
| `VREPL` | `VPOS` must be an existing leaf's logical start; `VSPEC` replaces that leaf, retaining topology/height |

`VRESULT` is meaningful only on success. Root/next-ID state is RAM-owned and
not a disk session registry. Only handles obtained through the live candidate
are supported; arbitrary IDs/files are not authenticated imports. Source/insert
reference bounds against actual backing files remain the future caller's job.
This component returns mappings and does **not** read/materialize their text.
Its u32 tests therefore prove index addressing/length arithmetic, not a new
complete text-file editor or replacement for existing byte-read evidence.

In default per-node reference mode, `VREPL` reads/verifies the chosen path before
allocation, validates the new total,
creates a replacement leaf and clones each ancestor with updated lengths. Only
after every new node has closed, flushed and read back exactly does it publish
`VROOT`. It never rewrites an older node. A failure leaves the accepted root
unchanged; reserved IDs are not reused. An uncertain write/close/flush/readback
sets `VREADY=2` and freezes further mutation while allowing checked old-root reads.
There is no qualified retry/restart ownership protocol yet. Completed orphan
nodes from an unpublished path remain allocated.

`VERR`: 0 success, 1 range/unsupported shape, 2 I/O/uncertain node commitment,
3 integrity, 4 existing/busy, 5 closed, 6 context, 7 mutation frozen. Public
operations bind the configured/FCB drive and captured user before node I/O.
They do not establish a medium-generation lease. Private-file replacement,
external program return and live card import must be handled by W09 lifecycle
invalidation before this could be integrated. Existing names are not reclaimed.

## Native evidence and measured costs

`test/native-vindex.mjs` retains 47 native candidate checks using actual ROM
file operations on disposable cards. An ordinary source sentinel stays byte-
identical throughout. Checks cover:

- Logical positions beyond 64 KiB and metadata growth past 128 KiB, plus readable
  older roots after replacement.
- A natively built balanced 320-fragment tree (639 initial nodes, 65,595 logical
  bytes, height 10). Native seek checks every span's start/middle/end and EOF
  initially and after the edit sequence against an independent mapping model.
- Thirty-two seeded variable-length exact-leaf updates. Independent host decoding
  checks all serialized node CRCs, IDs, child ordering, heights, subtree lengths
  and complete span lists after each update. Native samples check routing, and
  selected prior roots are decoded fully and sampled natively after later edits.
  Every update also compares the entire old physical-file prefix unchanged.
- Unsupported interior/EOF, zero length, invalid kind and reference overflow
  refuse before allocation/root change.
- Returned write/close/flush/readback errors after effects preserve the accepted
  mapping and freeze uncertain mutation. Actual full data area and a foreign
  workspace refuse without publishing a root.
- A real-ROM competing writer deliberately damages a private node; reads and
  mutation detect it before allocating. A checksum-valid out-of-domain reference
  also refuses. Fixture-only restoration is explicit, not automatic recovery.
- Drive/FCB/user mismatch refuses before node reads/writes.

The corrected retained run uses the actual selected path depth (9 or 10 nodes),
not the root's maximum height for every leaf. An earlier fixture made that
incorrect assumption. Intermediate runs while adding validation were discarded;
only the final source/runner/ROM-identified report is passing evidence.

At the first reference slice, the isolated probe is **1,972 bytes**, plus 256 node-buffer bytes, 96 path bytes,
1,024 CRC-table bytes and 256 stack bytes: **3,604 reserved bytes**. The standalone
arenas are 4000h–40FFh for two records, 4100h–415Fh for the path, and 7000h–73FFh
for CRC. These overlap reference engine regions and are **not an integration
profile**. A combined adapter must assign disjoint buffers and account for
shared code, actual stack and old/new index state.

Across 32 updates, each replacement writes 9–10 nodes and makes 9–10 flushes;
median is **2.112 emulated seconds at 4 MHz**, with 26 node reads and nine flushes.
These samples exclude tree setup and model checking. Lower ROM caches are not
independently normalized; no hardware/statistical latency claim is made.
The earlier 1.938-second whole-generation number is a different operation,
implementation and total budget. This is **not** an equal-RAM full-engine speed
comparison and establishes no winner.

Logical index storage grows from **81,792 to 120,064 bytes** after 32 updates,
retaining 938 nodes rather than just the 639 in the current tree. These are actual
file lengths, excluding allocation rounding. There is no compaction, root
registry or retention policy. Fewer path writes do not by themselves justify
this much larger node representation or its historical growth. The current
reference is deliberately not selected for editor integration.

Exact native source/runner/ROM identities and counts are retained in
`evidence/vindex.json`. No prior engine files changed, so the existing linked
engine evidence remains its separate qualification baseline. Native assertions
and host decoders are not independent human review.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vindex.mjs
```

## Next measured candidate stages

1. Compare per-operation batched publication against the per-node barrier
   reference in the same binary/declared RAM. Keep old root publication deferred
   until every new node is drained and verified. Measure the added state/FCB,
   flush reduction, source-independent private writes and failure boundaries.
2. Compare denser multi-span leaves/higher fanout and packed versus sector-aligned
   nodes. Include metadata, close/flush/readback and retained-root disk growth;
   do not trade a traversal speedup for unacceptable capacity silently.
3. Implement general splitting/joining/range deletion, coalescing and balancing,
   tested against an independent span/byte model across page/64-KiB boundaries.
4. Add a compatible engine adapter and equivalent complete-operation, equal-RAM
   workloads against the existing index. Persistent root/undo policy and safe
   compaction remain W09 work; selected device/directory/controller/restart and
   hardware qualification must remain distinct.

There is no unsaved-session restart recovery, disk-backed user undo, file block
UI, size-changing source Save, required-console editor or controlled release
in this slice. Ordinary source files and incumbent TED remain unchanged.

[Whole-path batching](vbatch.md) now compares an opt-in single explicit barrier
with the per-node reference in the same 4,002-byte declared budget. It retains
root deferral and verifies all intended new payloads. Current reports include
shared fixture identity; earlier source/runner/footprint evidence stays historical.

[Packed leaf comparison](vpack.md) now supports up to twelve descriptors per
leaf in the same binary/RAM, reducing measured path traffic and retained-node
space. Current candidate reports include `*-pack-ref.json`; older metrics and
footprints retain their original identities. General splicing/integration stays open.
