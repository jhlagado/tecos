# Historical source normalisation

This note describes the earlier loader. Commit `c10655d` removed
normalisation. BASEC reads lines in the order supplied and requires
increasing BASIC line numbers. See the [guide](guide.md).

The BZ-14 loading policy treats source text as successive numbered line
insertions, replacements and deletions, then compiles the final logical program
in numeric order. BAZC.COM performed this phase before its three compiler
scans. Statement syntax remains for the compiler, so a deleted/replaced line's
unsupported statement does not become an unconditional error.

The former `normal.asm` implemented the bounded sorted index. Each retained entry has
line u16, raw-source record u24, byte offset u8 and physical length u16, in that
order. The arena extends from the compiler logical end to the actual TPA ceiling
read at0006h. Each new line requires eight bytes; replacements and deletion work
in a full arena. Missing-line deletion succeeds without changing entries.
Refusals preserve the entire arena and end pointer. Initialization must succeed;
callers preserve table/pointer invariants and validate the opaque locator fields.
The index is released before compiler semantic allocations are needed.

`src/compiler/editor.asm` parses editor headers without interpreting statements. Historical
source and pinned historical-derived probes confirm spaces joining digits:
`1 0 PRINT "X"` is line10. The approved ASCII profile additionally treats TAB
as space outside strings, including numeric headers; this is a deliberate
difference from historical TAB behavior.
Blank space-only fragments have no edit effect; a numbered empty body deletes.
Names, quoted bytes and statement bodies stay unchanged by header recognition.

The former `normio.asm` captured each physical line's locator while streaming raw input.
It visits the retained index in numeric order and creates an owned canonical
source temporary on the source drive. CP/M random-read33 handles the locator's
full u24 record field. A255-byte line beginning at offset127 spans three distinct
records. Each requested chunk is read twice and compared before canonical output;
there are at most six random-read calls per retained line. This doubles the
normalization random-read traffic relative to the original single-read model,
not total compiler I/O. It requires only three extra scratch bytes, without
per-line digest allocations or another raw snapshot file.

Paired reads detect a one-off read/DMA corruption; they do not authenticate data
or promise an atomic snapshot under concurrent editing or matching paired faults.
The complete raw logical source is also re-read and checked against its original
CRC16 and full consumed-byte count before the canonical close is accepted.
CRC16 is a finite change detector. It cannot establish collision-proof identity.
The checked32-bit counter refuses the range beyond a u24 record plus seven-bit
offset instead of wrapping at the previous64KiB boundary. Bytes after textEOF1Ah
are outside the logical source, as with the existing text reader.

Only a successfully closed canonical temporary replaces SRCFCB. Its name and
ownership are retained separately from the generated output temporary. Before
publishing the final COM, the compiler closes its source and erases this run's
canonical file; erase failure prevents success and reports owned recovery names.
Failure paths close open handles and name any owned canonical/output temporary.
Existing unrelated files remain protected. All three compiler scans still verify
canonical content/layout before the output's final rename.

The lookup is linear and suffix movement is bounded in place. Search cost is
proportional to retained lines; reverse insertion copies a triangular suffix
sum. This follows the raw-M/peak-N model without inventing an edit-stream time
limit. Resource accounts distinguish compiler residency, normalization index
peak and later semantic tables rather than summing disjoint lifetimes.

Native qualification covers standalone index/header components and integrated
Baza compilation/fresh execution. Component tests use host-supplied records with
native Z80 arithmetic/moves; integrated tests use real source files and native
BAZC.COM. They are reported separately. Full parser, runtime and numerical
capacity-gate closure remain open.

```sh
node tools/qualify-normal-index.mjs TECOS_ROOT PACKET_OUTPUT INDEX_REPORT.json
node tools/qualify-editor-line.mjs TECOS_ROOT PACKET_OUTPUT HEADER_REPORT.json
node tools/qualify-native-slice.mjs TECOS_ROOT PACKET_OUTPUT BAZC.COM BUILD.json CORE.json core
node tools/qualify-native-slice.mjs TECOS_ROOT PACKET_OUTPUT BAZC.COM BUILD.json NORMAL.json normalization
```

Use the bounded resource adapter for each integration group. Groups keep one
heavy job at a time within the existing640MiB/60-second host envelope; they do
not omit cases from the combined result or establish target performance limits.
