# Native read-only Save planning reference

W05 reference planner and cost comparison. `svprobe.asm` includes the native editing engine and
`saveplan.asm`; it performs no filesystem mutation. Thirteen native cases verify
the complete planning stream against an independent byte-array oracle and
assert that the entire card remains byte-identical. Existing TED is untouched.

Call after spilling the private W03 window into the accepted editing map.
`SVRESET` starts a plan; repeated `SVNEXT` returns compared 128-byte records at
`SVNEW`/`SVOLD`, their logical byte counts `SVNC`/`SVOC`, and `SVCHANGE`.
`SVCUR` advances by 128 after a successful record. `SVDONE` marks completion;
`SVERR` reports errors. `SVPLAN` runs the complete scan without host iteration.
Read failure invalidates the partial plan; restart with `SVRESET`. It leaves
the accepted document, active index and insertion tail unchanged.

On completion:

| Output | Meaning |
| --- | --- |
| `SVCLASS` | 0 unchanged, 1 stable offsets, 2 append, 3 growing shifted suffix, 4 shrink, 5 balanced-size shifted suffix |
| `SVFIRST` | First different logical byte, or FFFFFFFFh for unchanged text |
| `SVDIRTY` | Differing logical 128-byte records, including removed records |
| `SVWRITES` | Differing records intersecting the new logical text |
| `SVREMOVE` | Differing records wholly beyond the new logical EOF |
| `SVSECTS` | Distinct logical 512-byte groups intersecting planned writes |
| `SVRECS` | Compared records through the larger logical EOF |
| `SVSHIFT` | An original span appears at a different logical offset |

The planner compares actual bytes, rather than assuming every insertion span
is dirty. An insert/delete history that restores the original bytes plans
zero writes. Equal final length alone does not select the stable-offset path.
Partial logical records are exposed with SUB fill; bytes after both logical
EOFs are excluded from change detection. Offsets/counters cross 64 KiB.
Consequently the cost model separately allows canonical final-record padding
on changed Save, even if that record's logical text was unchanged. The stream
can identify whether the final output record is already in its changed set.

**These buffers are not physical before-images.** `SVOLD` contains original
logical text plus canonical SUB fill, not the source's arbitrary physical
padding, directory data or sector neighbors. Recovery must read and preserve
the real physical/file records through a separately proven protocol.

The stream's writes and logical sectors are data-only lower bounds. CP/M
allocation, fragmented mapping, source conflict validation, original-view
preservation, recovery records, close/flush and cleanup can add substantial
traffic. No measured Save time follows from these counts. `cost.mjs` now adds
allocation-rounded temporary-space, directory-entry and logical-transfer
comparisons for two explicit candidate recovery layouts. Their reservation
cost is checked through real ROM I/O; see [cost/reservation contract](cost.md).
The production estimate must follow the final proven W06 layout. Neither a
cost estimate nor successful reservation permits destructive source writes.

The source cache still represents the session's original source; this probe
does not prove that an externally modified source is safe to overwrite. A
completed Save must satisfy the W01 fresh-validation policy and retain the
original backing needed by live spans and future undo versions.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/save-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=/path/to/tas-host node experimental/ted-paged/test/native-saveplan.mjs
node experimental/ted-paged/test/save-cost.mjs build/ted-paged/saveplan.json
```

The runner retains source, binary, ROM and runner hashes, native cycles and
BDOS-call counts in `build/ted-paged/saveplan.json`. These are emulator-native
checks, not physical-board, restart-recovery or independent-review evidence.
