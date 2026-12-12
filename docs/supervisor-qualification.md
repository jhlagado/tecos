# Supervisor qualification

I am qualifying the supervisor checkpoint `d4bc947` before extending interactive
tool ownership. No production bytes have changed during this qualification work.
The ROM remains `4c2e3f4fc9d08a90a7348e7b37079066c9bc65c39b802bbcca7f4b3233c3fa44`,
16,252 bytes used and 132 free, with fixed workspace 1,480 and reference bare
TPA 47,093 bytes. The registered ROM floor and TPA checks remain unchanged.

## First full-suite attempt

The guarded serial run completed 33 of 100 test files, reporting 385 tests:
383 passed, two failed and none were skipped. The two failures were stale
checkpoint expectations. `devices.test.mjs` still expected ABI minor 7 and
`commands.test.mjs` expected the previous ROM census, 16,166 used and 218 free.
I updated those derived figures to ABI 6.8 and 16,252/132. I did not change a
resource bound or service behaviour.

The process-tree guard stopped the next file, diagnostics, at 785 MB against
the 768 MB limit. Its large host card buffers are outside Node's heap limit.
This is an incomplete strict run, retained under
`build/direct-service-inputs/qualification-d4bc947/`.

## Memory-bounded runner

`tools/qualify.mjs` starts a fresh Node process for each test file with
`STRICT=1`. Each process loads `node:test` directly, avoiding an extra launcher
process, and explicitly collects completed cases' host buffers. It runs the
original fixtures and assertions and records each file's exit status, counts
and full log. The output directory must be empty, preserving earlier evidence.

For example:

```sh
NODE_OPTIONS=--max-old-space-size=64 node tools/qualify.mjs build/qualification/run-name
```

I also run this command under the local process-tree memory guard at 768 MB.
The heap setting alone does not limit external buffers. File arguments after
the output directory select focused checks. With no file arguments, all
`test/*.test.mjs` files run serially.

The runner's focused proof covers devices, diagnostics and commands. All 79
checks pass with no skips, peaking at 701 MB for the complete process tree.
The same checks also pass under the Node CLI test runner. Original card sizes,
byte comparisons, failure inputs, guest timeouts and registered bounds are
preserved. This focused result does not qualify the remaining suite.

## Interactive ownership work

I will next execute unchanged tool entries with a protected live caller and
observe the actual return destination. TEA changes to a stack in its external
workspace and Ctrl+Q restores its saved caller SP. Opening a project also writes
project bytes at that project's origin. TBUG's confirmed Q path restores its
vectors and enters normal OS warm boot. A named COM launch uses BDOS 47 command
chaining. These protocols need separate execution checks.

The next adapter must preserve warm boot's flush and recovery work. The
existing shell LINE hook is a candidate for arranging a normal resident
continuation command after that work, rather than bypassing WBOOT. This is a
design candidate, not an implemented or tested continuation mechanism.

I am keeping main, input pins and tool repositories unchanged. Independent
correctness review and physical hardware validation remain separate gates.
