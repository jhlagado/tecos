# Bounded native compiler symbols

`src/compiler/symbols.asm` stores the approved eight-byte compiler record shape in a
caller-owned arena: canonical name bytes0..1,kind2,namespace flags3,runtime
address/offset4..5 and auxiliary6..7. All four key bytes, including the entire
namespace-flags byte, are immutable. Mutable binding/status information belongs
in payload fields; mutating a key in place would invalidate search order.
NAMEKEY supplies the name/kind; callers choose scalar/array/FN namespace and
apply reserved-identity policy. The table does not parse BASIC or allocate
runtime scalar/array/string objects.

SINIT receives an owned disjoint [HL,DE) interval, at least0100h and ordered.
Empty intervals and unused partial-record tails are valid. It discards old rows
without zeroing memory. SLOOKUP and SENTER receive eight readable packet bytes
at HL, outside private workspace/CPU stack. The source may overlap live rows
or caller-owned free space. Copying all eight bytes before search and moves
preserves a packet even when insertion overwrites its original location.

SLOOKUP returns A0/carry clear with matching row HL, A1/carry set with insertion
cursor HL, or A3/set for invalid private bounds/state. A missing cursor may equal
the exclusive limit and is not a live readable row. SENTER returns A0/clear for
an existing key without changing its payload, A1/clear for a newly copied row,
A2/set when eight complete bytes do not fit, or A3/set for invalid state. Whole
reservation precedes writes, failed insertion preserves live rows/end, and a
zero-byte overlapping shift never executes LDDR. Main registers change; IX/IY
and alternate registers/flags survive. Calls use a bounded CPU stack.

Rows stay sorted by unsigned key bytes. Binary lower-bound search uses an
aligned half-distance from low to high, then adds low; it never averages two
potentially overflowing addresses. Insertion shifts complete records upward.
A returned row pointer expires at the next structural insertion. The compiler
must relook up keys during inventory and bind after inventory is frozen; a
pointer into this moving compiler table is not a generated-program address.
This mechanism does not introduce PRL relocation or unknown-symbol fixup lists.

Private storage is20bytes:6durable bound bytes (three words) and14search/packet scratch.
The helper is nonreentrant. The caller owns the supplied interval, preserves
private state/key invariants and keeps other live compiler objects disjoint.
Bounds checks reject uninitialized, inverted or partial live extents; they do
not authenticate arbitrary externally corrupted table contents.

Native measurement is288instruction bytes plus20state/scratch,308total.
Every symbol still costs8arena bytes; no hash buckets or per-record index are
added. At2048records the measured search uses at most12row probes, while a
linear search may inspect2048. The measured maximum operation in that fixture
is4356Tstates for ascending insertion/search in that fixture. Insertion
still moves O(N)bytes; this is not a global insertion-time bound.
This comparison counts probes, not a separately implemented
linear routine's speed or code size. There is no fixed table-capacity policy:
capacity is floor((limit-base)/8), and the current helper chooses no placement
or compiler-wide minimum guarantee.

Root fixtures cover partial/exact capacities, descending insertion, unchanged
duplicate payloads,2048records, seeded insert/query sequences, invalid init/state,
unaligned high addresses at the actual TPA edge, source-row aliases and packets
straddling live payload/free bytes through an overlapping move. The host model
checks every resulting record; native watches enforce owned writes, index reads
within live rows, legal packet reads during SCOPY, register banks, stack balance
and canaries. Synthetic identity keys do not override keyword legality.

The component is unlinked. BAZC remains6632logical/6784file bytes and HELLO
418logical/512file. Integrating the table with line-table lifetimes, scalar-cell
binding and expression lowering remains implementation work; component tests
are not formal native BASIC corpus qualification.

```sh
node tools/qualify-symbols.mjs TECOS_ROOT PACKET_OUTPUT REPORT.json
```
