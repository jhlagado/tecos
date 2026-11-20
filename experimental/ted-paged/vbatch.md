# Whole-path barrier comparison for the isolated index

The localized candidate now has opt-in `VBMODE=1` batching for `VREPL`, alongside
`VBMODE=0` per-node reference behavior. Both strategies are present in the same
binary and reserve the same RAM. Default remains the reference mode. Public
leaf/branch builders still commit individually; no existing editor/Save code,
user-file format, incumbent TED or distribution pin changes.

This is still exact-leaf metadata replacement, not general splicing, a complete
byte-backed editor, a source Save optimization or a selected production index.

## Publication invariant

After validating the old path, specification and whole-path ID budget, batching
opens a separate writer FCB. Old-path reads use the original read FCB while the
writer appends provisional new nodes. Attempted IDs remain monotonically
consumed. Each new image has the same self ID, metadata and individual checksum
as in the per-node reference. No older record is overwritten.

The operation then:

1. Closes/flushes the writer once, checking both results.
2. Reopens and reads every new record from the first reserved ID through the
   final ID. Existing node checks validate checksum, identity and shape.
3. Compares an operation-wide expected/readback digest over the ordered **first
   124 bytes of each node** before allowing RAM `VROOT` publication.

The expected digest is accumulated before writing. It excludes the individual
CRC field: concatenating complete fixed-size CRC codewords can have a fixed
residue and would not prove the intended payloads came back. A dedicated test
substitutes altered readback data with a valid individual checksum; publication
must still refuse. CRC32 remains accidental-integrity detection, not adversarial
authentication. The per-node reference retains its exact 128-byte readback
comparison; batching uses individual checks plus the expected payload digest.

`VBACT` / `VBPHASE` track staging and verification; public reentry is busy while
these phases are active. Provisional `VRESULT` values are internal until the
public operation returns success. Failure drains best effort, clears phase/
provisional result state and freezes mutation while retaining the old root.
An old root can still be read through checked operations. This is a conservative
live API rule, not a qualified retry or restart/ownership protocol.

Node-ID capacity for the complete path is checked before the writer opens.
Document lengths/reference offsets remain u32 with the same <16-MiB limits;
the node store still has 65,534 possible handles. No root registry is persisted.

## Same-binary/RAM native result

`test/native-vbatch.mjs` prepares independent native machines with identical
320-fragment trees and card shapes. Only `VBMODE` differs. Thirty-two seeded
variable-length replacements check the entire old file prefix unchanged,
independently decoded complete span lists and byte-identical resulting node
files across both modes. The phase observer requires the old root throughout
staging/verification and verifies every new node is read back before return.
The successful sequence crosses a private-file extent boundary.

| Median over 32 replacements | Per-node reference | Whole-path batch |
| --- | ---: | ---: |
| Emulated seconds at 4 MHz | 2.119082 | 1.564162 |
| Native cycles | 8,476,326 | 6,256,648 |
| Explicit flush calls | 9 | 1 |
| Node-record writes | 9 | 9 |
| Node-record reads | 26 | 26 |

Median time falls about **26.2%** in this controlled candidate workload. Tree
setup, oracle checks and COM load are excluded. Lower ROM caches are not
independently normalized; these are deterministic functional samples, not
statistical/hardware latency. Fewer flush calls are not a claimed physical
sector-write upper bound. Nodes and retained history occupy identical bytes;
this does not reduce their space growth. The historical old-engine 1.938-second
result is a different workload/budget and cannot rank this candidate against it.

The current probe is **2,370 bytes** plus 256 node-buffer, 96 path, 1,024 CRC and
256 stack bytes: **4,002 reserved bytes** in either mode. This adds 398 code/state
bytes over the first candidate, including 51 bytes of writer/digest state.
The same standalone arenas apply; combined-engine integration still needs a
separate disjoint layout and shared-code accounting.

## Failure evidence and limits

The 53 batch checks include the 32 paired replacements plus:

- Writer-open failure; refusal/returned error before and after first/last staged
  write; old-parent read failure during staging; writer close and flush errors;
  first/last verification read errors; damaged and valid-but-unexpected readback.
  All must actually trigger. The accepted root and physical old prefix survive,
  phase flags clear, and uncertain mutation freezes.
- Six selected actual CMD24 data-sector old/new prefix cuts during appending in
  a sector shared with older records. The accepted physical prefix and RAM root
  remain unchanged. Named source sentinel bytes remain unchanged too. These
  tests do **not** import a guessed root, resume an aborted call or prove cold
  session recovery, directory tearing, allocation/controller behavior or hardware
  power loss. New private nodes can remain orphaned/unvalidated after a cut.
- Complete-path ID exhaustion refuses before new writes/flushes/root mutation.

The 47 per-node candidate checks pass on the same binary, including shape/u32,
retained-root, full-space, foreign-file, actual private-node damage, invalid
reference and context cases. The seven-file static manifest passes. Shared
native fixture and both runners have exact recorded identities. Early fixture-
refactor/pre-effect-stub failures were corrected; interrupted/failed attempts
are not counted. The published source is checked by the retained final runs.

Retained evidence: `evidence/vbatch.json` and `evidence/vindex-batch-ref.json`.
The shared helper is `test/vfixture.mjs`, whose hash is included and checked.
Existing engine files did not change and remain on their separate qualification
baseline. These are native/oracle checks, not independent human review.

```sh
node tools/fmtcheck.mjs experimental/ted-paged/v-style.dat
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vindex.mjs
TECOS=/path/to/tec-os TECOS_TAS_HOST=$PWD \
  node experimental/ted-paged/test/native-vbatch.mjs
```

## Next gates

Compare packed multi-span leaves/higher fanout and sector-alignment choices to
reduce node count, reads, writes and retained-root growth. Then implement general
splitting/deletion/joining/balancing and a byte-backed adapter with equivalent
complete-operation equal-RAM measurements against the existing engine. Persistent
root/undo registry, safe compaction, creation/media ownership, source Save/
recovery integration, required-console UI, hardware, independent review and
controlled distribution remain open. The public document stays ordinary text.

[Packed leaf comparison](vpack.md) now supports up to twelve descriptors per
leaf in the same binary/RAM, reducing measured path traffic and retained-node
space. Current candidate reports include `*-pack-ref.json`; older metrics and
footprints retain their original identities. General splicing/integration stays open.
