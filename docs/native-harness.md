# BZ2 native harness preparation and scope

The first harness uses the pinned TEC-OS whole ROM, real CCP/BDOS/BIOS code, SD card model and published starter filesystem. It does not trap BDOS to host file operations. Host CpmVolume writes prepare input cards and inspect persisted results; native TAS and test programs execute every actual file operation through the ROM.

Inputs are frozen in test/native-inputs.json: TEC-OS962853f, Debug80 Runtime3e535de (package0.3.3), all source Git blobs and generated-runtime hashes. The runtime is prepared from external source using Node24.22.1's built-in TypeScript transform and type-only import elision; no CPU/machine instruction semantics are patched. This is a source-built harness, not a claim to reproduce the npm package's distribution hash or pass its complete suite. External GPL sources/binaries remain external; no dependency source is vendored into Baza.

Retrieve Origo studies/p3-tec-os/evidence/ks48-strict-successor-result/complete-output.tar.gz (Git blob100c8cae1e10d2ab267d9ddd2176b833f0634e58;SHA25652c8d0314ad6f1e160327eda9480a60928e07412ae6f2d4f5f20d37bff113494) from the reviewed packet. Extract with safe tar handling; verify all37artifact hashes against its manifest and the independent pinned ROM/TAS hashes. Materialize pinned TEC-OS host/tools/lib sources and format/format.json externally; copy packet build/dist directories into that working root. Materialize pinned runtime src/package/license externally and run:

```
node tools/prepare-debug80-study.mjs RUNTIME_SOURCE RUNTIME_SOURCE/dist
```

Link its package at TECOS_ROOT/node_modules/@jhlagado/debug80-runtime, then:

```
node tools/probe-tec-os.mjs TECOS_ROOT PACKET_OUTPUT REPORT.json
```

The harness validates every consumed source blob, generated module and working ROM/map/card/TAS identity before boot. A changed ROM is deliberately rejected. Probe builds a source twice through native TAS.COM invoked by the CCP, compares padded COM bytes, removes TAS/source and runs the output on a fresh TEC-OS instance. Capture stdout, real-BDOS calls, cycles and ROM/overlay write violations. This calibrates harness operation; it does not compile BASIC, qualify physical hardware or close the full native gates. The earlier strip-only preparation failed on TypeScript parameter properties; transform mode is required, with its generated hashes frozen. No validation guard was bypassed.

`tools/setup-native.sh WORK PACKET` performs these preparation steps in a
clean directory with Node 24.22.1 and prints the `TECOS_ROOT` and
`PACKET_OUTPUT` arguments that `build-native.mjs` and the `qualify-*`
tools take.
