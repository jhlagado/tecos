# Read-only native reservation-creation preflight

`DACHECK` establishes current-user name absence and allocation consistency before
reservation creation. It adds no create, allocate, write, truncate, delete or
rename operation. The [reserved-file gate](dguard.md) checks an existing target;
this new gate checks whether a new diagnostic `CATALOG.DAT` can be created safely
within its stated exclusive-caller model. It is not itself a reservation factory.

## Checks and results

The explicit source is `DPDRIVE=1/2`. The prototype requires the existing A/B
geometry: 256/512 directory slots, BSH 4/5, EXM 0/1, wide block pointers and the
first four allocation blocks reserved for the directory. DSM must be below
4096 so a 512-byte bitmap suffices. The routine queries the current user; it does
not switch users. A software/mounted write-protection bit refuses creation.

The native code reconstructs a complete MSB-first allocation bitmap from every
raw directory slot. It starts with reserved directory blocks and rejects:

- Unknown live slot types, record counts above 128 and nonzero pointers beyond
  the entry's declared extent/record capacity.
- Nonzero pointers beyond DSM, references to directory blocks and duplicate
  allocated blocks, including aliases between unrelated files or user areas.
- A live current-user canonical `CATALOG.DAT`, including an empty file. A normal
  failed open/search does not establish absence. Deleted slots do not own names
  or blocks; the same name in another user area remains a distinct file.

Zero pointers within an entry's record capacity can represent holes; they do not
claim blocks. This gate is not a general namespace fsck: it does not diagnose all
duplicate extent/name combinations with disjoint allocations, file contents or
arbitrary filesystem damage.

Exact slot ordering/count and normal terminal EOF are required before success.
The rebuilt bitmap must match the logged native allocation vector returned by
BDOS 27, byte for byte. The independently calculated free-record count must also
match BDOS 46. Neither a mismatch nor bad metadata is repaired. Pending writers
must be drained before relying on the result; an in-flight allocation not yet
represented in directory entries can correctly cause refusal.

Admission requires one free directory slot and five free blocks for the current
8/16-KiB catalog body plus reservation header. Exact fits pass; free space is
measured in allocation blocks, not just logical output bytes. This is a budget
check, not a reservation or guarantee against later allocation failure.

| Result | Meaning |
| --- | --- |
| `DPERR=0`, `DAOK=1` | All preflight conditions passed and caller default drive was restored |
| `DPERR=1` | Unsupported drive/geometry/range |
| `DPERR=2` | Setup/read/query/status/EOF/default-restoration failure |
| `DPERR=3` | Name present, bad allocation/slot, vector mismatch or write-protected volume |
| `DPERR=4` | Existing busy owner; it is not released |
| `DPERR=9` | Insufficient free blocks or directory entries |

For errors 3/9, `DAWHY` distinguishes name presence (1), map/slot failure (2),
allocator/free-count mismatch (3), write protection (4) and space (5). `DAOK` is
cleared on every entry, including busy refusal. Partial bitmap/counter results
must not be used as permission. Successful fields include current `DAUSER`,
`DAFREE` blocks, `DADFREE` slots, `DANEED` blocks and 24-bit `DARECS` free records.

Default-drive restoration follows the existing pending-context protocol. A
reported restore error withholds `DAOK` even if the restore had effects; the next
request must resolve that pending context before examining new parameters.
DMA is clobbered. The gate is not a filesystem lock: creation must follow within
one exclusive controlled operation, with revalidation after external changes.

## Retained native evidence

**54 native-driver cases pass** in `evidence/dalloc.json`:

- Complete A/B enumeration against an independent host allocation/free-space
  oracle; current-user name refusal and areas 0/1/15 namespace checks.
- Actual full/insufficient/exact-fit block cases, full directories and software
  write protection, all without creating a file.
- Invalid maps, aliases, reserved blocks, past-DSM pointers, ghost pointers,
  unknown slot types, a last-slot target name and duplicate references to blocks
  above 255.
- Deliberately changed logged allocator RAM: both a cleared allocated bit and a
  set free bit refuse. Tests compare the complete affected vector before/after
  to prove no repair occurred.
- Selected before/after-effect setup/read/query failures, silent early EOF,
  wrong slot order, excess terminal slots, different-drive restore uncertainty,
  invalid-request cleanup and stale-result busy refusal.

Every gate call compares the whole card before/after and forbids mutating file
services in its trace. The native code uses the real ROM for raw enumeration,
vector/free-space queries and context handling. Fixture corruption or allocator
RAM fault injection is supplied before the tested call; no card repair is made
by the host. This is selected native/emulator evidence, not physical power-loss,
concurrent mutation or general filesystem-recovery qualification.

| Representative source | Slots | Free blocks | Free directory slots | Search calls | Seconds at 4 MHz | Actual sector writes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 256 | 471 | 236 | 257 | 1.452157 | 0 |
| B | 512 | 2,025 | 495 | 513 | 5.243508 | 0 |

These single guest-cycle samples include the complete preflight and restoration,
excluding boot/setup and host oracles. The fixtures include a 65,537-byte source,
keepers, empty files and an other-user target name. A/B differ in geometry and
mount context; these are not a controlled drive-speed comparison or hardware
latency/whole-Save budgets. The creation phase must measure its own additional
allocation, close/flush and readback costs.

The linked diagnostic image is **3,482 bytes**, SHA-256
`d84ff84d44453cea77db997503fef392ed3d415ab33dc0ed6294696cf2b7ea58`.
Its 640 buffer, 1,024 CRC-table and 512 stack bytes give **5,658 standalone
reserved bytes**. The allocation gate adds 901 code/state bytes and reuses the
existing 512-byte output arena for the bitmap. The probe links prior producer/
guard/CRC code for the next factory integration; this is not a minimal isolated
reader or an established full-editor memory fit. Static checks pass for seven
declared files without exceptions.

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-dalloc.mjs
node tools/fmtcheck.mjs experimental/ted-paged/al-style.dat
```

## Next work

Native creation/preallocation still needs implementation. Keep the verified name/
allocator context through MAKE and allocation, retain uncertain partial files,
prove complete map/size/readback and only then publish a valid reservation header.
Compare one-write-per-block allocation with complete filling under identical
safety obligations. Existing unmarked/foreign files must never be erased or
silently reused. [Replacement work](replace-next.md) still requires session/
creation ownership, prepared copies, source/new-output identities and native
partition recovery before any source publication. Existing TED and public
TEC-OS/Viewer bundles remain unchanged; W08 and the roadmap remain open.
