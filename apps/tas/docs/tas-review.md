# TAS review and progress animation

Reviewed 18 November 2026, against Thorium `78c224e` (branch `work`),
TEC-OS `c02f4f1`, Origo `5b3720a`, and Baza `eee4ee6`.
This is development evidence in emulation, not hardware or release qualification.

## Prioritized findings

1. **High: publication can report success after losing the old output.**
   In [out.asm](../tas/src/out.asm#L182), `ERRCLR` deletes the previous
   diagnostic, the old output is deleted, and the result of BDOS rename at
   line 200 is ignored. [debug.asm](../tas/src/debug.asm#L868) also deletes
   the old debug file and returns the unchecked rename result. A returned
   rename refusal therefore reaches `written` and exits successfully even
   when the new final file is absent. Injecting FFh on function 23 with
   prior `T.COM` and `T.DBG` left only `T.$$$` and `T.$$D`, printed
   `T.COM written`, and returned status 0. This is separate from the three
   documented release limits. Recommended follow-up: check both publication
   results, preserve recoverable files, define partial-publication behavior,
   and clear THOR.ERR only when publication has succeeded. A checked rename
   alone cannot make the output/debug pair transactional.

2. **Medium: source-read error statuses become successful EOF.**
   [src.asm](../tas/src/src.asm#L60) treats every nonzero sequential-read
   result as EOF, including a returned disk error distinct from normal EOF.
   With `DB 42` in the first record and `RET` in the second, injecting FFh
   on the second read published only byte 42, printed `written`, and returned
   0. Includes use the same reader. The random read used to resume a parent
   at lines 538–542 is unchecked too (that path was inspected, not separately
   fault-injected). Recommended follow-up: distinguish the target BDOS's
   documented EOF and error statuses and check the resume read. This affects
   environments that return errors; a BDOS that aborts to the CCP instead
   has a different failure path. TEC-OS READSEQ routes disk faults through BADSECT; the non-EOF return
   probe is a host injection, not a claim that the default TEC-OS path returns
   FFh. No physical SD fault was reproduced.

3. **Testing gap: the ordinary host shim cannot expose publication failures.**
   [tas.mjs](../tools/tas.mjs) always succeeds at close and rename; its
   `failRead` callback returns the same status as EOF. Consequently ordinary
   success and write-failure tests cannot cover findings 1–2. The review
   probe below injects statuses into a temporary copy of the host shim,
   without changing TAS. A future error-handling repair should add explicit
   per-operation failure controls and regressions for these cases.

No repairs to these paths are included in the animation change.
Run `node tools/qualification/tas-review.mjs` to reproduce the two findings
and the hostile-console-register probe. Its JSON is evidence of the current
behavior, not a passing product-correctness gate.

## Scope and limits

The review followed every module included by `tas.asm`: initialization,
statement and operand parsing, expression arithmetic and stack guard, name
lookup, form selection/encoding, deferred field patches, arena allocation,
source/include windows, image spills and cross-record patches, HEX gaps and
checksums, driver relocation, debug writing/sorting, diagnostics and cleanup.
Focused comparisons exercised forward words, relative branches, a 45,000-byte
streamed fill, includes, service relocation, errors, and read-only targets.
This does not exhaust the instruction-form space or all arena boundaries.
The existing tests retain their form, HEX, line-boundary and mutant checks.

The THOR.ERR output-name collision, read-only work-file BDOS abort, and
full-disk/directory diagnostic loss are already documented limits, not new
findings. Name/expression restrictions, line-number wrap, and the debug format's
reserved-gap/private-owner/part-length ambiguities are documented contracts.
Origo's final release outcome supersedes the older roadmap's unfinished TAS
review summary; historical gate-tool findings were not reopened here.
Restart-vector compression was neither implemented nor prototyped.

A worthwhile later maintainability improvement is to document workspace page
and spare-room invariants with machine-checkable limits. This change retains
BSS0 at 3000h and the existing source-layout rules; the final source's DS guard
and fixed-point build still check that code stays below BSS0. The combined
`source.dat` catalog was already stale relative to current HEX sources; only
the current TAS catalog and current source83 identities were rebound here.

## Animation

Baza's current `src/emit.asm` updates through SETDMA on the first and each
eighth record, using direct BDOS function 6. TAS follows that approach after
successful source reads: `| / - \\`, each followed by backspace, every eight
records, beginning with the first. It runs across includes and counter wrap.
Cadence depends on source consumption; it is not a timer or percentage, and
long work on already-read data need not turn it. The last mark remains visible
until TAS clears it with space/backspace before its diagnostic or completion.
The existing BDOS-abort limitation can bypass TAS's cleanup, as before.

SPINSTEP preserves AF, BC, DE, HL, IX and IY. SPINCLR runs before ERROR enables
the diagnostic recorder. Both use direct console output rather than PRCH;
there is no interrupt, vector borrowing, TED option or launch-mode change.
The two host BDOS shims now support TAS's output-only use of function 6.

## Validation and measurements

- `npm run build`: TAS fixed point passed, including final record padding;
  TDB reproduced its existing 9,221-byte hash.
- `tools/build-ted.sh`: TED reproduced its existing 12,335-byte hash.
- `node --test tools/test/*.test.mjs`: **52 passed, zero failed/skipped**.
  Ten progress tests compare all files, including DBG and THOR.ERR, against
  the immutable pre-change image from `78c224e`. They cover COM, BIN, HEX,
  SVC, includes, counter wrap, output-write failure, read-only refusal,
  streamed patches and hostile console register clobbering. Chain tests
  remove the known console animation before comparing diagnostic text;
  their expected diagnostics and byte assertions are unchanged.
- TEC-OS serial console with resident shell: a 400-comment-line source
  assembled `LD A,42 / RET` to `3E 2A C9`; marks rotated and cleared.
  A matching failing source reported `BAD.ASM:401:2: operands are not valid`;
  THOR.ERR held that line alone, without animation bytes.
- Focused `ted/test/langos.mjs` **asm-round passed**: error cursor 12,
  corrected/returned cursor 13, build/run successful, no memory violations.
  A temporary adapter normalized `A:SYSTEM>` to the harness's old `A>`
  expectation and selected that case. The unadapted broad script first failed
  its BASIC prompt expectation and was stopped; the full TED suite is not
  claimed as passing. Production TED and its tests were not modified.

TAS.COM grows from **11,013 to 11,098 bytes (+85, 0.77%)**. Workspace grows
by two bytes; IMAGE and its available arena move up two bytes. The candidate
SHA-256 is `00e34db203603062c985c31ee53bdd21cb505281d388c8d64155d31cd9b6ccc4`.
`build.json` records that image.

Seven alternating old/new host runs assembled the **same current TAS source**:
61,310,606 versus 61,637,598 Z80 instruction T-states, **+326,992 (+0.53%)**,
with 262 marks. Median host execution was 0.7415 versus 0.7459 seconds
(**+0.59%**). The host shim does not charge real BDOS/terminal latency; these
are emulator/instruction measurements, not physical-board throughput claims.
The candidate emits 526 console characters for that workload, including the
final erasure. Output/debug bytes for unchanged input programs remain identical;
TAS's own artifact changes intentionally because its source changed.
