# W08 next: durable replacement intent and native partition inspection

This is an implementation brief, not completed Save/recovery evidence. The
[rename audit](renparts.md) characterizes the pinned ROM and host-manifest-directed
continuation. [Export](xport.md) supplies a checked ordinary-text new-file
reference. Neither grants persistent authority to rename/delete files after reset.

## Selected first replacement baseline

Keep the verified new file and the complete latest-before source as separate
allocated files. Publish checked intent before moving any source directory entry.
Then move old SOURCE to a retained prior name, certify that complete partition,
move new output to SOURCE and certify exact new bytes. Retain the prior version.
No in-place allocation/truncation, file-data overwrite, guessed FCB shrink or
assumed atomic multi-entry rename belongs in this first baseline.

After a valid prepared intent, the first baseline should **finish the requested
replacement** on recognized partitions. This differs from the fixed-size group
journal's uncommitted rollback policy and must have a distinct format/kind and
cold dispatch. Before durable intent, source namespace mutation is forbidden.
A new visible SOURCE is not a commit receipt. An unknown/conflicting partition
must refuse; it must never guess which file to delete or which name to trust.

This is a conservative comparison baseline. W08 still requires suffix-update
and complete replacement comparison at equal total RAM/verification obligations.
The roughly 90-second 64-KiB export reference is not a practical adoption result.

## Implementation slices and acceptance

[Native reservation creation](dcreate.md) now consumes the checked absence/
allocator context through MAKE, preallocation, size/initialized-byte readback,
complete map ownership audit, typed-cookie write and fresh native verification.
Block-start allocation reduces writes under the same ownership/header checks;
untouched body bytes remain unspecified until full capture. Existing names and
uncertain partial files are preserved. This is a diagnostic reservation, not a
prepared replacement intent or an authority to rename source files. The next
slice must bind complete old/new identities and catalog ownership into a distinct
persistent intent and cold native inspector before source publication.

[Persisted catalog seals](cseal.md) now provide a distinct body/header CRC and
fresh read-only checker independent of unrelated current catalog bytes. They
bind the captured/current owner entry bytes/map, not its slot position, and do
not bind old/new contents or authorize recovery. Use this as a checked snapshot
primitive while adding exact slot/file identities, redundant prepared copies and
a native partition inspector; do not promote DCS1 into transaction authority.

[Native proposed identity binding](ribind.md) now constructs old/new physical
identities in RAM, checks selected dense extent coverage and global allocation/
ALV agreement, and requires a complete current-catalog fingerprint match to the
sealed snapshot. Both files are freshly reread before success. It does not yet
compare editor expectations or serialize authority; costly full scans reject
practical adoption. The prepared format and cold inspector must add those
remaining bindings and qualify redundant/terminal ordering before any moves.

[Recorded RPI1 requests](rrecord.md) now persist caller-pinned old/new identities,
geometry and the exact catalog-carrier slot with 107 native cases. Fresh metadata
loading and pristine-state inspection derive expectations from the record; they
do not rely on retained expected-ID RAM. This is one immutable recorded request,
flag 0, not a qualified prepared/terminal protocol or permission to replay moves.
The [close-out handover](HANDOVER.md) identifies the next read-only native
partial-partition inspector and performance experiments. No new development
stage was started during close-out.

1. **Specify and natively capture immutable intent.** Use a distinct versioned
   format binding owner/session/sequence, drive/user/canonical names, old and new
   logical/physical lengths and complete content fingerprints, geometry and
   every owned directory slot's exact extent/count/attributes/block map. Bind the
   complete body to checked headers and pin the exact expected transaction.
   Check initial allocation ownership, duplicate groups and cross-links before
   accepting a capture; recording already damaged metadata is not validation.
   Refuse preexisting unowned journal/target/prior names. A failed normal
   open/search is not proof of absence: require a complete checked raw directory
   enumeration with the expected slot count, or another qualified namespace
   check, under the explicit exclusive-caller contract. Demonstrate actual
   full-space/directory failure without any source namespace change.
   If journals share the source volume, their own allocation/entry changes must
   not invalidate the captured catalog: reserve and certify their complete
   layout first, then bind those owned slots explicitly. Do not exclude names
   merely because they have the journal suffix.
2. **Certify intent before mutation.** Independently close/flush/reopen/read back
   the complete manifest and both ordinary files, with fresh identity checks.
   Retain both old and new data even on uncertain manifest creation. Specify
   dual-copy/terminal ordering so a partial record/sector cannot destroy the
   only trusted proof. Reuse of a suffix or a caller's cached RAM flag is not
   ownership. Keep private-file creation/reclamation qualification explicit.
3. **Implement native read-only partition inspection first.** A fresh executable
   must stream raw directory entries with bounded RAM, validate all bindings,
   reconstruct both complete versions from allowed name partitions and compare
   fresh fingerprints without changing the card. Cover both EXM layouts, missing
   extent zero, later extents, repeated inspection, foreign users, wrong pins,
   unexpected slots/maps/attributes, aliases/cross-links and ambiguous names.
   The host decoder remains an independent oracle, not the recovery algorithm.
   Characterize directory-search continuation across file writes/drive changes;
   do not assume BDOS keeps an independent cursor per FCB. Measure bounded-chunk
   capture/rescan costs before choosing a streaming strategy.
   [Native restarted pages](dirpage.md) now provide a checked bounded primitive,
   with 32 page cases, four caller-write pipelines and eight cursor capability
   checks. Capture remains host-driven and restart cost is high. Compare a
   fully preallocated same-volume single-pass body writer with explicit extent
   and post-enumeration seal/verification checks before adopting either path.
   [Native same-volume capture](dstream.md) now implements and verifies the
   body producer, with a diagnostic reservation header and 37 driver cases.
   It reduces equal-RAM capture cost by 30.8%/46.8%, but does not implement
   production reservation ownership or prepared replacement intent.
   [Native partial-partition inspection](ppart.md) now implements this item's
   read-only reconstruction over one RPI1 record: exact captured slots/maps,
   BIOS record reads instead of name lookup or BDOS search, the five ordered
   partition states and refusal of conflicting/unknown/damaged ones, with 114
   native cases. It binds no prepared/terminal proof and authorizes no moves.
4. **Implement the ordered native moves.** Finish old-to-prior only from a
   fully checked old partition; certify all old extents under prior before
   starting new-to-source. Resume partial moves only with exact disjoint manifest
   ownership, including when the destination name already exists. Recheck before
   every destructive phase and freeze on uncertainty. Qualify before/after-effect
   errors, actual directory-sector stops and second resets during continuation.
5. **Certify source and publish terminal proof.** Verify complete new SOURCE,
   complete retained prior, allowed absence of new-file entries and the current
   manifest partition. Persist/read back separately checked completion evidence
   before reporting Save success. Restart must distinguish prepared forward work,
   committed data with cleanup pending and foreign/conflicting state. Retain proof
   across cleanup; no automatic deletion of the retained old version yet.
6. **Integrate the live owned-map engine.** Original spans still refer to the
   initial source version. Keep the first immutable original backing distinct
   from the latest-before transaction copy and the current saved SOURCE. The
   existing original-provider binding cannot simply follow the new SOURCE name
   or rebase its length/owner. Introduce an explicit original physical-file
   binding and prove complete old/current roots across two growing/shrinking
   Saves, fixed-size Save afterwards, returned errors and cold completion.
7. **Measure and compare.** Record full capture/export/verify/move/terminal costs,
   all actual sector traffic, allocated peak/retained storage, directory slots,
   code/buffer/stack budgets and accepted-state behavior. Compare credible suffix
   work under the same safety rules. Ordinary TAS/Baza compatibility, required
   consoles, hardware, independent review and controlled distribution remain
   separate acceptance gates.

A first strict implementation may bind all unowned directory slots to their
captured state, accepting only known owned name changes. That is conservative
and can refuse recovery after unrelated catalog changes; document it rather
than treating the entire directory as locked by user-space metadata. A more
permissive implementation needs a verified allocation/ownership policy, not just
matching content CRCs. Neither variant can repair arbitrary directory/controller
power-loss damage without platform evidence.

No current experiment qualifies automatic session discovery, recovery of the
unsaved in-RAM root, persistent undo or garbage collection. Keep those W09
requirements visible while the source-publication baseline is implemented.
