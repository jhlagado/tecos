# Native proposed replacement identity binding

`RIBIND` now constructs a **RAM-only proposal** binding the sealed catalog to
fresh identities for `SOURCE.TXT` and `EXPORT.TXT`, with `PRIOR.TXT` absent. It
validates current allocation and selected file structure before publishing the
result. It writes no intent or file data and grants no permission to rename or
replace a source. Existing TED and public bundles remain unchanged.

This addresses the next input-validation gap after the [catalog seal](cseal.md).
A seal alone certifies snapshot integrity and the catalog file's ownership; it
does not validate the complete source/output families or their contents.

## Contract and ordering

Inputs are the existing explicit A/B `DPDRIVE`, nonzero `DSNONCE` and `DSSEQ`,
and the current user area. Names are fixed canonical 8.3 names in this probe.
The caller must own a quiescent, exclusive context from validation through any
later use. The harness selects returned-error policy with BDOS 45. Production
error-policy handling and editor integration remain open. DMA, private FCBs and
shared scratch are clobbered; the caller must reestablish its own DMA afterward.

1. Fresh `SCCHECK` verifies the persisted DCS1 header/body and current catalog
   target ownership. Save the body CRC and user before reusing the scratch arena.
2. Capture complete native identities for old and new files using the frozen
   identity reader: every physical record contributes to CRC32, including bytes
   after the first SUB. Retain record count, first-SUB/physical-EOF logical length,
   current user, explicit drive and canonical name. NUL/high bytes are ordinary
   content; SUB remains the established logical text terminator.
3. Stream every current raw directory slot, requiring exact slot order/count and
   normal terminal EOF. Its CRC32 must equal the sealed snapshot body's CRC,
   including all unrelated and deleted slots. This binds positions through the
   complete catalog fingerprint, rather than only matching file names.
4. Reconstruct the complete global allocation bitmap from raw slots and compare
   it byte-for-byte with the resident BDOS 27 vector. Reject duplicate/reserved/
   out-of-range and ghost block references and unknown live slot types. Do not
   repair the vector or require spare space merely to perform this read-only check.
5. Validate complete dense canonical old/new families and absent current-user
   prior name. Reread both physical files and compare all identity fields to the
   initial captures. Restore the caller default drive before returning success.

This is CRC32 fingerprint binding, not a security signature or proof against
chosen collisions. The code never treats a failed open/search as absence;
prior-name absence comes from complete checked raw enumeration. Other-user names
are separate files but still participate in the global allocation audit.

## Selected family structure

The first strict version supports at most **1 MiB of physical records per file**.
It rejects larger observations before publishing a result. Logical and record
identity counters remain 32-bit; this limit bounds the selected-family extent
bitmaps, rather than silently narrowing offsets. Smaller A media can impose a
lower actual file capacity. The ordinary source format remains plain text.

`RIFAST` defaults to 1; any nonzero value enables a one-way native BDOS 35
size hint before each initial full read. A reported record count over the bound
refuses early. Zero disables this hint for the equal-binary/RAM comparison. A
small reported size never certifies an identity: the full reader still measures
and bounds actual records, and all metadata/content/reread checks remain. Failed
size queries withhold the result. Failed opens still cannot establish absence.

Each selected physical directory entry must have canonical EX/S2/RC for its
position and freshly measured record count, zero S1/reserved extent bits, and
no attributes. Needed wide block cells must be nonzero; unused cells must be
zero. Global allocation checking prevents all cross-links, including with other
users or unrelated files. Per-family extent bitmaps reject repeated positions;
complete expected entry counts rule out gaps. Empty physical files require one
canonical empty entry. This deliberately refuses unsupported/sparse/noncanonical
selected files instead of inventing a recovery interpretation.

The selected-family checks plus global allocation validation are stronger than
the previous target-only seal audit. They are not a general namespace fsck for
all unrelated disjoint duplicate file/extent groups. A catalog change, even in an
unrelated slot, causes conservative refusal through the catalog CRC check.

## Results and limitations

Only `RIBOK=1` certifies the current invocation. `RIOLD` and `RINEW` each contain:

| Offset | Bytes | Field |
| --- | ---: | --- |
| 0 | 4 | Complete physical content CRC32 |
| 4 | 4 | Physical 128-byte record count |
| 8 | 4 | Logical text length through first SUB or physical EOF |
| 12 | 1 | User area |
| 13 | 1 | Explicit drive |
| 14 | 11 | Canonical filename |

`RIBCRC` retains the sealed/current catalog body CRC. Partial descriptors remain
scratch on error. The sole positive flag is cleared on every entry, including
busy refusal. Existing page, seal, creation, guarded-capture and binding busy owners are
preserved, including their pending default context; owned locks are released.
Legacy seal/body/identity readiness flags are cleared on normal exit. Default-
drive restore errors withhold the result and retain pending cleanup for the next
request, including an invalid request. `DPERR` uses existing 1/2/3/4 codes for
range/profile, I/O/context, foreign/structure/integrity and busy refusal.

These are **newly observed** old/new identities. The Save coordinator must still
compare them with its expected editor source version and verified virtual-root
export before publishing intent. Otherwise a changed but well-formed file could
be bound as a different proposed version. This function does not itself establish
those editor expectations, persist the proposal, create redundant proof, inspect
partial name partitions, publish terminal evidence or complete a resizing Save.
It does not preserve an unsaved root across reset or implement cleanup/GC.

## Evidence and performance

[Native report](evidence/ribind.json) records **72 native cases** and retains exact source/runner/image/runtime/
ROM hashes. Positive main cases create, capture and seal the catalog natively
before binding; damaged-metadata fixtures construct a sealed snapshot before
boot so the new family/global checks are exercised independently of seal CRC
failure. Host fixture sealing writes only preallocated catalog data and does not
repair damaged allocation or directory entries. All binding invocations compare
the complete card before/after and prohibit create/delete/rename/data-write/
flush services. Native identity close/query/error-policy services remain visible;
this differs from the narrower no-close/no-flush cold seal checker contract.

The cases include physical empty files, user area 15 with other-user names, an
accepted physical 1-MiB file and refusal one record beyond that boundary.
Independent host byte oracles check full physical CRC, record count and logical
length, including NUL/high bytes and post-SUB padding. Selected damaged families,
prior names, catalog changes, cross-links, bitmap RAM disagreement, status errors,
inconsistent successful read bytes and restore/busy behavior are retained. These
are bounded emulator observations, not concurrent or arbitrary physical-fault,
hardware, independent-review or distribution qualification.

| Layout | Old/new logical bytes | Binding seconds at 4 MHz | Sequential read calls | Actual sector writes |
| --- | --- | ---: | ---: | ---: |
| A | 65,537 / 32,769 | 40.934083 | 1,544 | 0 |
| B | 65,537 / 32,769 | 45.429209 | 1,544 | 0 |
| A | 131,073 / 262,145 | 149.888587 | 6,152 | 0 |
| B | 131,073 / 262,145 | 152.920767 | 6,152 | 0 |
| A | 262,145 / 65,537 | 125.307740 | 5,128 | 0 |
| B | 262,145 / 65,537 | 129.043538 | 5,128 | 0 |

These single guest-cycle samples include fresh seal checking, both initial file
scans, complete raw metadata/allocation validation, both verification scans and
context restoration. The table uses the same boot after native creation/capture/
sealing, with that cache context; it is not a cold-boot wall-time result. Timings
exclude boot and prior creation/capture/sealing. Data
read calls include EOF checks. Each sample also reads 65/129 catalog records and
performs 514/1,026 raw search calls on A/B. This is a correctness baseline whose
latency **rejects practical adoption**. Avoid adding these repeated scans to the
interactive editor without a measured redesign. Compare pass reuse/streaming
strategies at equal total RAM and with explicit freshness/error obligations;
no weaker integrity contract or speed target has been silently selected.

The size-hint comparison uses the identical image and RAM allocation, fresh boots
of cloned cards, and only a different `RIFAST` byte. The valid-file proposal bytes
are identical in both modes. Valid small files incur query overhead:

| Layout | Hint | Valid small-file binding seconds |
| --- | --- | ---: |
| A | Off | 5.257032 |
| A | On | 5.293360 |
| B | Off | 12.511212 |
| B | On | 12.547913 |

For the same B file one record over the physical cap:

| Hint | Refusal seconds | Sequential file read calls | Card writes |
| --- | ---: | ---: | ---: |
| Off | 201.877235 | 8,194 | 0 |
| On | 8.828917 | 0 | 0 |

Early size refusal saves 95.63% of these guest cycles, with the same range error and
unchanged card. This speeds unsupported-file rejection, not successful Save.
The accepted physical 1-MiB binding still costs 398.774684 guest seconds.
Full successful binding remains unsuitable for practical adoption. Actual SD read
command counts are not recorded here; native read-service counts and guest cycles
are retained, with actual completed sector-write counts.

Image SHA-256: `e841158eab03736132da5b954e816561f916ee562752b65066bbfc92a94886a2`.
The standalone image is 6,951 bytes, including the frozen identity reader's
buffer/state and the new descriptors/bitmaps. Adding the existing 640 scratch,
1,024 CRC-table and 512 stack bytes gives **9,127 reserved bytes**. The global
512-byte bitmap replaces previous scratch only after saving its needed fields.
Full-editor linking/memory fit remains unproven. Static checks cover thirteen
sources without exceptions.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-ribind.mjs
node tools/fmtcheck.mjs experimental/ted-paged/rb-style.dat
```

Next: compare the observed identities with editor expectations, serialize a
distinct prepared intent binding these identities and catalog positions, qualify
redundant proof/terminal ordering, then implement native read-only partition
inspection before namespace mutation. W08 and the overall roadmap remain open.
