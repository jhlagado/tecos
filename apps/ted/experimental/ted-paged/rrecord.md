# Native recorded request and pristine-state inspector

`RPWRITE` now persists a caller-pinned old/new replacement request in a distinct
RPI1 record. `RPLOAD` reads its validated metadata after a fresh boot. `RPFRESH`
also verifies the unchanged original namespace and both complete ordinary files
against identities loaded from that record. This closes the RAM-only identity
binding gap for the initial, unchanged partition.

This remains **one immutable recorded request**, not a qualified prepared Save
or permission to resume name changes. Header flag 7 is zero. No entry renames,
deletes, source writes, automatic discovery, recovery dispatch or cleanup exist.
Redundant proof, terminal ordering, native partial-partition reconstruction,
editor integration and practical performance remain open. Existing TED and
public bundles remain unchanged.

## Inputs and native ordering

All three entries take explicit A/B `DPDRIVE`, current user, nonzero `DSNONCE`
and `DSSEQ`, and the fixed private name `CATALOG.DAT`. Other `DSNAME` values
refuse; this prototype cannot redirect its write onto arbitrary files.
`RPWRITE` additionally requires complete caller expectations in adjacent
`RPINOLD`/`RPINNEW`, 25 bytes each, using the [identity tuple](ribind.md).

The caller must own a quiescent exclusive context. The harness selects BDOS 45
returned-error policy. DMA, private FCBs and shared scratch are clobbered. Busy
owners and their pending default context are preserved. Owned pending context
is resolved before new inputs; repeated selects restore the prior context before
saving another default. Reported restoration uncertainty withholds success.

The writer:

1. Invokes the frozen `RIBIND`, including the optional one-way size hint, complete
   native file scans, selected dense-family/global allocation checks, current-
   catalog fingerprint agreement and both identity rereads.
2. Compares all 50 observed identity bytes with the caller's expected source
   version and output. Any mismatch refuses before a header write. Uninitialized
   expectation RAM cannot match even empty files because user/drive/name fields
   are part of each tuple. The editor/export coordinator must still supply these
   expectations; the standalone harness supplies independent fixture oracles.
3. Builds the new header in a separate 128-byte arena. Rereads the sealed catalog
   body, reconstructs its complete allocation map and selected family structure,
   compares the resident allocator, and locates the exact captured owner slot.
   Audits the current carrier's complete map/ownership and fetches its pinned
   current slot to require an exact 32-byte owner entry match.
4. Refuses software readonly state, writes only the existing final header record,
   closes and flushes, then freshly reloads and validates the persisted record,
   complete snapshot, allocation and exact current carrier slot.

No new allocation or directory slot is needed. The only permitted byte changes
are the private 128-byte header. Native close also issues an unchanged directory-
sector write in the measured samples. Uncertain partial headers remain unknown
files; no deletion, repair or guessed rollback is attempted. A second `RPWRITE`
refuses an existing RPI1 record because the input must still be a valid DCS1 seal.

The live writer does not repeat all ordinary-file scans after a header-only write.
Its fresh pre-write identity proof remains scoped to the exclusive operation;
the retained tests check every byte outside that header. This does not qualify
controller faults that corrupt other sectors. The cold pristine inspector does
freshly reread both ordinary files. A future publisher still needs its qualified
freshness, redundant-proof and recovery policy before touching source names.

## RPI1 layout

The body is the complete captured raw catalog, 64/128 records on A/B. One header
follows it; the file remains five blocks and one physical directory entry.

| Header bytes | Meaning |
| --- | --- |
| 0–4 | `RPI1`, version 1 |
| 5–7 | Explicit drive, user, recorded-only flag **0** |
| 8–15 | Pinned 32-bit nonce and sequence |
| 16–21 | Slot count, body record count, total record count |
| 22–25 | Complete catalog body CRC32/ISO-HDLC |
| 26–36 | Exact canonical carrier name `CATALOG DAT` |
| 37–61 | Old physical CRC, record count, logical length, user/drive/name tuple |
| 62–86 | New physical CRC, record count, logical length, user/drive/name tuple |
| 87–97 | Canonical prior name `PRIOR   TXT` |
| 98–101 | BSH, EXM and 16-bit DSM |
| 102–103 | Exact captured/current carrier directory slot |
| 104–123 | Required zeros |
| 124–127 | Header CRC32 over bytes 0–123 |

Both identity names must be canonical SOURCE/EXPORT, with the same user/drive as
the header. Physical counts must be at most 8,192 records (1 MiB), and logical
length cannot exceed physical bytes. Empty physical files remain valid. The
snapshot parser independently checks canonical dense extent coverage, attributes,
needed/unused block cells, absent prior name and global allocation uniqueness.
It requires exactly one captured carrier owner with the same complete entry
bytes/map as the currently audited file, at the header's pinned slot. Moving the
current carrier to another slot or altering only the recorded slot refuses.

Byte 7 later gained flags 1 (prepared) and 2 (complete), written only by
[the forward mover](ppmove.md). `RPHEAD` admits them only when `RPFMASK`
allows; the entries here set it to flag 0 alone, so they still refuse them.

CRC32 is an accidental-corruption fingerprint, not a security signature. The
caller explicitly pins the transaction nonce/sequence and current context.
Private suffixes and cached RAM flags do not establish authority. Legacy DCB1/
DCS1 readers reject this distinct format; RPI1 loading rejects those older kinds.

## Separate result meanings

| Entry/result | What it establishes |
| --- | --- |
| `RPWRITE`, `RPOK=1`, `RPSTATE=2` | Caller expectations matched fresh identities; the recorded request was written and reloaded |
| `RPLOAD`, `RPOK=1`, `RPFOK=0` | Stored schema/body/geometry, captured structure, allocator agreement and current carrier ownership/slot passed |
| `RPFRESH`, `RPOK=1`, `RPFOK=1` | Those checks plus exact current catalog fingerprint and complete current old/new identities/rereads match the stored expectations |

`RPLOAD` does **not** read current source/output content or certify a name
partition. It can load a valid request while data has changed or after native
source names have moved. `RPFRESH` refuses those cases. A good metadata record
is not proof of current data truth, a prepared certificate or a Save receipt.
Cold expected identities come from the persisted header; expectation RAM is
zero in the fresh-reader tests. A fresh invocation uses the same full diagnostic
executable, not yet a separate minimal recovery build.

For writes, state 0 means no header write attempted; state 1 means effects may
exist; state 2 means the record was freshly verified and context restored. Cold
entries use state 0. Busy refusal may retain an older state but clears both
positive flags. Partial header/tuple buffers on failure are not results. Old
proposal/seal/identity-ready flags are cleared on normal exit. DPERR retains
1 range/profile, 2 I/O/context, 3 foreign/schema/integrity/expectation and 4 busy
classes; a failed open is not absence and grants no mutation permission.

The metadata loader checks a complete snapshot allocation bitmap against the
logged native vector, while auditing all current references to carrier blocks.
It does not independently classify every current non-carrier slot. For example,
name changes with the same allocations can leave a readable request. The
pristine inspector's full current-catalog CRC is deliberately stricter: unrelated
slot changes also refuse. Native partial-partition inspection must eventually
reconstruct the stored versions from their exact captured slots/extents instead
of using the pristine whole-filename reader when extent zero has moved.

## Retained checks and cost

[Native report](evidence/rrecord.json) records **107 passing native cases** and pins exact source, runner, image, ROM and
runtime identities. Main positives create, capture and seal the reservation
natively, then write with independent caller identity oracles and inspect on a
fresh machine. Metadata readers forbid close/flush/mutation services; pristine
inspection allows frozen read-only identity close/error-policy calls. Both
compare the complete card before/after. Writer tests permit only the header's
128 bytes to differ, including selected ambiguous returned errors.

Coverage includes physical empty files, growth to 128/256-KiB pairs, mismatched
caller CRC/count/length/user/drive/name, malformed records with recomputed CRCs,
geometry/slot/body corruption, carrier relocation, changed data and fingerprints,
selected read/audit/vector/status failures, actual completed header-sector stops
and selected torn-header prefixes. Native complete and interrupted multi-extent
source renames demonstrate a still-readable intent and refusal by the pristine
inspector, without attempting recovery. Full-space/directory and user/context
cases are retained with their actual outcomes in the report.

| Layout | Old/new logical bytes | Write + record readback seconds | Cold metadata load seconds | Cold pristine check seconds |
| --- | --- | ---: | ---: | ---: |
| A | 65,537 / 32,769 | 47.443769 | 3.309907 | 41.083392 |
| B | 65,537 / 32,769 | 57.566073 | 8.467183 | 47.962557 |
| B | 131,073 / 262,145 | 165.541740 | 8.726155 | 155.509916 |

These are single guest-cycle samples at 4 MHz, excluding boot and preceding
creation/capture/sealing. Writing uses one record write and two actual sector
writes; fresh readers issue zero card writes. The writer runs in the same boot
after native capture; reader timings use newly booted machines and their cache
contexts. Record-load body parsing is linear; the separate pinned-slot lookup
restarts raw enumeration through that slot, so late carrier positions can cost
more. Actual SD read command counts are not collected here; service read/search
counts, cycles and actual completed sector-write counts are retained.

Successful full-content checks remain too slow for practical adoption. This is
a correctness reference; measured pass sharing/streaming and suffix-versus-full
replacement comparisons remain mandatory before adoption. No hardware latency,
arbitrary torn-sector/controller/power-loss, independent-review or promotion
criterion is complete from these bounded native/emulator cases.

The standalone image was **8,665 bytes** at RPI1's landing (SHA-256
`605a0e29baa9c8291127bed9b2f3ce3738a7b974ab9c04b8f21add85aaa7066d`). The flag
mask added later makes it 8,683 bytes; the 107 cases pass unchanged against
that image, whose hash is in the report. Its **10,841-byte** total reserved
footprint is recorded in the JSON. Its external arenas remain 640 scratch, 1,024 CRC-table and 512
stack bytes. The added 128-byte header, 50 caller expectation bytes and 32-byte
owner copy are inside the image. Body reads reuse the frozen identity buffer,
leaving the global bitmap arena disjoint from the retained header. Full-editor
linking/memory fit remains unproven. Static checks cover fifteen source files
without exceptions.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-rrecord.mjs
node tools/fmtcheck.mjs experimental/ted-paged/rp-style.dat
```

Next: qualify redundant recorded/prepared proof and terminal ordering, implement
a native read-only partial-partition inspector with complete version byte checks,
then add controlled forward moves. Do not automatically reinterpret RPI1 flag 0
as permission to publish. W08 and the overall roadmap remain open.
