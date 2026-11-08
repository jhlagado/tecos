# Normal actor and final-tail argument

Source reasoning only. The original judge01 failed price and complete outputs
remain unchanged. This packet has no runtime result or predicted price.

Normal execution has five roles: outer Python, GNU timeout, shared guard Node,
one pure judge Node and one synchronous ps/sysctl query. The judge imports only
Node builtins, its comparator and the local byte-exact original pure module with
one JSON input. No compiler, machine, child API, pool or wrapper is added.
The guard's existing synchronous query path permits one concurrent query.

The shared guard's heap64 sets the child judge's NODE_OPTIONS old-space ceiling.
It does not cap RSS, Buffer backing stores, young space, runtime/native storage
or the guard Node's own heap. It can increase GC pressure or cause OOM. The
same600MiB sampled threshold and whole resource test still govern the trial.

In a fully normal Linux wait chain, the exact direct timeout wait4 maximum T
bounds timeout, guard, judge and query individually. O is outer SELF measured
after all source/runtime/output/capture parsing and streaming hashes. Require:

    O + 4*T + 8*1024*1024 <= 600*1024*1024

The first O=14344192/T=164589568 produced 681091072 bytes and failed. If O were
unchanged, T would need to be at most 151603200 bytes. The successor must use its
own actual O/T. This arithmetic is neither simultaneous observed RSS nor a
heap64 guarantee. No inherited global CHILDREN maximum is subtracted.

The exact normal ending requires one direct raw0 wait, actual ECHILD, a bounded
pre-reap zombie identity, empty zombie argv, no adopted/lost status/signals/holds
and normal guard/judge completion. Exceptions and unknown live ownership remain
held under the sole waiter and cannot earn normal resource credit.

All judge allocations, reference parses, 323 mutations, durable outputs and final
Node shutdown are inside the actually waited T. The runner retains only frozen
references, one current mutated input and small result/inventory metadata.
Transient clones, canonical JSON, decoded byte buffers and serialized writes
create allocation pressure. No GC trace or heap/RSS component measurement
establishes how much of the first peak each component caused.

The outer streams all 653 declared output files in 128 KiB blocks and verifies
complete names, modes, sizes and hashes. Manifest/result/journal bounds remain
256/128/128 KiB, per-input 512 KiB and per-reading 16 KiB. All provider/source tree,
link/absence, capture, guard and output parsing/hashing finishes before O.

After O only scalar price arithmetic, one bounded wait/identity/rusage and small
authority/runtime/output/argv/hash projections are serialized. The compact
record must fit 64 KiB, be exclusively written and fsynced, then receive its fixed
post-fsync summary and clock check. The unchanged 8 MiB reserve covers this normal
bounded serialization/buffer/I/O tail. It is not a bound on arbitrary kernel,
allocator or failure behaviour. No large tree walk, import or output read occurs
in this tail.

The 105-second judge check,112+1 timeout and118-second outer alarm do not prove
physical asynchronous cutoff or the full external120-second interval. Retain
original pre-start host admission, exact invocation and every tool response,
through actual terminal and capture closure. A late signal, held tail or outer70
wins over an earlier normal-looking receipt. No automatic retry or release
follows from a complete output tree.
