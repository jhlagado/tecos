# Pinned platform investigation

TEC-OS `962853f499f05faf281f6cdff1deca8959f58c2b`; Thorium `3d16b30cb8ed7deccc0a8b0b04f1b961e29f5689`. No dependency pin or source in those projects is changed by BZ1.

| Fact | Inspected evidence | Design implication |
| --- | --- | --- |
| TPA ceiling read dynamically | Thorium src/tas/EQUS.ASM TPATOP=6; MAIN.ASM START loads (TPATOP), sets SP and subtracts STACKSZ | Never hardcode starter-card ceiling |
| Published TPA 0100h..B9A3h, 47268 bytes; four 8MiB mounts ceiling B6E4h, 46564 bytes | TEC-OS docs/memory-map.md, generated from published ROM hash fa63989b65d1e7e7a07f45e2a2b33e52f785d74216a3fde38af86b2d913f302d | Static published configuration, not a fresh boot measurement; budget at smaller ceiling and probe actual (0006h) |
| Classic native stack precedent | Thorium EQUS.ASM STACKSZ=400; MAIN.ASM STKLIM gives 64-byte safety margin inside reservation | Precedent only, cannot prove Baza stack bound |
| Source reader has 1024-byte window and 44-byte include frames | Thorium EQUS.ASM WNPAGES=4, FRAMESZ=44; SRC.ASM window/record reader | Borrow bounded I/O principles; Baza needs no include stack |
| Forward refs are not relocation | Thorium EQUS.ASM PENDSZ=11, PADDR/PKIND/PFILE/PLINE/PCOL; SYM.ASM undefined symbols own pending chains | Model 11 bytes/ref as a comparator, not a binding Baza layout |
| Image competes with symbols | Thorium SYM.ASM ALLOC compares falling HEAPLO against rising PTR; DATA.ASM defines workspace | Separate compiler liveness from runtime image capacity |
| Close mutates directory extent metadata | TEC-OS src/cpm/bdosfile.asm FNCLOS/CLOSEFCB/CLOSEDIR, lines 250–335; src/cpm/bdosrec.asm NEXTEX/FCBEX | Keep full FCB; do not accept only A=0 as close success |
| Extent crossing needs real filesystem tests | TEC-OS test/cpm22.test.mjs first two tests write 128/130 records, directory-full retries and cold-visible directory bytes | Test 16384/16512-byte output, close/reopen/warm boot, not stub-only writes |
| Publication gap in reference | Thorium src/tas/OUT.ASM OUTCLOSE ignores rename result after deleting old file | Do not reuse publication routine verbatim; Baza refusal/temporary protocol in runtime contract |
| ROM native interface is versioned | TEC-OS src/abi.asm emits TNA,5,1; src/abi.inc dispatcher at C008h | Initial BASIC uses BDOS; graphics/sound remain deferred |
| Toolchain environments differ | TEC-OS package.json debug80-runtime 0.3.3, atom-z80 0.3.7; Thorium package.json runtime 0.2.0; tools/build-tas.sh self-assembly | Don't assume harness APIs identical or rebuild all using newest runtime |

Thorium build.json records TAS.COM 10295 bytes, SHA256 45c0cf054c089163b18d40d9d009715d01a691ffee1c797a61333c3fb7963bd2. Published artifact/hash not independently downloaded/rebuilt here. Its source is a useful size reference, not an estimate proving BASIC fits in 10295 bytes. TEC-OS GPL-3.0-or-later in package.json; inspect dependency LICENSE/provenance before copying any code. BZ1 copies no implementation. Historical source has no established redistribution licence here.

Shell Git access failed at proxy:8080; Deno unavailable. GitHub connector verified all four private repositories and writable permissions. No TEC-OS full suite, native compiler run, historical ROM run or official Deno separation command is reported as passing. Full baseline qualification is a blocking prerequisite, not converted into a documentation pass.
