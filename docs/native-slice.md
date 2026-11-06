# BZ2 first native slice

This development implementation compiles numbered PRINT quoted strings, semicolon concatenation, colon sequencing and END through native BAZA.COM under TEC-OS. Editor-stream normalization first sorts/replaces/deletes numbered lines into an owned canonical temporary. Three compiler scans then validate/count, confirm layout and stream native Z80 output; runtime templates use absolute addresses. BAS-first/BAZ-fallback and explicit extensions, source-drive output, independent FCB/DMA state, unique temporary names, checked writes/closes and final rename are implemented. Changed-source CRC16/layout checks precede publication. CRC16 is a finite change detector, not collision-proof source authentication.

The compiler does not yet implement variables, expressions, numerical functions, arrays, loops, DATA, general strings or BASIC file channels. Unsupported constructs in the retained logical program diagnose the incomplete slice. This is an implementation milestone of the approved language, not a reduced replacement dialect or full compatibility claim. Historical deferred-error lowering remains required for the complete parser.

## Native build and reproduction

Prepare the external pinned harness as native-harness.md describes. Node24+ is required for the source-built development emulator. All consumed dependency source/generated/artifact hashes are frozen in test/native-inputs.json. Generate the immutable console template by native TAS, then assemble the compiler twice through native TAS/CCP:

```
node tools/prepare-console-runtime.mjs TECOS_ROOT PACKET_OUTPUT src/runtime/console.asm src/generated/runtime.inc CONSOLE_REPORT.json
node tools/build-native.mjs TECOS_ROOT PACKET_OUTPUT build/BAZA.COM BUILD_REPORT.json
python tools/run-bounded.py --limit-mb 640 --seconds 60 --report RESOURCE_REPORT.json --lock HEAVY_LOCK -- node --max-old-space-size=480 tools/qualify-native-slice.mjs TECOS_ROOT PACKET_OUTPUT build/BAZA.COM BUILD_REPORT.json CORE_REPORT.json core
```

TAS and Baza execute Z80 instructions under the actual pinned TEC-OS ROM and card/BDOS model. Host tools package already native-assembled template bytes, prepare cards, inspect results and validate evidence; they are not a host BASIC compiler. Delivered BAZA.COM needs no host tooling or external Baza runtime. The implementation uses TEC-OS function108 for status; pure CP/M2.2 portability is not yet qualified.

Private dist/BAZA.COM and dist/HELLO.COM are development artifacts, not a release. Copy BAZA.COM and examples/HELLO.BAS onto TEC-OS media, invoke BAZA HELLO and then HELLO. The compiler refuses an existing HELLO.COM; use fresh media or a new source stem rather than overwrite it.

## Executed qualification and limits

The original38-case milestone is retained as historical evidence. The current compiler is qualified in separate core and normalization groups, with counts/resources in the current Origo evidence. Failed compilation cases cover existing-output protection, preexisting temporary protection, genuine disk-full/directory-full, controlled write/close status faults, genuine missing-source rename failure, source-read mutation and the explicit slice/line limits. Cases include B:work-drive, 127/128/129-record output,255-byte physical line,256-byte refusal and smallest investigated46564-byte TPA. Source and compiler/TAS files are absent on fresh execution. Compiler binary and generated HELLO output reproduce identically.

All consumed37qualified artifacts and source/generated module identities are checked before boot. Guards check tested-path stack floors, application-origin writes and ROM/overlay violations. During normalization only, the compiler explicitly owns its bounded free-TPA index arena; the watch records actual peak writes and rejects arena access after release. Helper tests seed IX/IY/all alternate registers and flags, then verify preservation around PRINT and actual BDOS calls. Loaded RAM is hashed at entry before canaries; a changed loaded padding byte is detected despite an unchanged disk image.

Independent review found and reproduced missing footer-field checks and ignored cleanup-close errors. Both are corrected and targeted negative tests retained. Footer validation checks pointer range,magic,imageEnd==footer+10,minimum>=768 and startup identity. Cleanup retains the primary error and reports secondary source/temp/final-close failures and any owned temporary name.

Origo's original Node mem-guard cannot read ps in this executor (exit69). The Python bounded adapter is explicitly identified as an alternative sampled Linux process-tree RSS/deadline runner. Its memory/deadline failure controls terminate as137/124. Final root qualification used31.005seconds and164.141MiB sampled child-tree RSS under640MiB/60seconds;independent prior33-case run30.488seconds/164.660MiB plus5focused source-byte/TAB checks on the corrected artifact. Sampling is a lower bound,not a target TPA or hardware measurement. Full upstream-runtime suites,physical hardware and full BZ2 gates are not claimed.

Evidence,initial findings and independent recheck are maintained in Origo studies/p7-baza/evidence/bz2/. Compiler/model limits remain separate from native measurements. The compiler-size ceiling remains unset until additional complete-language components are measured.

A post-review source-format escape was corrected: READBYTE now admits only printable ASCII,TAB,CR/LF (1Ah remains textEOF). Root38cases include invalid-source-byte refusals;independent focused checks also exercise rawFFh and literalTAB. These focused checks are not misreported as an independent full38-case rerun.

## Assembly source discipline

The handwritten sources follow the pinned TEC-OS compact layout and caller
contracts; see [assembly-style.md](assembly-style.md). Native builds enforce
the original TEC-OS checker. The source-only migration preserves every
compiler/runtime symbol and production byte against the separately corrected
footer-bounds baseline. Native source includes use flat 8.3 names.

Source normalization implementation and IO/integrity limits: [source-normalization.md](source-normalization.md). Run the separate `normalization` qualification group as well as `core`; both are required for the current milestone.
