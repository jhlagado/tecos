# Same-writer provisional reads: pinned-ROM characterization

This records the `f2987d6` reference/capability slice. Later optional
[checked bounded staging](vchunk.md) implements owned range chunks; the
per-node reference and the legacy characterization remain available.

`test/native-vstaged.mjs` passes **32 capability checks** without changing the
candidate runtime. It uses trusted private diagnostic entries to stage nodes
under the existing batch writer and reads them through BDOS random-read using
the **same writer FCB**, while the file remains open and before an explicit
close/flush. This is a prerequisite experiment for faster structural edits,
not a new checked provisional-read API or editor batching implementation.

The pinned ROM cannot read the first new record beyond the unclosed extent's
EOF through a freshly opened separate reader. The same writer FCB reads that
record exactly. The probe stages 260 nodes with zero explicit flushes and checks
selected records around 128-byte/512-byte/4-KiB and 128/256-record extent
boundaries. It revisits earlier records in reverse order, forcing extent
switches while the writer remains open. Host comparisons require exact 128-byte
payloads for each selected read; this host oracle is not a native runtime
expected-payload table and does not count as native reserved memory.

The existing final `VBFIN` closes/flushes once, reads every one of the 260 new
records natively and checks their individual CRCs plus the expected aggregate
of first-124-byte payloads. Accepted root and old physical prefix remain
unchanged; no result is selected or published. Two selected writer-read errors,
before/after effects, are explicitly aborted with the existing native
`VBABORT`, preserving the old root and freezing mutation. The negative
separate-reader observation is deliberately handled/reset by the trusted
probe, not concealed as a successful runtime operation.

No source/ASM/API was modified for this experiment. Existing public constructors
still reject active batches, and new range/coalescing edits still use per-node
barriers. The report is `evidence/vstaged.json`, sharing the current native
binary, source, fixture and ROM identities. It demonstrates a capability on
this pinned emulator/ROM, not arbitrary media/controller/directory/reset,
physical-hardware or independent-review qualification.

Before implementing an operation-wide or chunked mode, require a checked native
provisional read that matches expected node payload identity before using any
metadata. A self-consistent node CRC is insufficient for unexpected payloads.
Use bounded expected-CRC state or another explicitly budgeted method; retain
final barriers, payload comparison, old-root publication discipline and failure
freezing. Public reentrancy/busy guards need to remain effective even if trusted
internal constructors can run inside the owner batch.

Characterize record/extent rollover and selected failures in that actual new
path, then compare identical complete range workloads and retained allocations
at equal total RAM. Do not infer a speedup from this capability probe alone.
Real byte backing, compaction/ownership, Save/recovery integration, required
consoles, hardware/review and distribution gates remain open.
