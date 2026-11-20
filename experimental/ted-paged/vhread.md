# Explicit retained backing-reader scopes

`vhread.asm` adds an optional bounded lifetime for read-only source/insertion
FCBs in the separate byte-backed diagnostic. It does not keep index FCBs open,
change ordinary text files or implement append/Save. Outside a scope, the
existing per-read open/read/close contract remains the reference. `VHPOL=0`
(default) also chooses per-read behavior inside a scope; `VHPOL=1` selects
retained readers. All policies/cache modes use the same binary and RAM.

## Begin, read and checked completion

`VHBEGIN` runs the ready/context guard, refuses nesting or invalid policy and
captures policy, metadata user, source drive and work drive. Private FCB names
remain the fixed diagnostics `SOURCE.TXT`/`INSERT.TXT`. It requires the existing
source/work FCB drive identities and opens nothing until a miss actually needs
that file. Changing `VHPOL` afterward cannot change the active policy.

With retained policy, a successful open is reused for subsequent random records.
CP/M may still perform implicit extent transitions; this does not eliminate all
internal directory/close work. Span and one-record caches remain independently
selected by `VTMODE`. Every read/cache hit still checks public busy/context,
logical bounds, mode and the captured scope context. Backings remain immutable;
root selection/metadata edits do not alter these files, and existing cache root
keys still apply. This is nonreentrant diagnostic use, not concurrent ownership.

**Chunks inside a retained scope are provisional until `VHEND` succeeds.** A
successful `VTREAD` means that chunk was obtained, not that the entire scoped
read completed. The caller must retain any prior read error and check final
cleanup; a later successful cleanup does not retroactively repair a failed read.
Outside retained policy, each chunk still waits for its own close before output.

A returned retained open/read failure poisons the scope and invalidates the
backing cache. Further reads, including cache hits, fail before random I/O until
cleanup succeeds. The failed chunk exposes zero bytes and leaves prior output
unchanged; earlier delivered provisional chunks cannot be withdrawn. Root and
document state are never published by these functions.

`VHEND` drops caches and drains captured files in their captured drive/user
context, restoring the caller's actual observed user afterward. It can clean up
a poisoned scope or a scope whose caller has switched drive/user. It refuses
while metadata ownership/batching is busy. With no pending FCBs, repeated end is
an I/O-free success. It does not invalidate the metadata workspace or make an
outside source/media modification safe.

An uncertain FCB is **never blindly closed**. A failed open may leave zero or
partial allocation/record fields; closing them could publish an incorrect FCB.
Cleanup instead reopens the canonical existing file in the captured context
before closing. If reopen or close fails, its pending flag remains uncertain,
the scope stays poisoned and cleanup returns failure. It still attempts the
other owned file. Retry can finish the remaining cleanup without using a
same-named foreign user's file. This is selected returned-error qualification,
not arbitrary media/owner discovery, directory corruption or restart recovery.

## Budget and measurement

Code/state is **8,848 bytes**, 416 more than the cache slice. Unchanged external
node/path/structural/CRC/text/stack reservations total 2,261 bytes:
**11,109 reserved bytes** in the sparse diagnostic. FCBs/state are included in
code/state; no new data buffer or document-sized RAM structure is allocated.
There is no integrated editor/Save layout or new worst-case stack proof.

The native suite repeats the same 32 mixed edits at 64/128/256 KiB, then reads
one accepted root under span-only and combined caches, each with per-read and
retained policies. It drops caches before each profile and compares every actual
native byte with an independent flat buffer model. Exact node-file bytes and
root/length stay unchanged; source/insertion physical sentinels run after every
call. Timings include `VHBEGIN`, all reads and final `VHEND`, including canonical
reopens/closes. Opening length scans, edit preparation and host oracle work are
excluded. Lower ROM caches are warmed, not independently cold-normalized; these
are single functional passes at 4 MHz, not hardware latency distributions.

Selected open/read failures poison reads; selected final reopen/close failures
withhold completed-scope success and retry. Same-named foreign files under user
7 must remain byte-identical while cleanup restores user 7, including a failed
cleanup/retry. Nested begin, captured policy, invalid policy, busy cleanup and
idempotent end are checked. Earlier cache/byte/guard suites rerun against the
larger binary; their historical reports remain unchanged. Fixture initialization
is serialized before parallel native loops to avoid shared build-service output
races; the native scripts/bytes are unchanged by that orchestration.

## Results and exact evidence

The scoped reader suite passes **22** cases, the metadata/context interleaving
suite **5**, and the native section profiler **2**. The previous **82** byte,
cache and guard cases rerun on this exact larger binary: **111 reported cases**.
Reports in Thorium's `experimental/ted-paged/evidence/` are `vhread.json`,
`vhguard.json`, `vhprofile.json`, `vtext-held-ref.json`,
`vtext-guard-held-ref.json`, `vtcache-held-ref.json` and
`vtcache-local-held-ref.json`. They pin source, runner, fixture, ROM and binary
identities. Binary SHA-256 is
`63aa112a22937e8456a0b9bb6cdcc89ff3ca68a1aedb14856539146135e024a8`.

| Source before 32 edits | Span/per-read | Span/retained | Both/per-read | Both/retained |
| --- | ---: | ---: | ---: | ---: |
| 64 KiB | 29.465885 | 23.548140 | 29.553418 | 23.648918 |
| 128 KiB | 49.185599 | 33.957070 | 48.888512 | 34.087438 |
| 256 KiB | 96.701359 | 55.515296 | 96.513926 | 55.775574 |

Seconds at 4 MHz for complete native reads **including begin/final cleanup**.
Final lengths are 65,275 / 130,915 / 262,211. With span-only reads at 256 KiB,
explicit backing opens/closes drop from 2,101 each to four opens/two closes:
two initial opens and two canonical cleanup reopens/closes. Index reads stay
361 and backing random reads 2,101. Internal ROM extent transitions remain in
cycle totals, not in these explicit-call counts. Span-only improvement is about
20.1% / 31.0% / 42.6%; combined caching is slightly slower than span-only with
retained readers in these bulk workloads. **Bulk reading remains unqualified
and too slow for adoption**; no Save or hardware speed conclusion follows.

The profiler observes guest entry/return cycles without changing guest bytes.
Its `VTFIND` and `VHLOAD` sections are nonoverlapping, inclusive of their child
routines; remaining read cycles contain guards/bounds/copy/call overhead.

| Source | Span lookup section | Backing-load section | Other read body |
| --- | ---: | ---: | ---: |
| 64 KiB | 12.019946 | 10.516126 | 0.894868 |
| 256 KiB | 13.787020 | 37.909662 | 3.382849 |

Seconds at 4 MHz; begin/end are separate in the profiler report. At 256 KiB,
backing-load handling accounts for **68.8%** of read-body cycles, span lookup
**25.0%**, other work **6.1%**. This does not isolate raw controller latency or
pure transfer time from all BDOS/FCB work. Warm-state differences mean profiler
samples are not substituted for the same-root paired comparison above.

Advance owned private append and materialized edit correctness next. Keep
sequential leaf traversal and backing/transfer-path comparisons on the efficiency
work list, measured with the complete working-window path rather than repeatedly
optimizing only full-document diagnostics. Existing buffered typing already has
a zero-BDOS native reference; these whole reads are not a per-keystroke design.

## Remaining work

Retaining backing FCBs is optional and not adopted from a percentage alone.
Measure native sequential span/leaf traversal and residual index/record costs
before calling bulk reads practical; opening scans remain a separate bottleneck.
Complete lifecycle must also address external identity changes and cleanup
uncertainty across resets, beyond these selected returned errors.

Owned private append and admission, checked byte writes and SUB rejection,
thousands of materialized mixed edits/undo snapshots, reclamation and integrated
before-image/journal Save remain open. Required-console UI, practical/hardware
measurements, independent review and controlled distribution remain open.
Existing TED, public bundles and production pins stay unchanged.
