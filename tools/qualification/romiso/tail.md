# Captures, failure and final review

The fixed namespace is /workspace/scratch/r814iso1 with extensions alc, pre,
obs, out, err, met, wrk, hst, cls, tgz and idx. All eleven must be fresh before
preflight. No overwrite, cleanup, renamed substitute or fabricated missing file
is permitted. A failure retains its actual partial outputs and original reason.

The private0700 worker root contains156 private0700 leaf directories l000001
through l000156. Each has four0600 files: stdout out.dat and stderr err.dat,
4,194,304 bytes each; guard.dat65,536; phase.dat262,144. Root wait.dat and
audit.dat each allow2,097,152 bytes; result.dat262,144. A complete tree is627
regular files and157 directories, with1,364,197,376 bytes of payload envelope.

Outside the worker tree, measured0600 files have these caps: alc16,384;
pre32,768; obs2,097,152; out and err4,194,304 each; met65,536; hst8,388,608;
cls262,144. They add19,251,200 bytes. Total measured envelope is635 files and
1,383,448,576 bytes. Source snapshots and offline archives are separate costs.
These are finite retention limits, not an RSS estimate or expected output size.

The owner holds at most the current pair of observations, streams the aggregate
and full captures, closes/fsyncs owned descriptors independently and records
durability errors without discarding the original failure. It hashes every
existing worker file to stable EOF, writes the626-row nonrecursive audit and
fsyncs directories. The audit excludes itself, but its identity is retained in
the receipt. Full canonical predicates, permissions, guard/argv/environment,
aggregate and providers are checked by the owner before its final SELF sample.

After known actual terminal, ops/run.js immediately invokes ops/close.py with
no model turn between them. The closer uses the fixed namespace even when the
offer is missing or damaged. It never parses an unauthenticated replacement.
It audits present partial files, records absences/errors, fsyncs directories and
retains full captured history within its8 MiB cap. Unknown terminal remains held;
a capture witness cannot manufacture process ending or logical release.

The closer independently checks the normal wait ledger, complete audit/source
joins and streamed sole outer summary. It requires the actual captured final
preflight summary, source/root identities and all three durable record joins;
earlier persisted SELF is insufficient. Missing proof leaves whole price null.
Sequential closure SELF+reserve is reported separately. The normal whole price
is the maximum of the valid owner price and actual final sequential prices.

Normal inline history is at most65,536 UTF-8 bytes. For known-terminal overflow,
the caller supplies a distinct failure-only reference and retains the complete
original response objects in romisoAutomaticActual. That reference names its
projection provenance and cannot earn normal credit. Full original history must
be retained afterwards with truthful after-measured-closure provenance. A cap
excess is retained failure, never permission to truncate original responses.

The closure witness and final summaries always keep acceptance, logical release
and native qualification false. The caller's final Date bookend follows actual
closure return. The closer's final BOOTTIME and price checks include its tail.
A provisional owner marker or receipt cannot override nonzero actual exit,
late return, unknown status, missing capture, unproved price or failed closure.
Root must read complete actual evidence and obtain independent review before
accepting an ending or releasing the logical slot. No automatic successor runs.

## Offline retention after measured closure

Create tgz and idx only afterwards, without modifying any measured file. Retain
every actual partial file, full original tool responses, the exact nine-source
snapshot, canonical cases, all eighteen protected originals, all ten complete
saved failed-native oracle DATA payloads, embedded runtime manifest and complete
source/provider identity index. The ten saved inputs total 17,045,564 bytes.
Use the offer's exact oracles/probe and oracles/final member names and hashes.
Their regular tar headers/padding alone add 17,053,696 bytes; that is only an
incremental cost, not the full framing/fit proof. Runtime binaries may stay
hash-bound providers; copying the entire runtime is not implied. Record the
original absolute path, archive member name, byte count, mode and full SHA-256
for each retained member, and distinguish later metadata from measured files.

Use an exclusive, nofollow archive destination. Stream stable regular files to
EOF; reject links, extra names, changed identities, duplicate archive members
or incomplete writes. Fsync archive, index and their parent; rehash both complete
files. The uncompressed tar stream cap is1,610,612,736 bytes, gzip1,611,661,312
and full index2,097,152. These include source snapshots and archive framing.
Any overflow or missing member remains an explicit retention failure. An archive
cannot replace a failed measured ending with successful qualification. The exact
offline Root recipe still needs review before use; this is its bounded contract.
