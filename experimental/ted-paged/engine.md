# PG2 native span engine contract

Experimental, nonreentrant native core; existing TED and its ABI are untouched.
This is the first editable engine slice, not completed PG2/adoption or Save.
Each descriptor is backing-kind (one byte), start (u32), length (u32). Original
spans use PG1's immutable source cache; inserted spans use an append-only file.
The RAM index is per span, not per line or byte, and has a fixed capacity.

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
Errors are in `EDERR`: 0 success, 1 range, 2 I/O, 3 descriptor capacity,
4 active/existing workspace, 5 no active editing session, 6 inserted SUB.

The [W01 text/operation contract](https://github.com/jhlagado/origo/blob/ted-paged-complete/studies/p2-thorium/stages/ted-paged/text-contract.md)
defines preserved byte/newline/EOF behavior and the requirements for future Save.
Direct insertion rejects SUB before I/O; it cannot truncate the logical document
accidentally by inserting an EOF marker. W01 native evidence adds seven cases
to the original 20, including mixed newlines, a long line and opaque bytes.

| Entry | Inputs | Result |
| --- | --- | --- |
| `EDINIT` | Successful PG1 `PGOPEN`; no active ED session or existing `EDIT.$$$` | Open workspace and initial original-file span; original `LENGTH` stays immutable, `DOCLEN` is the edited length |
| `EDINSERT` | `EDITPOS` u32, `PUTLEN` u16 <=1024, bytes at `PUTBUF` (5000h) | Insert before offset, including EOF; zero bytes is a no-op |
| `EDDELETE` | `EDITPOS` u32, `DELETE` u32 | Remove range; zero count is a no-op; must fit completely |
| `EDREAD` | `EDITPOS` u32, `READLEN` u16 <=128 | Bytes at `READBUF` (5400h), actual count in `RCOUNT`; clipped at EOF; a failed read may return a partial prefix plus error |
| `EDCLOSE` | Active session | Close/flush workspace and source; mark session closed; keep scratch file for inspection, with no promise it can reconstruct the document |

Positions and logical lengths are wide, but this prototype explicitly rejects
documents >=16 MiB. The workspace append offset has the same limit. An engine
call cannot alias its input buffer with code, state, descriptors or read buffers.
This ABI is for controlled native probes, not arbitrary/untrusted program calls.

For an edit, first construct the replacement map in the staging table and
check its capacity. An insert then writes only newly inserted bytes, in aligned
128-byte records, closes and flushes. Publish map, length and append tail only
after success. A rejected operation preserves the accepted map and logical
document. Failed append/close/flush can leave unreachable working-file bytes;
retry reuses the uncommitted tail. This is error-return safety, not an atomic
disk transaction or power-cut recovery. Persistent metadata and recovery belong
to PG3. Initialization and close failure/recovery need more qualification.

The range reader bounds each memory copy by the request, span end and backing
cache page/record. It relies on the retained internal PG1 implementation's
successful PGGET returning HL at the cached byte; this is not an incumbent TED
or general TEC-OS API. Any cache redesign must retain or replace that contract
and rerun the independent byte comparisons.

There are 64 descriptors in each of two maps (1152 bytes total), two 1-KiB
original-cache slots, a 1024-byte input buffer, 128-byte output and 128-byte
working-record cache, plus code/state and a 256-byte stack reservation. The COM
already contains both maps: do not add descriptor bytes again when counting
the COM's footprint. Code/state plus external buffers and stack total 7242
bytes for the retained PG2 baseline 3658-byte COM (the W01 guard adds 24 bytes).
The sparse diagnostic address layout
reaches 5500h; this is not the final editor layout or screen/UI budget.

Remaining before adoption: fragment scaling/reclamation, buffered local edits
instead of a synchronous disk commit per keystroke, deliberate text/SUB policy,
safe full export/replacement, undo, recovery, console integration and independent
review. A 64-KiB correctness case is not proof of unlimited editing capacity.
