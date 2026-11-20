# Single-span space bound and conditional directory scan

The separate `vbprobe.asm`/`vbspace.asm` candidate retains the prior space
preflight as a reference and compares two independent optional changes:
`VBPLAN=1` uses a tighter allocation bound for a validated single-span root;
`VBDIR=1` skips raw directory enumeration only when neither file needs another
entry. Both switches default to zero; `VSMODE=0` still disables preflight.
All comparison modes share one binary and exactly the same reserved RAM.
Earlier diagnostic sources/fixtures and incumbent TED stay unchanged.

## Repeated-log refusal corrected

The earlier optional `vspace.asm` copies `VATAIL` into `VSLOG`, then calls the
shift helper without restoring HL. `COPY32` advances HL by four, so the shift
reads the next scratch word instead of the copied log length. Its first empty-
log edit passes, but a later edit with nonempty log can return context error 6
when comparing actual file size with the incorrectly calculated zero records.
This refuses safely before writes; it is not evidence of data corruption.
The earlier 61 cases did not cover repeated successful admission and missed it.

The new source explicitly reloads `HL=VSLOG` before shifting by seven. Consecutive
edit checks compare every preflight log record count with the prior append tail,
then check final virtual bytes against a separate flat-byte model. Historical
space reports retain their exact source identities; they do not qualify the
corrected candidate. The old probe is retained for reproduction, not adoption.

## Why seven nodes is sufficient in the restricted case

Eligibility is determined inside the trusted `VAEDIT` preflight, after the active
root has passed the existing checked `VGET`, type/height/length validation. Its
verified `VBUF` remains intact through the arithmetic budget calculation. A
nonzero type-0 root with height one contains exactly one backing span. Packed
leaves, branches and empty roots do not take this shortcut. `VSPREF` is internal,
not a new public interface that accepts arbitrary stale `VBUF` contents.

For one range edit of this one-span tree:

1. The first split produces at most two single-span leaves. Endpoints reuse
   an existing root and allocate nothing.
2. The second split operates on the remaining single-span suffix, producing
   at most two leaves. It cannot introduce a branch.
3. New payload requires at most one leaf.
4. There are at most two outer joins. With coalescing enabled, each combines
   at most three spans altogether, below the twelve-span packed-leaf limit;
   each allocates at most one leaf. Without coalescing, the first join creates
   at most a height-two branch and the second joins heights two and one,
   requiring at most one branch without rotations.

Thus at most 2+2+1+1+1=7 new nodes are written. Partial deletion is no larger;
complete deletion and explicit no-op already need no allocation, and complete
replacement already uses its one-node special case. This argument is specific
to the current split/join/leaf code and one payload span, not a smaller bound
for arbitrary AVL trees. The native cases check observed writes against it;
they do not constitute an exhaustive formal proof or independent review.

The original `VEBUDGET` node-ID headroom check still runs first, even when the
allocation estimate is tightened. Its later use inside `VEDIT` must not become
a predictable refusal after private bytes have already been appended. Reducing
that separate ID limit is outside this slice. Other root types retain the
original conservative allocation bound. After the first edit produces a packed
or branch root, the next edit demonstrably falls back.

## Scan elision has no cached filesystem allowance

Per-file rounded block/entry growth is calculated as soon as the supported DPB
is available. When the total additional entries is zero and `VBDIR=1`, raw
search calls 17/18 are omitted. `VSDFREE` is reset to zero; it is not a cached
free-entry claim. No entry is needed, so comparing zero need with zero allowance
is sufficient. If a later edit needs an entry, it enumerates the directory.

Both files still undergo checked open/physical-size/close before any allocation
credit is accepted. The free-record query, divisibility check, default-drive
restoration/pending-cleanup and final ownership recheck remain. File growth
within the already-owned directory entries therefore works even with a full
directory. An unsupported geometry, externally modified/sparse file, other
allocator, raw device change or general DPB corruption remains outside the same
pinned two-file contract. This is not a physical block reservation.

## Native evidence and measured cost

**109 cases pass** against the exact new binary: 48 comparison/boundary/sequence
cases in `vbspace.json`, 40 generic-policy regressions in `vbref.json` and 21
pending-cleanup/ceiling cases in `vbpending.json`. The mixed sequences execute
32 edits per join policy (64 total), finish with 5,119 virtual bytes and a
5,120-byte private log, and check nonzero admission counts throughout. A growing
edit crosses 64 KiB and every resulting byte is read natively. The largest
observed eligible edit creates seven nodes; common one-byte insertion creates
five. Packed/branch fallback, invalid policies and selected query retries pass.

| B-drive coalesced one-byte edit | Raw directory calls | Additional block budget | Seconds at 4 MHz |
| --- | ---: | ---: | ---: |
| Generic bound, always scan | 513 | 14 | 3.918852 |
| Seven-node bound, always scan | 513 | 1 | 3.918891 |
| Generic bound, conditional scan | 513 | 14 | 3.918890 |
| Seven-node bound, conditional scan | 0 | 1 | 1.014715 |

The combined change improves this sample by **74.1%**; tightening the budget
alone does not improve time. On A the paired coalesced sample improves
2.313603→0.947089 seconds (**59.1%**) with 257→0 directory calls. Without
coalescing, the generic estimate already needs no extra directory entry, so
scan elision alone improves B 3.944861→1.042256 seconds. Its block estimate is
still four blocks; the tighter bound reduces that to one without another
speed benefit. These distinctions are retained rather than attributing every
gain to the node bound.

Both policies run in the same binary/RAM. Timings are single guest-cycle
samples for complete `VAEDIT`, including admission, payload verification and
index publication; they exclude setup and oracle reads. They are neither
complete window-spill/source-Save timings nor hardware latency distributions.
ROM caches are warmed, not independently cold-normalized.

On the prepared 8-KiB-headroom B card, the initial index already consumes one
4-KiB block. The generic coalesced estimate asks for fourteen more blocks and
refuses before writes; the tight estimate asks for one additional block and
succeeds with exact final bytes. A full directory also permits the tested edit
inside the existing two file entries. This does not assert that arbitrary
full-directory operations or larger trees can proceed.

Code/state is **13,518 bytes**, SHA-256
`56bdef49215aa0ce71b1a97a44a8e772e9f59276b1cb54cdeb54993465dc1c4b`.
External reservations remain 6,229+128 bytes: **19,875 total reserved bytes**,
120 more than the prior space probe. The original held-reader 8,848-byte prefix
is unchanged. The static catalog checks 32 sources with zero exceptions. The
existing sparse layout/final stack guard does not qualify combined Save/UI
placement or worst-case stack use.

The required full-directory, low-headroom and query-failure cases check native
behavior, not only the arithmetic formula. Native reads materialize ordinary
source/private spans after edits and compare every byte with an independent
flat buffer. Selected query failures retain root/tail/document state and
retry; the pending-restore and synthetic ceiling cases are rerun against this
exact binary. No source Save, hardware timing or arbitrary torn-write guarantee
is inferred.

Run these serially because fixture imports build shared service artifacts:

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vbspace.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vbref.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vbpending.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
```

These are selected native assertions; Node's imported zero-test summary is not
the case count. Reports in `evidence/` retain exact source, runner, fixture,
binary and ROM hashes. Earlier historical counts are not added as fresh reruns.

## Remaining work

This makes the first single-span edit less pessimistic; it does not solve
admission for the packed/branched working tree that follows. Tighten and review
that broader bound, measure complete workloads at equal total RAM and include
planning/verification cost, refusal rate, directory pressure and uncertainty
allowance. Do not replace enumeration with an unqualified stale allowance.
Undo-aware reclamation, lifecycle, source identity/before-images, size-changing
ordinary-text Save, all required consoles, practical hardware evidence,
independent review and controlled distribution remain open. No public bundle or
incumbent TED change is included; the full roadmap remains unfinished.

The separate [small packed-leaf extension](vleafbd.md) evaluates the same bound
for validated packed roots of at most nine spans. This candidate's original
single-span-only classification and reports remain unchanged.
