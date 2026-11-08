# DBE-53 finite native discriminator plan

The allocated product change is one `jr stPast` after stDb1's `ld a,1`.
No decoder, loader, ABI, pin or other instruction changes. The predicted
encoding180A and conditional resident8184 remain unmeasured. The previous
8182-byte resident reading is historical. Preserve the inherited8192-byte
assertion in this narrow test without changing any wider stage decision.

## Required source and build inputs

Build the exact baseline17d5b0439b4add7ab09e009cb44d0c719a5c09b5 and the reviewed
candidate in two isolated fresh roots. The baseline must reproduce the saved
list2.before.asm source hash. Each root uses its own original tools/build-tdb.mjs,
tdb-asm.sh and pinned Atom505cee164816845e78f3549ad16a138eeb596f0e closure.
Do not run both builders in a shared build/tdb directory. Do not invoke the old
P5 test suite or its import-time buildProduct side effect.

Retain every body0200/body0300/bodyRelocated binary, listing and SYM, generated
body, bitmap, patches and sizes, plus loader source/listing, TDB.BIN, TDB.COM,
stdout/stderr and builder figures. The eventual bundle's exact role names are
in run.mjs. Its mandatory roles support machine input and inline invariants.
All other raw build outputs remain mandatory retained inputs even when the
runner does not parse them. The full external inventory must bind them.

The product builder already checks the command-buffer overlap, equal source
build lengths, page deltas, zero variables, vector patch bytes, arena patch and
full relocation to the computed resident origin. Preserve those checks. The
runner repeats the resident, bitmap, relocated-byte, variable-tail and loader/COM
checks on bound artifacts. It checks the predicted180A branch and BODYLEN+2
with unchanged VARLEN. Independent review must join the complete build outputs,
all offsets/patches/sizes and the sole source insertion. Passing the finite
runner alone does not establish all build or retained-input obligations.

COM growth is not presumed to be two bytes. Bitmap length, symbol addresses,
patch offsets and generated loader operands may change. The old DBS6-G5
zero-difference comparison is retained at its old inputs. It cannot accept
this intentional repair.

## Historical machine inputs

Use TEC-OS814bc441440d866cfa5d0f177ad5b4792c51f640 with ROM SHA256
6fa88ae5f7769205ca3144e3f361306fc34cd352327cd2bf39687e769cc85794 and its matching
D8 symbols. The exact historical machine source includes a DS1302 edge shim.
Preserve it. Its source closure is host/machine.mjs, tools/lib/container.mjs,
cpmfs.mjs, format.mjs, bytes.mjs and format/format.json. The machine imports
six debug80-runtime0.2.0 entry paths. Its complete203-regular-file package
closure is815878 bytes at this source preparation. Node and ELF/provider
closures still need a reviewed execution binding.

The source DATA export lives externally in the review packet. No pinned ROM
was found among the22 local tecos.rom files hashed during preparation. No
matching symbol artifact is asserted. Source export is not native readiness.
A separate historical-ROM build offer must bind that exact source commit,
build provider and complete outputs, then compare the ROM hash and bind D8
before any test offer can become ready. A mismatching build remains a failure.
Do not substitute the current TEC-OS ROM or transfer its ABI/KS40 evidence.

The future bundle must hash all historical modules, format data and the entire
runtime package before any dynamic subject import. The complete external
closure inventory must establish transitive completeness and exact package
resolution under that exported root. Importing the historical machine applies
its existing DS1302 prototype patch. This occurs only within the eventual
single test process. No historical module is imported during source preparation.

## Cases and expected endings

Both builds use the same fixture bytes and machine/provider context. Each case
boots a fresh serial machine with a single G1M SYSTEM volume. Only its user COM,
TDB.COM and, for CUT only, CUT.DBG are present. No user fixture is executed with
G or T. Startup listing output is kept separately from explicit command slices.

- DB53 begins DD00C9 with no DBG. `L $100,2` gives two0100 DB$DDDB statements in
  the baseline. Current gives one0100 DB$DD and0101 NOP. `L ,1` remains0100 in
  baseline and reaches0102 RET in current. Exact statement bodies are asserted.
- CUT begins21341200. Its matching version1 DBG has origin0100, end0104,
  sum0067 and NEXT at0101 in a code region. `L $100,1` gives a doubled DB$21 in
  baseline and one DB$21 in current. `L ,1` remains0100 in baseline and reaches
  labelled NEXT at0101 in current. A missing/mismatched DBG cannot supply the
  expected boundary failure because it would decode the three-byte LD instead.
- OK begins00C9 without DBG. Both builds list0100 NOP and0101 RET, then0102 NOP
  from zero record padding. Statement lines must match between builds.
- WIDE begins213412C9 without DBG. Both list0100 LD HL and0103 RET, then0104
  NOP from padding. Exact ordinary statement lines must match between builds.

All eight sessions must Q back to the CCP. A missing prompt, memory violation,
wrong statement address/body, failed source/native invariant or unexpected
exception fails the candidate. It never counts as the required baseline defect.
No assertion output is accepted as native proof without independent actual
result/retention review.

## Retention, bounds and inactive command

The fixed future command shape is:

    /usr/bin/node --max-old-space-size=450 /workspace/thorium/tdb/test/dbe53/run.mjs BOUND_BUNDLE.json FRESH_OUTPUT_DIRECTORY

This is not an allocated or ready command. The exact future bundle, input seal,
Node/runtime/ELF closure, outer collector/guard/meter sources and fresh paths
must be frozen and reviewed before root allocates anything. Current template
ready and actualAuthority fields are false. No input artifact is fabricated.

The runner spawns no process. Eight machine instances run sequentially within
one Node actor. Each session's machine state becomes reclaimable after its
record is saved, while runtime GC controls actual reclamation. Input artifacts,
full stdout/serial output and records remain charged to the same Node process.
MAX_CYCLES80000000 applies to each API phase, including each character wait in
historical type, not to the whole command. It is a software discriminator bound.
The output-length check follows each command. Neither is a physical cutoff or
a proof of whole-job completion. External120s includes env, imports, all sessions,
reporting and tail. Output collection and the independent resource meter must
still cover all normal/failure paths under unchanged total600MiB, Node450MiB,
wait0 and complete retention. No measured cost is inherited from another job.

The runner retains command text/output, full BIOS and serial output, cycles,
violations and per-session outcome. Its summary remains acceptancefalse. A
preflight/import failure can occur before an output directory exists, so the
outer collector must retain bounded stdout/stderr and actual exit/wait status.
Unexpected later failures retain the current session and summary when I/O
succeeds. An output/archive failure remains a failed incomplete ending, never
a normal price candidate. Whole input/fixture/source/runtime retention is an
outer-offer obligation.

Builds and the test may need separate allocations to fit a fully priced normal
wait envelope. There is no new actor count or price claim in this inactive
packet. Do not claim a combined command fits before pricing its exact complete
actors and I/O tail. Root alone allocates any execution. DBE-53 remains open.
