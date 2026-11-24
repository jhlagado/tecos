# Reuse captured logical length during source open

The separate `vfprobe.asm` compares the original three-pass open with an
optional two-pass path in the same binary and RAM. `VFMODE=0` is the reference
and default; `VFMODE=1` borrows the logical length already found by the initial
fresh identity capture, avoiding the separate `VAOPEN` logical scan. Initial
capture and final full physical source verification both remain. Incumbent TED,
original provider code, earlier source/fixtures and public bundles are unchanged.

## Permission and publication ordering

`VOOPEN` captures a valid policy before `IDCAP`. After successful capture it
arms `VFARM` only for this invocation of `VAOPEN`. The new `vfappend.asm` is a
copy of owned append whose source scan calls `VFSCAN` instead of `VTSCAN`.
`VFSCAN` consumes the permission immediately, requires the canonical source FCB
pointer, valid identity-ready/OK flags, matching user/drive/name and the existing
24-bit logical-length domain, then copies `IDBASE+8` to the normal scan result.
It does not reconstruct length from physical allocation or ignore the first SUB.

Without this single-use permission, it performs the original real source scan,
even if the global policy is enabled. Thus raw `VAOPEN` retains its existing
behavior and cannot accidentally reuse an old identity capture. `VOOPEN` also
clears permission after the call, including failures before the scan is reached.
Changing the policy mid-open does not change the captured choice.

After private append initialization, the same `OVINIT` still freshly verifies the
entire physical source against the initial identity, checks source binding and
logical length, and only then establishes original backing and arms the read
provider. Padding after SUB is part of physical identity. A reused length is not
proof the file stayed unchanged, nor permission to omit the final verification.
The internal `VFFINAL` label gives the fixture the same final code path for
staged competing-write checks; it is not an application resume/lifecycle API.

A failed final identity read is surfaced by the frozen provider as context code
6, with `IDERR=2`; a changed/corrupt returned identity has `IDERR=3`. Both refuse
provider activation. Initial capture I/O still returns code 2. Existing partial
initialization and private-file retention behavior is preserved; this work does
not turn failed open into an automatically reusable/cleanable workspace.

## Native checks and equal-RAM measurement

**101 cases pass** against this exact binary: 58 open/guard/comparison cases
in `vffuse.json` and 43 enabled-provider regressions in `vfview.json`. The latter
use the optional path and preserve original/edited complete 64/128-KiB streams
and retained roots across two controlled physical-source versions. The comparison
matrix checks complete native views through 256 KiB, including NUL/high-bit,
first-SUB, trailing physical data and physical-EOF semantics.

| Source logical length / EOF form | Reference seconds | Optional seconds | Full identity record reads, both modes | Extra logical-scan reads old/new |
| --- | ---: | ---: | ---: | ---: |
| 64 KiB, physical EOF | 38.603607 | 24.178567 | 1,026 | 513 / 0 |
| 128 KiB, SUB | 77.023158 | 48.101690 | 2,052 | 1,025 / 0 |
| 256 KiB, SUB | 154.020723 | 96.047894 | 4,100 | 2,049 / 0 |

Each full-identity total includes two physical passes and their terminal EOF
queries. The optional path is about **37.4–37.6% faster** for these larger
profiles. Initial and final identity totals are unchanged; only the redundant
logical scan disappears. The prior bridge's 64-KiB sample included SUB; use
this table's same-input pairs rather than comparing unlike physical lengths.
Empty-SUB open changes 0.393547→0.385308 seconds, and the 129-byte partial case
with trailing physical data changes 0.440506→0.418288 seconds.

Timings are complete `VOOPEN` guest cycles divided by 4 MHz, including both
identity passes, private initialization and provider activation, excluding
setup and subsequent oracle reads. They are single functional samples, not
hardware latency distributions or source-Save timings. Each pair starts from
an equivalent fresh fixture; lower ROM caches are not independently normalized.
CRC table mode is enabled and its existing RAM is charged to both modes.

Code/state is **13,182 bytes**, SHA-256
`39cad3cbd9e3e04e098be55a127a9bdd0ca8dae0c8f77372be984c88dd264323`.
External reservations remain 3,413+2,048+128 bytes: **18,771 total reserved bytes**,
121 more than the prior bridge. Every policy in this comparison pays the same
footprint. The sparse hint/CRC/writer-buffer layout and 512-byte stack remain;
no window/admission/journal/UI code is linked here. Static checking covers
42 sources with zero exceptions. Older original/provider sources remain intact.

The remaining **24/48/96-second** larger-file opens still reject practical
adoption on these measurements. Continue profiling identity/transfer cost and
consider stronger ownership or transfer designs with the same safety contract;
do not declare the open-performance problem solved by this improvement.

The initial/final scan counts are asserted separately from the skipped scan.
Tests use SUB-free physical EOF, empty/partial files, NUL/high-bit bytes before
SUB and physical data after SUB. Each accepted matrix case reads the complete
logical stream natively and compares it with an independent physical-file-derived
byte model. The enabled-provider regressions retain old roots and accepted edits
across controlled source overwrites, current identity refresh and further edits.

Selected initialization errors prove that borrowed permission cannot survive
failed probe/create/close/flush. Other cases cover invalid/missing identity
metadata, wrong FCB, invalid policy, one-use consumption, raw-open fallback and
captured policy changes. Faulted or corrupt returned final verification reads
still refuse. Staged native writers change text, insert an early SUB or change
only padding after SUB between capture/private initialization and the shared
final code path. Both policies reject all three actual physical changes.
These staged checks are not a concurrent-filesystem or arbitrary media-change
qualification of the whole public operation.

Run serially from Thorium because fixture imports build shared service files:

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vffuse.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vfview.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
```

Reports retain exact source, runner, fixture, ROM and binary identities. Earlier
reports keep their historical identities and are not counted as current reruns.
Node's imported zero-test summary does not count the explicit native cases.

## Limits and next work

Two complete physical source passes remain. No new source-generation/ownership
primitive has been established, and CRC is not cryptographic authentication.
Reusing the first scan's length does not change the exclusive-source, fixed-name,
same-media diagnostic contract. Preserve freshness and data checks when exploring
faster transfer paths, combined scanning or ownership alternatives; measure
complete accepted open and eventual Save rather than a selected inner loop.

The sparse memory/stack guard is not a final combined Save/window/UI layout or
worst-case stack proof. Current-state journal/rollback, size-changing Save,
provider-error handling within active retained scopes, session lifecycle/undo,
reclamation, required consoles, practical hardware evidence, independent review
and controlled distribution remain open. This slice does not complete the
roadmap or provide a source Save command.
