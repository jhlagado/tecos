# Seven-node admission for small packed roots

`vlprobe.asm` is a separate candidate extending the corrected single-span space
preflight. With `VSMODE=1`, `VBPLAN=1` and `VLPLAN=1`, a validated type-2 root
of height one containing at most nine spans receives the same seven-new-node
allocation bound. `VBDIR=1` retains conditional directory scan elision when no
new entry is needed. `VLPLAN=0` preserves the prior single-span-only behavior.
Every switch defaults to zero; these are optional diagnostics, not an adopted
editor policy. Comparison modes share exactly the same binary and RAM.

## Restricted bound argument

The trusted `VAEDIT` path has just checked the root with `VGET`, including its
node format, height, count, CRC and logical length. The root buffer remains
intact through `VEBUDGET`; classification does not trust a caller-supplied
unverified count. The original conservative node-ID headroom check still runs
before tightening allocation. `VSPREF` remains an internal entry point.

Start with N spans in one leaf. Each of the two byte splits can divide one
span, increasing the aggregate count by at most one. This deliberately counts
even pieces subsequently discarded by the deletion. Adding one payload span
therefore leaves an upper bound N+3, at most twelve for N≤9.

Each split stays at leaf height, writes at most two leaves and has no ancestor
path to rebuild. The payload writes at most one leaf. With coalescing, both
outer joins stay within the twelve-span packed-leaf capacity, so neither needs
the expensive edge-extraction/split/rejoin path. Each writes at most one leaf.
With reference joins, the first join creates at most one height-two branch;
the second joins heights two and one and creates at most one branch. Thus the
allocation bound remains 2+2+1+1+1=7 nodes in either join mode.

This is a conservative argument for the current frozen split/join code and
one payload span. It is not a complete AVL-tree bound or a formal proof. N=10
may permit a tighter argument, and reference joins could allow a broader leaf
count; neither is adopted here. Counts ten through twelve and every branch
root explicitly retain the original conservative allocation estimate. No-op,
whole deletion and whole replacement retain the earlier special cases.

The new `VLPACK` result identifies use of the packed shortcut; `VBTIGHT` covers
both type-0 single-span and eligible packed roots. Both reset per checked
request. An invalid `VLPLAN` rejects with range error before mutation. Root
classification is recomputed for each edit, so growth out of the eligibility
range triggers fallback rather than retaining a stale seven-node allowance.

## Native checks and comparison

**165 checks pass** against the exact new binary: 96 packed-leaf cases in
`vlspace.json`, 48 prior single-span/mixed-history regressions in `vlref.json`
and 21 restore/arithmetic cases in `vlpending.json`. The packed suite includes
72 count×join-mode×shape combinations (1–12 spans, two join modes, insert/delete/
replace), eight timing runs (four policy pairs) and sixteen further cases.
Every eligible observed edit uses at most seven nodes. Counts 10–12 stay on the
coarse estimate even where observed growth happens to be small; observation is
not a proof for every layout.

| Nine-span one-byte insertion | Prior classification seconds | Packed shortcut seconds | Additional block budget old/new | Directory calls old/new |
| --- | ---: | ---: | ---: | ---: |
| A, reference joins | 1.005451 | 1.005488 | 7 / 1 | 0 / 0 |
| A, coalescing joins | 2.363549 | 0.996997 | 27 / 1 | 257 / 0 |
| B, reference joins | 1.073158 | 1.073196 | 4 / 1 | 0 / 0 |
| B, coalescing joins | 3.968798 | 1.064623 | 14 / 1 | 513 / 0 |

Coalescing samples improve **57.8% on A, 73.2% on B**. Reference-join timing
is essentially unchanged: its coarse bound already permits directory elision.
The smaller block budget still matters independently of latency. The prepared
8-KiB-headroom card rejects the old coalesced estimate with code 9, while the
packed shortcut admits the same edit and verifies exact final bytes. Both
private files already have entries, so the tested edit also succeeds with a
full directory.

The growing-fragment history uses the single-span shortcut for its first edit,
the packed shortcut for the next four, then falls back for the remaining three.
Its complete final bytes pass. The 72-KiB scattered-span case and both
source/private backing mixtures also pass complete native byte comparison.

Code/state is **13,553 bytes**, SHA-256
`9dfdcacb1e696ef7269102850bf77bab9a53a5d65376b6da56f1b78a69b5c89f`.
External reservations remain 6,229+128 bytes, totaling **19,910 reserved bytes**,
35 more than the prior probe. The first 8,848 bytes retain the frozen
held-reader prefix. Static checking covers 34 sources without exceptions.

The matrix compares complete native reads after every tested edit against an
independent flat buffer. Fixtures here use SUB-free printable data; this suite
adds no general byte-semantics qualification. Additional
cases cover mixed ordinary-source and certified-private spans, source/private
record counts, real constrained allocation/full directory, selected returned
query failures/retry, both insertion endpoints, a branch made from packed
leaves, invalid policy, and growing fragmentation through eligibility changes.
The larger document consists of nine noncontiguous source spans, 72 KiB in
logical length; an edit grows it across the 64-KiB boundary and verifies every
resulting byte natively. Private files remain internal workspace files; no
headers or fixed-record padding are inserted into source text.

Timings count complete native `VAEDIT`, including admission, private payload
certification and index publication, excluding setup and oracle reads. They
are guest cycles divided by 4 MHz, single functional samples with warmed ROM
caches, not hardware measurements or whole-document source-Save timings.
The paired policies use identical RAM and initial logical/backing bytes.

Run serially from Thorium because fixture imports build shared service files:

```sh
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vlspace.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vlref.mjs
TECOS=../tec-os-viewer/tec-os TECOS_TAS_HOST=. node experimental/ted-paged/test/native-vlpending.mjs
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
```

Reports retain exact source/runner/fixture/ROM/binary hashes. Earlier reports
remain historical identities; Node's imported zero-test summary does not count
these explicit native assertions. The old candidate sources and fixtures stay
unchanged, enabling earlier comparisons to be reproduced at their identities.

## Limits and remaining work

This extends efficient admission through some early fragmentation; it does not
solve admission for larger trees. Full directory enumeration still occurs when
the current estimate needs a new entry. There is no stale cached filesystem
allowance and no physical block reservation. The same-media, nonreentrant,
sole-allocator/dense-private-file contract and supported pinned DPBs remain.
Free-space upper-bound validation, arbitrary DPB corruption, external sparse
modification, media replacement and physical power failure are not qualified.

The sparse layout/final stack guard does not qualify combined Save/UI memory
placement or worst-case stack use. W04/W05 production admission stays open,
as do undo-aware reclamation/lifecycle, fresh source identity/before-image and
size-changing ordinary-text Save integration, required consoles, practical
hardware performance, independent review and controlled distribution. Existing
TED and public bundles stay unchanged; this does not complete the roadmap.
