# Packed immutable leaves: measured candidate comparison

The isolated index now supports type-2 leaves containing 1–12 nine-byte span
references. Single-span type-0 leaves remain supported, and type-1 parents stay
binary. Both layouts use the same current binary, two record buffers, path arena,
CRC table and stack budget. No editor/Save implementation, user text format,
incumbent TED or distribution pin changes.

This extends descriptor replacement at known span boundaries. It does not add
arbitrary byte splitting/insertion, span-count changes, range deletion,
automatic rebalancing, text backing, persistent root ownership or compaction.

## Format and boundary rules

The existing node type/height/self ID/total length/checksum fields remain.
Type 2 uses count at byte 8 and descriptors at bytes 12–119 (kind u8, offset u32,
length u32). Bytes 120–123 remain reserved, with CRC at 124–127. Every descriptor
has a positive length and a valid kind/reference domain; the full sum must match
the node's total. Validation checks **all** entries before using one, including
unselected entries. Child length/order, u32 addressing and old publication rules
still apply. Earlier readers reject type 2; this is a private candidate extension,
not a public document format or an automatic import/restart protocol.

`VPLEAF` takes `VPCOUNT` and descriptors in the existing `VCHECK` buffer. It
validates before allocating and returns a verified node under the ordinary
per-node constructor contract. Input is consumed before `VCHECK` becomes the
readback comparison buffer. No additional external input arena is needed.

`VSEEK` descends by subtree length and scans the bounded leaf. It returns the
selected descriptor's adjusted reference and remaining length. `VREPL` requires
that descriptor's logical start, modifies only that slot, recomputes leaf and
ancestor lengths and retains the old leaf count/topology. Other descriptors and
older physical nodes remain unchanged. Whole-path batching works for either
leaf type, including mixed trees. No provisional root escapes before the full
new path passes drain/readback and expected-payload checks.

## Controlled native comparison

`test/native-vpack.mjs` builds the same 320 logical descriptors (65,595 bytes)
in independent machines with the identical binary/RAM, both using whole-path
publication. The single-span tree has 320 leaves; grouping at most 12 consecutive
spans gives 27 packed leaves. The binary parent layout is unchanged. Initial
construction and oracle work are excluded from operation samples.

Thirty-two identical seeded variable-length replacements check every old
physical prefix unchanged, full independent decoded models after each operation,
native route samples and complete start/middle/end/EOF seek checks before/after.
Prior roots are decoded fully and sampled natively after subsequent operations.
The layouts necessarily have different physical trees and cache locality. Kernel
cache capacity is unchanged; lower caches are not independently cold-normalized.
These are deterministic candidate samples, not hardware/statistical latency.

| Median over 32 replacements | One span per leaf | Up to 12 per leaf |
| --- | ---: | ---: |
| Emulated seconds at 4 MHz | 1.632391 | 0.885157 |
| Native cycles | 6,529,563.5 | 3,540,629.5 |
| Node-record reads | 26 | 17 |
| Node-record writes | 9 | 6 |
| Explicit flushes | 1 | 1 |

The median improves about **45.8%** for this controlled index workload. It is
not a complete editor operation or a file-Save latency claim. Earlier 1.564-second
batching and 1.938-second whole-generation samples used different construction/
workload/budget details and cannot be substituted for this paired control.

Actual native filesystem footprints on B (4-KiB allocation blocks):

| Footprint | One span per leaf | Packed leaves |
| --- | ---: | ---: |
| Initial nodes | 639 | 53 |
| Initial logical index bytes | 81,792 | 6,784 |
| Initial allocated bytes | 81,920 | 8,192 |
| Nodes after 32 replacements | 938 | 241 |
| Logical bytes after 32 | 120,064 | 30,848 |
| Allocated bytes after 32 | 122,880 | 32,768 |
| Directory entries after 32 | 4 | 1 |

The final allocated footprint is **73.3% smaller** for the same logical view
and retained history. It still grows: packed updates append 188 nodes/24,064
logical bytes, with no collection policy. Smaller leaves/paths do not eliminate
the need to qualify retention, root registry and compaction.

Current code/state is 2,795 bytes, plus 256 record buffers, 96 path bytes,
1,024 CRC bytes and 256 stack: **4,427 reserved bytes** in either layout. This
adds 425 code/state bytes over the batch slice, including 24 state bytes. The
standalone arenas still overlap reference-engine regions; a combined adapter
requires its own disjoint layout and shared-code accounting.

## Acceptance evidence and limits

Forty-three new checks include the paired workload plus u32 packed boundaries
across 64/128 KiB, mixed leaf types, every one of the twelve replacement slots,
invalid counts/zero lengths/kinds/reference overflow/summed-length overflow,
checksum-valid malformed count/total/unselected-descriptor data, and packed
write/valid-but-unexpected-readback failures. Invalid input refuses before
allocation. Uncertainty keeps the accepted root and freezes mutation. The
100 existing per-node/batch candidate checks also pass, including selected
physical data-sector cuts; the eight-file static manifest passes.

Exact source/runner/shared-fixture/ROM hashes and measurements are retained in
`evidence/vpack.json`; regressions are `vindex-pack-ref.json` and
`vbatch-pack-ref.json`. Existing editor-engine source did not change and stays on
its separate qualification baseline. These native checks and host decoders are
not independent human review or arbitrary directory/controller/hardware power-
loss acceptance. Mapping references are not actual native text materialization.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vpack.mjs
```

## Next work

Add span-count changes, descriptor splitting/coalescing, leaf overflow/underflow,
parent joining/balancing and general range deletion with a byte/span oracle.
Compare higher parent fanout/sector alignment only where measured benefits earn
additional complexity. Then integrate byte backing and perform equivalent
complete-operation equal-RAM comparisons with the existing index. No production
choice follows from this isolated packed comparison alone.

Persistent root/undo registry, compaction, creation/media ownership, qualified
source Save/recovery integration, required-console UI, hardware, independent
review and controlled distribution remain open. User files remain ordinary text
and existing TED remains unchanged.
