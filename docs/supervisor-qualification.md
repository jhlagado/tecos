# Supervisor qualification

I am qualifying the supervisor before extending interactive tool ownership.
The completed baseline is `d09f825`, whose ROM used 16,252 bytes with 132 free.
Its full run exposed a missing caller-IY scope on direct loads. Restoring the
former staged-entry scope adds four bytes. Joining the single-caller image
transfer saves four, giving 16,252 used and 132 free.
Fixed workspace remains 1,480 and reference bare TPA 47,093. The registered
ROM floor, TPA and stack limits remain unchanged.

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
process, and explicitly collects host buffers before and after each case. It runs the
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

## Completed baseline and corrections

The clean `d09f825` run completed all 100 files: 1,587 tests, 1,569 passed,
18 failed and none skipped. It stayed within the 768 MB guard, peaking at
767 MB. This is a complete failed baseline, not qualification of the fix.

Fourteen failures used bare ECHO probes after ECHO moved into SHELL. A small
test-only ECHO.COM now provides argument output where no shell is installed.
Shell cases still use their built-in ECHO. The original command prefixes,
127-character input bound, exact 128-byte record case and canary assertions
remain. The COM's normal warm boot adds an expected blank between script
lines. The legacy GLCD console check uses the native CON report and DIR.

Two MON3 graphics checks exposed the missing IY restore. The direct path now
saves and restores IY around file lookup, transfer and callbacks. The same
register-parity assertions pass. The change adds two caller-stack bytes and
29 T-states per load, without changing workspace or occupied service pages.
The full stack census passes with BDOS 36/64, CCP 26/56, BIOS 18/48 and worker
22/56 bytes. Callback depth is also checked relative to actual callback entry,
separately from loader frames.

One mutation test had depended on the low staged image making graphics
workspace dirty. It now explicitly starts with nonzero RAM, preserving the
same negative-control assertions. All 58 MON3 graphics checks pass. The last
failure extracted a documentation comment from the former BIOS-entry layout.
It now reads the comment above the actual HKBI14 wrapper, retaining the same
wording assertions. No registered resource assertion has been relaxed.

The corrected startup/reset run passes all 101 checks. The MON3, stack and
command run passes all 99. Direct-loader and supervisor focused checks also
pass, including the new IY regression. These overlapping focused runs do not
replace a fresh full strict pass on the corrected checkpoint.

The attempted 48 MB heap was too small for the reset fixtures. Qualification
retains the proven 64 MB heap and unchanged 768 MB process-tree limit. Failed
and interrupted logs remain alongside the passing evidence.

## Interactive ownership work

Two new emulator checks execute unchanged tool entries with a synthetic
foreground caller, an actual return frame and immutable 0100h..2FFFh
sentinels. The TEA fixture project is at 4000h and the load bound at 6000h.
TEA opens the editor, Ctrl+Q returns on the saved caller stack and an explicit
coordinator pop then removes it. TBUG /S SUPV 0 opens stopped at a resident
entry, then Q/Y reaches normal OS warm boot while retaining its allocation.
The caller region and saved return word survive, but TBUG does not resume
the caller. An explicit OS UNLOAD then restores the prior ceiling. Both checks pass. This is not a managed invocation implementation
or proof of attaching to arbitrary suspended program registers.

These observations match the entry and exit code. TEA changes to a stack in
its external workspace and Ctrl+Q restores its saved caller SP. Opening a project also writes
project bytes at that project's origin. TBUG's confirmed Q path restores its
vectors and enters normal OS warm boot. A named COM launch uses BDOS 47 command
chaining. These protocols need separate execution checks.

The proposed next contract is in [managed service lifecycle](service-lifecycle.md).
I prefer explicit managed entry/return paths in the tools, retaining their
standalone warm-boot behaviour. A shell-hook continuation remains an untested
legacy-adapter candidate. It is not needed to justify bypassing OS flush and
recovery work.

I am keeping main, input pins and tool repositories unchanged. Independent
correctness review and physical hardware validation remain separate gates.

## Stack recovery and interrupted checkpoint

I committed the correction and interactive checks as `d793a3b`. Its full
strict run stopped during diagnostics at the unchanged 768 MB guard. Before
the stop, 33 files completed: 384 checks passed, one failed and none skipped.
The failed CON VDP trace required its existing 20-byte CCP peak; saving IY
had raised it to 22. I retained that exact assertion.

The image-transfer helper had only one caller. Its body now falls through
from the common loader, with success continuing to metadata processing and
refusal returning directly from the common loader. This removes its return
frame while preserving the caller-IY scope. It saves four ROM bytes and two
caller-stack bytes. The original CON VDP trace passes at 20 bytes. All 137
focused checks pass, including the private staged entry, direct loading,
supervisor operations and unchanged TEA/TBUG interactive exits. The measured
supervisor load is 25 T-states faster than the scoped-call checkpoint.

Host collection before each case also releases temporary assembler buffers
before diagnostic card allocation. The original 36 diagnostics pass at
699 MB under the same 768 MB guard. Fixture sizes and assertions are intact.
These results still require a fresh full strict run on the combined tree.
