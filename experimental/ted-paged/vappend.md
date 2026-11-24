# Owned byte appends for the localized candidate

The separate `vaprobe.asm` diagnostic extends the frozen text/index probe with
`vappend.asm`. New RAM text can now become a verified private log span and then
an accepted range edit. Source files remain ordinary text and unchanged. There
is no Save, reset import, automatic cleanup/reuse or production adoption here.

## Startup and identity boundary

`VAOPEN` requires initialized metadata, an empty root/length, unopened text
backing and no retained-reader scope. It captures metadata work drive/user,
scans only `A:SOURCE.TXT` to first SUB/physical EOF, and creates `VLOG.VXP` on
the explicit work drive in that user area. It refuses an existing private name;
it never imports, overwrites or deletes that file. The captured source backing
and newly created private log replace the read-only insertion-file diagnostic
before any document references exist. Select a source root from `VTLENA` only
after startup succeeds. An empty logical source may start from root zero.

The missing-file probe distinguishes ordinary absence from the ROM's error
status before attempting creation. Once creation is attempted, uncertainty
leaves private state frozen and text backing unready. Ready publishes only after
successful create/close/flush. No later retry silently claims an uncertain file;
a new session/reset also refuses any existing name. This is conservative fixed-
name ownership in one nonreentrant session, not durable session identification
or recovery. Source identity/content verification remains a separate open gate.

## Edit and publication contract

`VAEDIT` takes `VPOS`, `VECUT`, `VACOUNT=0..1024`, and bytes in `VAPUT`. Zero
bytes perform deletion/no-op through the existing range engine. It validates
geometry, length, metadata root length/configuration and conservative node-ID
admission before private writes. Inserted SUB is rejected before file I/O;
NUL, high-bit bytes and line terminators are preserved. The caller's entire
provided input remains unchanged on success/failure.

New text appends at 128-byte record boundaries; partial last records are SUB-
padded in a separate record buffer. Padding is private and is not referenced as
logical text. New writes never target an earlier private record. Record alignment does not
isolate 512-byte SD sectors: old/new records can share a physical sector, so
selected returned-error prefix checks do not qualify arbitrary torn writes.
The random-record domain is limited to 65,536 records/8 MiB by this ROM; an
append beyond that boundary rejects before writes. Document positions retain
the candidate's separate unsigned 32-bit, less-than-16-MiB contract.

The attempted aligned range is reserved before I/O. The writer opens, writes
all records, closes and flushes. It then reopens and compares **every byte of
every record**, including padding, against the original input plus expected SUB
padding. It closes that verifier before advancing the certified backing ceiling
or constructing a new document span. The metadata engine publishes its root
only after its own checked barriers. Public append-candidate busy state lasts
through metadata publication and return; `VAREAD`, `VABEGIN`, `VAEND` and another
`VAEDIT` refuse while an operation owns that state. Raw lower-level diagnostics
remain trusted internal entries, not additional promoted APIs.

`VAREAD` follows the existing bounded native text API. `VABEGIN`/`VAEND` bracket
optional retained readers and retain their checked-completion contract. Appending
is refused while such a scope is active. A private I/O error or byte mismatch
freezes further append mutation, releases busy state and keeps the accepted
root/length/position and old certified ceiling. Previously accepted source/log
bytes remain readable. An attempted offset is never reused after uncertainty.
An uncertain FCB is not blindly closed or deleted; full cleanup is future work.

If append certification succeeds but metadata construction fails, certified
orphan records can remain. They do not become a public document. This candidate
does not reclaim old roots, orphans or padding, and does not offer retry/undo
ownership across reset. Runtime full-disk/directory errors are handled; complete
space/directory reservation and persistent ownership remain W05/W09 work.

## Budget and scope of verification

Code/state is **9,898 bytes**, 1,050 beyond the prior reader. External reservations
are 256 node-buffer bytes, 96 path bytes, 117 structural bytes, 1,024 CRC-table
bytes, 256 text-buffer bytes, 1,024 append-input bytes, 128 append-record bytes
and 512 stack bytes: **13,311 reserved bytes**. Input is `4400H..47FFH`, record
scratch `4800H..487FH`, disjoint from prior sparse text/node/path/CRC/stack arenas.
There is no document-sized RAM allocation, integrated editor/Save layout or new
worst-case stack proof. Small insertions still consume at least one private
record; buffered-window spilling must coalesce input rather than write per key.

The exact first **8,848 binary bytes** retain SHA-256
`63aa112a22937e8456a0b9bb6cdcc89ff3ca68a1aedb14856539146135e024a8`, and all 19
baseline source hashes are unchanged. Historical reader/metadata reports are
therefore preserved, not relabelled as reruns against the larger append binary.
The new fixture retains both source and unused insertion-file physical sentinels
and checks private prefixes explicitly. Its fault helper can corrupt private
readback bytes rather than the metadata buffer. Fixture startup is serialized
before parallel native workloads to avoid shared build-service output races.

The mixed workload performs 64 edits at each of 64/128/256 KiB, comparing new
native payload reads, probes after every edit and full native initial/final
streams against independent flat byte buffers. It checks exact private prefixes,
record padding and retained roots. Separate 1,024-operation end-growth/removal
histories at each size materialize every new payload, preserve old log prefixes,
read selected retained payload roots, and fully compare the source initially
and at the end. These structured histories are not thousands of arbitrary
interior edits. Deletion may reconstruct an equivalent root; identity reuse is
not required or assumed.

Selected errors cover private open/write/close/flush/readback and a later index
write. Initialization, input/geometry/node-domain admission, actual full
directory/data allocation, explicit work drive A and foreign-user private-file
cleanup are checked. Old roots stay unpublished during construction. These are
returned-error and selected read-damage checks, not arbitrary torn-sector,
controller/directory/reset, external source/media changes or lifecycle evidence.
Later raw private-data damage is not authenticated by this adapter; successful
write/readback is not a permanent per-record integrity certificate.
Cycle samples include complete native edits; setup/oracle/read probes are
excluded. They are warm emulator observations, not an equal-budget full-engine
strategy comparison, practical UI/Save latency or physical-card acceptance.

## Recorded results

**53 new reported cases** pass: 30 mixed/failure cases, three structured epoch
workloads, 16 identity/admission cases and four context/padding cases. The six
large-file workloads execute **3,264 edits**: 192 arbitrary-position mixed edits
and 3,072 structured end-growth/removal edits. Reports are `vaappend.json`,
`vaepochs.json`, `vaidentity.json` and `vacontext.json` in Thorium's
`experimental/ted-paged/evidence/`, each with exact source/runner/fixture/ROM
identities. Binary SHA-256 is
`742b5e6b4f9a9a7efcc95de6ec9f4b1e8ff4e0bc38a5ba64b89fde686cd58716`.
The 111 earlier reader cases remain historical evidence for their exact unchanged
prefix; they were not rerun or counted as new append cases.

| Initial source | After 64 mixed edits | Private CP/M record bytes | Median edit seconds |
| --- | ---: | ---: | ---: |
| 64 KiB | 87,091 | 29,696 | 4.874537 |
| 128 KiB | 151,103 | 29,696 | 4.861290 |
| 256 KiB | 283,083 | 29,696 | 4.360742 |

Medians summarize 64 different edits, including deletion, at 4 MHz; they are not
repeated-run distributions or comparable to the metadata-only earlier samples.
Multi-second edits are **not practical interactive acceptance**. Buffered input
and complete spill/Save comparisons remain necessary.

Each 1,024-operation epoch workload accepts 143,846 new payload bytes over its
history and ends back at the original logical source length. It retains **169,984
private CP/M record bytes plus 262,272 index record bytes**: 432,256 history bytes
with no reclamation. These are file record lengths, not allocated-block totals,
physical controller traffic or live-document RAM. Complete edit cycles, excluding
validation reads/model work, are:

| Source | 1,024 edit seconds at 4 MHz |
| --- | ---: |
| 64 KiB | 671.603107 |
| 128 KiB | 671.888953 |
| 256 KiB | 673.024764 |

The growth is concrete evidence for registered root/undo ownership and safe
reclamation, not an adopted history policy. Earlier known payload roots remain
readable in selected epoch checks. On the actual full-allocation card, 4 KiB of
private bytes is accepted before the next public append fails and freezes;
all prior source/private bytes remain readable. Actual full-directory creation
also fails without granting backing-ready. Private padding corruption is rejected
before publication for one-byte and partial-second-record payloads. These facts
do not expand the stated controller/reset/ownership fault model.

## Next work and open gates

Integrate the bounded working window with this byte-backed candidate under an
explicit disjoint/shared-lifetime memory map, then compare complete spills with
the streaming-index reference at equal total RAM. Extend arbitrary interior edit
histories and failure admission, persistent root/undo ownership and safe
reclamation. Keep sequential span/record-transfer costs and opening scans on the
measured-efficiency list. Existing W03 typing already has a zero-BDOS reference.

The source-before-image and journal engine still require qualified integration
and source-change checks before destructive Save; size-changing Save remains
open. Complete lifecycle/recovery, required-console UI, hardware, independent
review and controlled distribution remain open. Incumbent TED and public bundles
are unchanged. This slice does not complete W04 or the W01–W12 roadmap.
