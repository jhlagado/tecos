# Bounded read acceleration for fixed text backings

This records `6dcd7e7`. [Optional retained-reader scopes](vhread.md) now compare
per-read and retained FCB lifetimes; outside a scope the reference stays closed
between chunks. Retained chunks require a successful final `VHEND`.

The separate byte-backed candidate now offers `VTMODE` bits 1 (span finger) and
2 (one backing record). Modes 0/1/2/3 share exactly the same binary and reserved
RAM. Mode zero remains the uncached reference/default. This remains a diagnostic
over immutable source/insertion files, not a complete editor, append writer or
qualified Save path. [The earlier text-backing contract](vtext.md) still applies.

## Span and record identities

The span finger retains one natively checked span, its logical starting position
and immutable root ID. A hit requires the same root and a position within that
span's retained range. It adjusts the backing offset/available length with
32-bit arithmetic instead of repeating the tree lookup. Backward positions before
the retained start and positions at/after its end miss. Root IDs are not reused
within this session; accepted edits and selecting different retained roots
therefore cannot reuse a span from the wrong document. The cache publishes only
after the usual backing-bounds check. A failed backing read may retain the checked
span but cannot certify backing bytes. Internal path/node scratch is not an
additional output contract of a `VTREAD` cache hit.

The record cache reuses the existing 128-byte `VTBUF`; it adds no data buffer.
Its tag is the aligned 32-bit backing byte offset plus the private backing FCB
identity. Equal offsets in the source and insertion files cannot alias. On a
miss it invalidates the old tag **before** open/read/close, and publishes only
when all three succeed. Failure returns `VTN=0`, leaves `VTOUT` unchanged and
forces a later retry to read actual backing again. Disabling record caching
also invalidates before using `VTBUF`, so changing modes cannot expose an old tag
with overwritten data. There are no retained/open FCBs between calls in this
slice.

All reads still run the public context/ready/owner guard, size validation and
logical EOF/range checks before either hit. Cache hits do not authorize reads
in a different drive/user context or during an owned metadata operation.
`VTDROP` explicitly clears both validity flags without I/O; opening drops caches
before scanning. It does not revalidate source identity, clear an error or make
external modifications safe. No file/media/backing mutation is supported during
this diagnostic session. Existing raw diagnostic constructors remain trusted.

## Budget and comparison method

Code/state is **8,432 bytes**, 299 more than the prior byte reader. Existing
external reservations remain 256 node-buffer bytes, 96 path bytes, 117 structural
bytes, 1,024 CRC-table bytes, 256 text-buffer bytes and 512 stack bytes:
**10,693 reserved bytes**. Cache descriptors are included in the binary, and
`VTBUF` is counted once. All four strategies use this identical declaration;
there is no document-sized RAM table, integrated editor/Save layout or new
worst-case stack/headroom claim.

The large comparison repeats the previous 32 mixed edits at each of 64/128/256
KiB, then reads the same accepted root completely under modes 0/1/2/3. It drops
both caches before each profile, preserves exact node-file bytes and checks all
native output bytes against the same independent flat byte-buffer model. The
source/insertion physical-byte sentinels run after each native call. Native read
samples include index/backing I/O and guard costs, but exclude opening scans,
edit setup and host oracle work. Lower ROM caches are warmed, not independently
cold-normalized; this is one controlled functional pass per profile, not a
multi-run latency distribution or physical-card measurement.

A separate 4-KiB test repeats 256 local forward/backward one-byte reads and 256
scattered reads under the same four modes, again dropping caches before each
profile and checking every byte. It counts index/backing random reads and
opens/closes separately. Selected failure tests force actual cache misses,
withhold output before/after returned open/read/close errors and require retry
to read the backing. Guard/mode/root/backward/file-alias checks accompany the
bulk byte oracle. The previous 23 byte-backing and 27 guard cases are rerun with
new exact source/fixture/binary identities; their historical reports are retained.

## Recorded results

**32 new cases** pass (30 cache/byte/context/failure cases and two paired local
workloads), plus **50** byte/guard regressions: **82 reported cases** total.
Reports are `vtcache.json`, `vtcache-local.json`, `vtext-cache-ref.json` and
`vtext-guard-cache-ref.json` in Thorium's `experimental/ted-paged/evidence/`.
Each pins source/runner/fixture/ROM identities. Binary SHA-256 is
`6cbdebc54e410c3359c94466ccc2a6c998a4d98cddb17594b059e8e69e329fb8`.

| Source before 32 edits | Uncached | Span | Record | Both |
| --- | ---: | ---: | ---: | ---: |
| 64 KiB | 97.131341 | 29.536157 | 97.789754 | 29.484870 |
| 128 KiB | 173.552111 | 48.801584 | 174.254993 | 48.850935 |
| 256 KiB | 357.815127 | 96.461102 | 359.114530 | 96.467895 |

Seconds at 4 MHz, for complete native byte reads. Final logical lengths remain
65,275 / 130,915 / 262,211. At 256 KiB the span finger reduces index reads
13,630→361 and explicit open/close pairs 15,731→2,462; backing reads stay 2,101.
The one-record cache saves only one additional backing read there and slightly
increases runtime. Span reuse improves bulk times here by about 70–73%, but
these are single samples, not repeated-run medians; **bulk latency remains
unsuitable for adoption**. The same-root comparison, not historical timings
from a different setup/binary, is the basis for those percentages.

| 256 one-byte reads | Uncached | Span | Record | Both |
| --- | ---: | ---: | ---: | ---: |
| local forward/backward | 6.304837 | 2.585857 | 3.964703 | 0.405809 |
| scattered | 6.318300 | 2.611108 | 6.357915 | 2.650723 |

For the local pattern, combined caching reduces both index/backing reads
256→1 and open/close pairs 512→2, improving time about **93.6%**. Scattered reads
have no backing-record hits: the record-only mode is slightly slower, and adding
it to the finger also costs time. The cache's benefit is workload-specific;
these read timings do not establish actual interactive typing/Save latency.
Underlying physical controller traffic and opening scan time remain unmeasured
by these samples.

## Qualification limits and next comparison

These caches trust the same immutable-known-handle and no-external-change
contract as the candidate. They do not authenticate raw backing reads or detect
same-length outside replacement. They may retain earlier bytes after such an
unsupported change. Save must still acquire and freshly verify a source baseline;
cache invalidation alone cannot replace that requirement. Raw metadata mutation,
medium swaps, reset/restart and source-after-image safety are unqualified here.

Measure complete sequential iteration/retained readers against the remaining
open/close and record-transfer cost at the same RAM budget. Do not claim practical
bulk reading from a large percentage improvement alone. Private append ownership,
SUB rejection/write/readback/admission, thousands of materialized mixed edits,
undo-aware reclamation and integration with the mature source-before-image/
journal engine still precede a complete editor. Source Save/recovery, required
consoles, hardware, independent review and controlled distribution remain open.
Existing TED stays unchanged; no public pin or promotion is included.
