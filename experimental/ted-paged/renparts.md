# Multi-entry rename and replacement partitions

This is a pinned-ROM W08 capability audit supporting [checked new-file export](xport.md).
It uses the unchanged `bdprobe.asm` executable to call actual TEC-OS BDOS, not a
new editor Save or native recovery implementation. The **host** knows a trusted
manifest from fixture creation and supplies the partition policy. No persistent
intent record is created or discovered. That limitation is central: successfully
continuing these disposable fixture renames does not establish authority to
rename similarly named files on a user's card.

## Observed namespace transitions

The fixture starts with ordinary `SOURCE.TXT` (65,537 logical bytes), independently
prepared `EXPORT.TXT` (32,769 logical bytes), no `PRIOR.TXT`, keepers on both
drives and a same-named source belonging to another user. Both versions span
multiple directory entries. The audit preserves exact physical record padding,
NUL/high bytes and CRLF in the old source.

The diagnostic operation first renames all old SOURCE entries to PRIOR, then
renames all new EXPORT entries to SOURCE, retaining PRIOR. This exercises the
namespace part of a shrinking replacement. It does not itself export text,
validate editor intent or update a live editor's original backing.

The compact fixtures keep the owned entries in one physical directory sector.
Additional fixtures spread owned slots across the directory **before boot**,
preserve their extent/block metadata and verify the prepared filesystem. Their
complete baselines and first old/new move cuts exercise multiple physical
directory sectors; this is initial test-layout construction, not cold repair.

The ROM's `MUTALL` loop copies a new name to one directory entry, persists it
and continues. It does not change all entries atomically. The runner observes
actual CMD24 directory-sector writes, compares preceding persisted and new
names, and stops after each write that changes a name. Data and allocation
metadata are not rewritten by the test driver. Non-name writes are not counted
as name-transition points; the count is not a complete traffic profile.

| Trusted-manifest partition | Old version | New version | Host policy in this audit |
| --- | --- | --- | --- |
| Prepared | All SOURCE | All EXPORT | Move old first |
| Moving old | SOURCE / PRIOR, disjoint entries | All EXPORT | Finish old move |
| Old moved | All PRIOR | All EXPORT | Move new |
| Moving new | All PRIOR | EXPORT / SOURCE, disjoint entries | Finish new move |
| New visible, uncommitted | All PRIOR | All SOURCE | No rename; no commit claim |
| Refuse | Unknown names/maps, or new SOURCE while old SOURCE remains | Untrusted partition | No mutation |

A partially renamed file may not have its first extent under one name. A normal
open at extent zero is insufficient to inspect it. The cold driver sets the
explicit drive/name/module FCB, opens each expected directory-entry group, and
uses native random reads to compare **every physical record** against the old
or new flat byte oracle. The EXM=1 layout packs two virtual extents per directory
entry; the audit derives the correct start/count rather than treating every
entry as one 16-KiB extent.

## Checks and scope of continuation

Each cut boots a new ROM and reloads the tiny capability probe. No previous
FCB, cache, search cursor, return status or live editor RAM is copied. Native raw
search (17/18) enumerates every directory slot, including deleted entries and
other users. The runner compares those bytes with its fixture manifest. Slots,
user, extent/count and block maps must match exactly. Owned names use the normal
CP/M attribute mask; owned-attribute changes are not qualified here. Every
unrelated slot and every card byte outside this
volume's directory region must remain exact.

For a recognized partition, host policy issues only the necessary **native**
rename calls, checking the complete old move before allowing the new move. The
second rename can safely resume only under the fixture's proven disjoint-entry
partition; destination existence alone cannot establish that. After continuation,
old PRIOR and new SOURCE are read through native file services and compared
completely. A further fresh boot verifies both versions and issues zero renames.
After boot, direct host image writes are limited to the stated sector fault
model; host code never repairs a directory or source data in the image.

The audit also supplies errors before/after a native rename's effects. Fresh
inspection, rather than the error return, determines whether no entries moved or
the move completed. A deliberately early new-to-SOURCE rename demonstrates the
ROM's lack of collision protection; the partition policy must refuse without
further writes. A selected directory-sector prefix cuts inside the changed name,
leaving an unknown hybrid name; fresh inspection refuses without mutation.
These are specific process/complete-sector/name-prefix models, not arbitrary
directory corruption or proof that unknown damaged metadata can be repaired.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-renparts.mjs
```

`evidence/renparts.json` retains the runner, unchanged probe source/binary, ROM
and fixture/machine/filesystem/SD runtime identities. Baseline `cycles` fields
measure the individual function-23 call only; `flush` records the separate
function-48 status, not its cycles. No whole-Save timing, hardware latency,
equal-budget strategy choice or production RAM layout is established here.

## Retained result

**33 native-driver cases pass** in `evidence/renparts.json`: two compact
baselines, thirteen complete directory-sector stops, eight before/after-effect
rename errors, two early-collision refusals, two hybrid-name refusals and six
fragmented-layout baseline/stop cases. Every permitted continuation retains both
complete physical versions; its second fresh check issues zero renames.

The compact A geometry (EXM=0) uses five old plus three new directory entries;
B (EXM=1) uses three old plus two new entries. Fragmented baselines place these
across **eight distinct directory sectors on A and five on B**. Their selected
first old/new move cuts pass; this is not an exhaustive tear matrix across all
possible directory placements or devices.

The unchanged capability executable is 43 bytes, SHA-256
`3bedb14a820815e619e2f903a4bde50fe2847c50ac3a85fe744e8eccbe9b4cd5`.
No assembler source or existing hot/cold/old-TED binary changes are made. Static
checking of the existing 52-file catalog passes without exceptions; that is not
an additional native-case count. Owned-attribute changes, unknown block maps,
arbitrary directory corruption, native persistent ownership and native cold
mutation policy remain unqualified.

## Consequence for W08 implementation

A replacement journal needs a checked, durable extent/name manifest before the
first namespace change. File suffixes, a successful rename return, an absent
name, and a complete new SOURCE are each insufficient ownership/commit evidence.
[Next replacement work](replace-next.md) specifies the capture/inspection and
publication obligations. Original-view rebinding, persistent intent and native
cold mutation policy are not implemented in this audit. Existing TED, hot/cold
Save executables and public bundles remain unchanged. W08 remains open.
