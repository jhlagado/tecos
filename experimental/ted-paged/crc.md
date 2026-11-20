# Planar CRC: measured CPU improvement with an explicit RAM cost

The shared `src/crc32.asm` now defaults to a table update. It preserves the
CRC32/ISO-HDLC polynomial, serialized checksums, fresh-source scan policy and
caller interface. Existing TED and production distribution pins are unchanged.
`CRCFAST=0` selects the bitwise reference in the same binary; `CRCFAST=1` selects
the table path. Both comparison modes reserve exactly the same code/RAM.

## Layout and contract

Reserve **1,024 additional RAM bytes at 7000h–73FFh**, exclusively for four
256-byte table planes. The base must be 256-byte aligned. This range is above
the existing cold buffers ending at 6E00h and must not be used for source/DMA,
editable windows, page data, index data or UI state. It extends the diagnostic
memory span to 7400h. It is not a free buffer borrowed from another live owner.
Future layout work must preserve or explicitly relocate this reservation.

The first table-mode call constructs every entry with the retained bitwise
routine, then sets `CRCSET`. Loading the program sets that flag to zero;
initialization does not rely on old RAM after reset. Construction preserves the
caller's running CRC, input pointer and byte count. The table stays immutable
while ready. RAM/table damage and reentrant/interrupt use are not new guarantees;
callers must not overwrite the table or use its range as input.

D:E:H:L remains the raw running CRC. IX advances by the number of input bytes;
C ends zero and B ends zero; IY remains untouched. C=0 still means **256 bytes**,
not an empty update. Empty streams skip calls at the higher layer. AF is scratch.
The routine uses only its declared table/state and existing reserved stack; it
performs no BDOS calls or card I/O. Initialization of the table plus a 17-byte
update costs 0.060 emulated seconds at the illustrative 4 MHz.

The CRC slice adds 113 code/state bytes. Reserved totals at that slice, before
window/UI/undo (see [selective replay](skip.md) for later combined footprints):

| Probe | Code/state bytes | CRC table | Other external buffers/stack | Total reserved bytes |
| --- | ---: | ---: | ---: | ---: |
| Identity | 889 | 1,024 | 256 | 2,169 |
| Live Save | 13,116 | 1,024 | 6,144 | 20,284 |
| Combined cold | 15,087 | 1,024 | 7,168 | 23,279 |

The previous table-free implementation uses less total RAM. The same-binary
comparison gives both modes this new budget so the CPU strategy is isolated;
it does not claim the extra KiB is costless. At the CRC slice, the low-code fixture has
only 529 bytes before its 3E00h guard, so more engine/UI work needs an explicit
layout redesign. The high-address reservation is not yet a final editor map.

## Independent native checks and comparisons

`test/native-crc.mjs` retains 45 native cases. Raw updates use three initial CRC
states, thirteen lengths from 1 through 256, seeded bytes, all byte values and
the canonical `123456789` vector. Node zlib is the independent oracle, including
conversion between finalized and raw running CRCs. All 256 generated entries
are independently checked. Cold initialization/reinitialization, C=0, exact IX
advance, preserved IY, B/C completion, unchanged input and canaries before/after
input/table are asserted. Bitwise mode leaves table bytes untouched.

Independent machines then use identical binaries/card shapes for complete
identity and Save operations. Only the CRC mode differs. Source fingerprints,
read counts, serialized outputs, all physical saved bytes and source identities
are checked. Mutation/source/private write counts match between modes; no
validation pass is removed. Both modes include equal declared table RAM.
Initialization is included in the first capture, and occurs in prior setup for
Save. Lower ROM caches are not independently normalized; these are deterministic
functional samples, not statistical or physical hardware timing.

| Operation | Bitwise seconds at 4 MHz | Table seconds | Ratio |
| --- | ---: | ---: | ---: |
| Fresh verify, 65,537-byte text plus padding | 21.438 | 11.945 | 1.79x |
| Sparse Save, 65,537-byte text | 78.074 | 47.549 | 1.64x |
| Its explicit retirement | 3.226 | 1.858 | 1.74x |
| Dense Save, 8,192-byte text | 112.570 | 80.805 | 1.39x |
| Its explicit retirement | 26.566 | 11.907 | 2.23x |

The 256-byte raw update improves about 4.76–4.80x, with 39,234 table cycles.
Whole operations improve less because filesystem calls, scanning, metadata,
other engine work and buffer management still cost time. Identity verification
still makes 514 sequential reads including EOF in the large case. Sparse Save
still performs 1,028 sequential reads across the two full-source checks.

Retained exact source/runner/ROM evidence: `evidence/crc.json`. CRC-dependent
regressions retain their current identities in `*-crc.json`; earlier reports
remain historical. An early comparison-harness attempt was stopped when review
found its error-field address check was ineffective; the retained run fixes it
and checks actual error bytes. No interrupted attempt is counted as passing.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/id-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/js-style.dat
node tools/fmtcheck.mjs experimental/ted-paged/rc-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-crc.mjs
```

All 235 CRC-dependent native regressions pass: 17 identity, 26 original-view,
12 unchanged-Save, 31 Save, 30 cold, 36 retirement, 37 completion-record,
36 source-sector/reset and 10 allocation/lifecycle cases. The four affected
static manifests pass. The current dense 64-KiB B sample is 643.024 seconds for
Save plus 87.137 for explicit retirement, with the same 671,744-byte private
allocation peak. Its prior 893/201-second report is historical, not a same-binary
RAM-controlled pair; the paired dense comparison above uses 8 KiB.

## Scope and next work

This changes checksum CPU cost, not the number of bytes written, journal space,
source freshness, original/current-before distinction, publication order or
recovery target policy. Existing fault/reset cases must continue passing; a
speed result cannot substitute for them. New regression reports explicitly list
the additional table reservation. The earlier successful allocation/latency
baseline is retained in [group-cost.md](group-cost.md).

Eleven seconds for an unchanged large-source check and 47 seconds for sparse
Save remain practical performance problems at the illustrative clock. Dense
journal traffic remains expensive. Next compare checked scan/transfer fusion,
localized indexing and dense-save alternatives, preserving the safety contract
and accounting for their whole RAM/disk budgets. Avoid assuming exclusive source
ownership or skipping freshness checks merely to improve measurements.

W06/W07 failure and lifecycle qualification, W08 resizing, persistent undo,
required-console UI, actual hardware, independent review and controlled
publication remain open. No accepted latency target, hardware power-loss claim,
UI readiness or incumbent promotion follows from this improvement.

[Selective live record replay](skip.md) now omits identical before/after source
records while retaining complete journals, rollback and cold repair. Current
combined regressions use `*-skip.json`; prior reports keep their original hashes.

[Compact hint layout](layout.md) relocates the existing 2-KiB hints to the
cache/insert gap, reducing COM size without increasing total RAM or address
span. Current regressions use `*-layout.json`; prior footprints/hashes remain
historical. The linked window/live/cold probe is still an engine diagnostic.
