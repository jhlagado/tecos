# TDB local-coordinate follow-on

This is a proposed source/profile map, not an executed witness. The accepted
paired build69757e29 established byte, relocation, generated-input and raw-global
parity. It did not record complete private declaration owners or D8 coordinates.
A TAS/TED comparator pass cannot close that separate part of this migration.

The accepted stages are under
/workspace/scratch/thorium-tdb-preservation01/{baseline,candidate}/build/tdb.
They assembled bodies at0200h,0300h and9400h, then the loader at0100h. Their final
retained BODYORG.ASM/bodyorg.asm contains9400h. It must not be reused and called
an0200h profile. Earlier origins remain in their actual listings and raw SYMs.

Two maintained source units need mapping:

- The body reads18 maintained source files plus generated bodyorg.asm. Exclude
  loader.asm and reloc.asm from that text closure. Baseline preserves original
  uppercase names. Current uses the frozen approved tdb/src namespace.
- The loader reads the generated combined loader.asm and sizes.asm as text
  parts. Its three INCBIN payloads are binary inputs, not extra text parts.

The generated loader is exactly the maintained loader bytes, one LF and the
maintained reloc bytes. Seal and verify that concatenation separately for each
side. Map offsets below the prefix length to loader.asm. The separator LF has
no maintained declaration. Map offsets at or after prefix-length+1 to reloc.asm by
subtracting prefix-length+1. Keep actual combined-file coordinates in the raw
capture and derived maintained-source coordinates alongside them. Do not replace
the captured part or guess ownership from the source boundary.

Use the exact five generated inputs from the accepted stage/profile:

| Logical input | Bound content |
| --- | --- |
| bodyorg.asm | Actual ORG for the selected body profile |
| sizes.asm | Verified driver constants, including bodyLen7894,varLen288,mapLen987,patches9,resident8182 |
| patches.bin | Verified18-byte vector-offset payload |
| body.bin | Verified7894-byte body prefix of b0.bin |
| bitmap.bin | Verified987-byte relocation bitmap with1004 marks |

Preserve baseline filename case and current lowercase names. Bind all source and
binary rows before/after. Text parts alone do not attest the three binary-open
operations. Join their sealed payloads and the actual INCBIN-emission ranges,
or add a separately reviewed public-reader receipt if that narrower missing
fact is needed. Do not call an invented binary part a captured native part.

The existing public CLI profile is generic: start0,capacityFFFFh. Its materialised
body base is0200h/0300h/9400h and loader base0100h. That differs from the current
TAS/TED collector's fixed cpm22 profile. A new closed TDB collector profile and
its input mapping need source review; the frozen15-file collector is unchanged.
Do not silently change its target or relax its complete source-part predicate.

The first useful next collections are the0200h body and0100h combined loader,
each baseline/current and off/on. They provide eight bounded jobs for the two
source units. They do not directly observe local coordinates at0300h/9400h.
The complete non-waiver offer covers all three body profiles plus the loader,
16 single-unit/side/mode jobs. A reduction to one body profile needs a reviewed
origin-only/source-activity mapping proof; byte and global equality alone does
not supply it. No automatic queue or execution is proposed here.

Every job retains the same observer caps, pinned core/runner and
120second/600MiB tree/450MiB heap/wait0 envelope. Off/on share an identical
private runner. Raw declarations, owner epochs, complete project/parts,
generation/layout/D8 and actual source/binary bindings remain retained. The
before/current comparison must cover locals, multiplicity, native order and
actual regenerated coordinates as well as the already matched globals.
