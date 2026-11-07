# Compact source validation

The source folders are `tas/src/`, `ted/src/` and `tdb/src/`. The 71 assembly
and include files use lowercase 8.3 names. `source83.tsv` records their origins
and current identities, including the renamed demo project descriptor.

The static checker passed all 55 positive and negative controls. The actual
TAS manifest passed for 22 files and the TED manifest passed for 27 files.
The complete source manifest reported five missing generated TDB inputs:
`bodyorg.asm`, `sizes.asm`, `patches.bin`, `body.bin` and `bitmap.bin`.
It reported no other faults. The TDB build must produce those inputs before
the complete input check can pass.

These checks cover text layout, names, recorded declarations and include links.
They do not establish assembled-byte or symbol equality. Native preservation,
fresh build outputs and semantic comment corrections remain separate work.
Historical results retain their original inputs.
