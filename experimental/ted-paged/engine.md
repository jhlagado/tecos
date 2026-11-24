# PG2 native span engine contract

Experimental, nonreentrant native core; existing TED and its ABI are untouched.
This is the first editable engine slice, not completed PG2/adoption or Save.
Each descriptor is backing-kind (one byte), start (u32), length (u32). Original
spans use PG1's immutable source cache; inserted spans use an append-only file.
The index is per span, not per line or byte. W04 streams it through two
128-byte record buffers; the original 64-span RAM ceiling is removed.

Owner clarification: saved source documents must remain ordinary text files,
readable directly by TAS and other existing tools. Fixed-size blocks/sectors
are I/O and cache units, not a new document encoding. The span map and append
store are private editing state; persisting them must not make a managed
document format the required normal file. No Save is implemented yet.

For same-length replacements, dirty records can be written at existing offsets
with a recovery protocol. Byte insertions/deletions may shift the remaining
plain-text suffix; fixed-size I/O does not eliminate that work. Compare safe
dirty-sector/suffix updates against temporary-file replacement, measuring
metadata, growth/shrink handling and recovery on actual TEC-OS services.
Do not assume arbitrary truncation or atomic sector writes/rename.

All entry points return at the caller's stack address. The harness calls them
from PARK, with the prototype's stack at 3F00h. Registers are caller-clobbered.
Errors are in `EDERR`: 0 success, 1 range, 2 I/O, 3 reserved legacy capacity,
4 active/existing workspace, 5 no active editing session, 6 inserted SUB.

The [W01 text/operation contract](https://github.com/jhlagado/origo/blob/ted-paged-complete/studies/p2-thorium/stages/ted-paged/text-contract.md)
defines preserved byte/newline/EOF behavior and the requirements for future Save.
Direct insertion rejects SUB before I/O; it cannot truncate the logical document
accidentally by inserting an EOF marker. W01 native evidence adds seven cases
to the original 20, including mixed newlines, a long line and opaque bytes.

| Entry | Inputs | Result |
| --- | --- | --- |
| `EDINIT` | Successful PG1 `PGOPEN`; no active ED session or existing `EDIT.$$$`, `EDIT.IXA`, `EDIT.IXB` | Open workspace and initial original-file span; original `LENGTH` stays immutable, `DOCLEN` is the edited length |
| `EDINSERT` | `EDITPOS` u32, `PUTLEN` u16 <=1024, bytes at `PUTBUF` (5000h) | Insert before offset, including EOF; zero bytes is a no-op |
| `EDREPL` | `EDITPOS`, `DELETE`, `PUTLEN`, `PUTBUF` | Atomic logical replacement; publish neither half on failure |
| `EDDELETE` | `EDITPOS` u32, `DELETE` u32 | Remove range; zero count is a no-op; must fit completely |
| `EDREAD` | `EDITPOS` u32, `READLEN` u16 <=128 | Bytes at `READBUF` (5400h), actual count in `RCOUNT`; clipped at EOF; a failed read may return a partial prefix plus error |
| `EDCLOSE` | Active session | Close/flush workspace and source; mark session closed; keep scratch file for inspection, with no promise it can reconstruct the document |

Positions and logical lengths are wide, but this prototype explicitly rejects
documents >=16 MiB. The workspace append offset has the same limit. An engine
call cannot alias its input buffer with code, state, descriptors or read buffers.
This ABI is for controlled native probes, not arbitrary/untrusted program calls.

For an edit, stream the replacement map into the inactive index file, close
and flush it, then append newly inserted bytes to aligned 128-byte data records,
close and flush. Publish the index FCB, node count, length and append tail only
after success. The active index is never overwritten. A rejected operation
preserves its accepted map and logical document; inactive index/data bytes may
have changed. Retry reuses the uncommitted data tail and inactive index records.
This is returned-error safety, not restart or physical power-cut recovery.
Initialization/close failures and scratch lifecycle remain W09 work.

`index.asm` packs fourteen nine-byte descriptors into each 128-byte record.
Counts and scan counters are u32; two fixed-size RAM buffers replace the two
576-byte arrays. The initial original span is implicit, so opening a full card
can still succeed if directory slots exist; the first edit requiring data
space is rejected safely. Each index file grows to a descriptor high-water
mark, then reuses its inactive records. Ignore stale trailing records using
`NODES`; do not infer the map from physical file size. Index random-record
positions explicitly reject >=16 MiB. All three names are preflighted before
any workspace creation; foreign files are never deleted.

A sequential-read finger avoids restarting the index scan for every 128-byte
request. Backward/random lookup and each generation rebuild remain O(n).
This is a measured streaming reference, not a claim of efficient final index
selection. A paged tree or other bounded-RAM structure must be compared if
rebuild latency is impractical. Ordinary typing remains in W03's RAM window
until a private spill, rather than rebuilding per character.

Reclamation rule: the inactive index generation can be overwritten only because
this probe retains no undo roots. W09 must retain/archive referenced versions
before reusing them. The insertion file remains append-only; unreachable bytes
and deleted insert spans are not compacted yet. Future compaction must copy
all live and undo/block references into a separate owned store and publish
only after verification; it must never reclaim merely because current text
no longer references the bytes. Close deliberately retains owned scratch.

The range reader bounds each memory copy by the request, span end and backing
cache page/record. It relies on the retained internal PG1 implementation's
successful PGGET returning HL at the cached byte; this is not an incumbent TED
or general TEC-OS API. Any cache redesign must retain or replace that contract
and rerun the independent byte comparisons.

Resource counts include the index buffers inside the COM, not twice.
External core buffers occupy 3328 bytes (2048 original cache, 1024 input,
128 output, 128 insertion-record cache), plus a 256-byte stack reservation.
The W04 evidence records the assembled code/state size and total. Diagnostic
addresses reach 5500h for the core. W03 additionally uses a 1024-byte text
window, 512-byte load stage and 128-byte readout, reaching 5C80h. These are
sparse probe layouts, not a final editor/UI allocation.

Remaining before adoption: efficient index selection, insertion-store
compaction/lifecycle, Save, disk-backed undo, restart recovery, console
integration, hardware qualification and independent review. A 64-KiB
correctness case is not proof of unlimited editing capacity.
