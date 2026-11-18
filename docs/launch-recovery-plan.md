# Parked launch, eviction and recovery design

18 November 2026. Design decisions from the subsequent discussion; not an
implemented loader/ABI or a measured ROM/RAM allocation. This records the
chosen suspend/resume approach and supersedes the tentative recommendation
to move chain parsing into the ROM CCP.

This speculative OS direction is handed off to
[Origo P3](https://github.com/jhlagado/origo/blob/777a2e3a4bc58252d9c25b11480d8af52cd90a6c/studies/p3-tec-os/drafts/eviction-continuations.md).
It is not a dependency of the active experimental TED successor.

## Program contract

Programs keep ordinary termination conventions: top-level RET with the entry
stack restored, JP 0000h or BDOS 0. Current COM launches already converge on
warm boot because the CCP pushes 0000h. The OS chooses normal completion or
recovery; programs do not select an eviction-specific exit instruction.
Normal completion still performs required machine/console/disk cleanup.

COM remains a raw CP/M image, loaded at 0100h, with no required or inferred
header. The proposed embedded execution descriptor is rejected. Do not sniff
opcodes/signatures, add a companion launch-metadata file or introduce another
executable format for this purpose.

Externalize eviction as an explicit EVICT command that can precede the target
program in a shell-submitted sequence. Provide a documented callable ROM/OS
operation for a COM that already fits and wants more working space. The former
can enlarge the loadable image as well as workspace; the latter cannot make an
otherwise unloadable image execute its own entry code. The provisional command syntax is EVICT PROGRAM arguments; the call ABI
still needs specification and costing. This is not implemented.

Baza need not grow a COM header. Its generated startup may use the callable
operation before establishing memory limits/arenas when appropriate; programs
whose images require eviction must be launched through the explicit command.
TED's run sequence can arrange that command. Preserve existing COM compatibility
and decide compatibility detection for any new runtime API separately.

## Eviction

All resident services are eligible; there is no permanently protected “I/O
service” category. Current disk access/cache and PICO/serial support belong to
the OS rather than optional residents. Optional GLCD can be removed after a
safe console transition. Any future character-LCD console service must have
a defined fallback/removal path as well.

Reuse existing ROM SVCUNL/REMOVE machinery, repeatedly removing the lowest
resident in its supported order. REMOVE returns before pages are released.
Existing non-removable/refused/busy cases stop the operation safely; eligibility
is not authority to overwrite a service that refused removal. Do not appropriate
the OS's EXPAND 1 cache or assume that removing residents exposes all 48 KiB.
The OS still reserves memory for essential state/stacks and the checkpoint.

The shell has already returned the external command to the ROM CCP before
loading. Bulk eviction/load runs from ROM with an OS-owned stack; no return
address or live continuation can refer into the reclaimed shell. Record an
actual eviction/recovery obligation outside released TPA. Partial eviction is
also recovery-relevant.

## ROM command and ordinary chain boundary

The selected spelling is EVICT PROGRAM arguments, implemented as a command
handler in the ROM CCP alongside the normal COM loader. PROGRAM names the
immediate target; it receives only its own arguments. EVICT is not a transient
COM wrapper and leaves no resident frame underneath the target. It reuses the
ROM removal primitive, records recovery state, and hands off to normal loading.
The shell retains parsing, enhanced commands and suspend/resume support.

EVICT PROGRAM ! COPY ... is one evicting launch followed by an ordinary user
continuation. EVICT ! PROGRAM is not its equivalent: the bang ends a command
and denotes a return to normal command processing, where an evicted environment
must first be restored. Do not introduce a hidden “evict the next chain piece”
mode or a tilde syntax. Define a bare/missing-target EVICT explicitly during
review; do not accidentally run an unrelated following shell command without
its environment.

Recovery is triggered by recorded actual/partial eviction, not by the presence
of a bang. A program without a following chain still needs the normal startup
environment restored before the prompt. Without eviction, bang keeps its
ordinary unconditional-continuation meaning. A following & tests the target's
result after successful recovery, never the incidental startup result.

## Two execution points in one continuation

A shell cannot call a returning EVICT routine and then continue from its own
freed code/stack. It must first submit a protected handoff, return control to
ROM, and let ROM perform eviction and launch. Keep general chain parsing and
shell built-in semantics in the shell; do not move them all into the CCP.

Distinguish the immediate external-program launch from the deferred user-chain
remainder. Before removal, the shell resolves the next launch and exports its
command/arguments and the rest of the chain with conditions/context. ROM can
use its existing one-command load/execute machinery for that target without a
resident shell. It does not need to interpret a general sequence of COPY/ECHO
and other shell built-ins while services are absent.

The order is **handoff → evict → load/run target → warm recovery/startup →
resume remaining user chain**. Do not run startup between EVICT and loading
the target: that would restore the residents whose memory the target needs.
The target must be marked consumed before entry; recovery cannot replay it.

For example, a conceptual EVICT-and-run GAME followed by COPY exports GAME as
the immediate launch and COPY as the deferred shell work. Only after GAME
ends and startup restores the shell may COPY execute. The chosen form binds EVICT to its PROGRAM argument. Behavior for
a missing target, a target that names a shell built-in, and an explicitly
requested bare evicted prompt must still be settled; do not accidentally treat these as ordinary
returns to a now-absent shell. Validate whatever can be checked before removal.

A callable eviction from a running COM is different: that caller is below the
resident allocation and can return to its own code, provided its live stack
and callback dependencies do not lie in released memory. The new ABI must
provide safe OS-stack/reentrancy handling, report refusal and expose the new
memory ceiling. Actual/partial eviction still marks recovery due at final
termination. The existing documented CCP-only removal contract must be audited
and extended for this use, not assumed to already allow arbitrary callers.

## Restore the startup environment

After an evicting program terminates, perform warm recovery and execute
STARTUP.CMD to completion before resuming the suspended user chain. The startup
file is the authority for the desired working environment, including SHELL.SVC.
Restore services named there, not a snapshot of all manually loaded residents.
Services manually installed but absent from startup are not automatically
restored. Ordinary completion without eviction need not replay startup.

Current TEC-OS runs startup after reset only: recovery replay is new behavior.
Its existing warm boot neither reloads the ROM OS from disk nor automatically
reinstalls services. A safe-recovery mode bypasses startup and leaves the ROM
prompt. Startup has a separate active execution context, so ordinary service
returns during startup continue that startup sequence rather than beginning
recovery/startup again. Do not restrict general startup syntax without a separate
decision: existing startup can contain more than service names.

If loading fails after any eviction, restore the startup environment before
returning control and retain/report the original launch error. Apply the same
rule when removal stops after some services have already been removed. If
startup/recovery itself fails, report the failure and fall back to the ROM
prompt. Do not blindly resume shell-dependent commands in an incomplete
environment. A missing file discovered before any eviction needs no artificial
recovery cycle.

## Chosen chain ownership: shell suspend/resume

Keep chain parsing, !/& conditions, scripts and enhanced built-ins such as COPY
in the shell. Do not move those into ROM merely to survive eviction. ROM
provides launch/recovery and a bounded protected continuation record.

Before eviction, export the shell's pending execution context to OS-owned RAM
outside the large program's TPA. Preserve the unexecuted command text, condition,
origin and relevant drive/user context, plus active script identity/position
when applicable. Store logical positions/relative offsets and a versioned
representation, not raw addresses into the old shell or live FCB pointers.
The existing 127-character command-line bound limits text storage; total byte
cost including script/context fields is not yet measured. History, help and
the rest of the shell do not remain resident.

While the program runs, that record survives in RAM. On termination retain its
result separately while startup executes in its own working state. Once startup
finishes, import the record into the restored shell, restore the saved result,
then resume the next pending command normally. Startup must not overwrite the
suspended user text, script position, condition, function-47 intent or result.
An explicit abort drops the chain under the existing rules. Mark the launched
piece consumed before transfer so recovery cannot accidentally run it twice;
this is an execution-state rule, not a claim of crash-proof exactly-once I/O.

The same handling covers chained shell built-ins: GAME ! COPY A:X B:X runs
COPY in the restored shell. Do not resume it as a COM merely because the shell
was absent during GAME. Preserve the existing precise BDOS 108 success/failure
classification and separator/skip behavior, not a new simplified zero/nonzero
interpretation. A load error counts as a failed command; ! can continue after
successful recovery and & is gated by the retained failure status.

TED saves source and session before submitting its current compile/run/return
sequence. Compilation failure must skip execution of the BASIC program but
still return to TED through the unconditional return portion, where THOR.ERR
positions the editor. A successfully compiled evicting program must return
through startup and then resume TED at its saved position.

## Next bounded engineering step

First specify and size the EVICT command/call ABI plus suspend/resume record
and hook/API.
Account for ROM code, protected RAM, legacy shell/COM compatibility and what
existing warm-boot initialization must preserve. Then prototype one complete
ROM-load/recovery/shell-resume path using an explicit EVICT launch followed by a tiny raw COM. This is the
enabling OS work, not a wholesale shell migration or another Baza compression
campaign. Measure before selecting the final representation.

Acceptance cases:

- RET, JP 0 and BDOS 0, with and without eviction; supported stack/bank/hook
  cleanup and correct result retention.
- Complete and partially refused eviction; absent executable, truncated image,
  read errors, memory shortage and dirty-write failures.
- Startup restores configured services, omits manually loaded extras, runs
  once, and does not overwrite suspended user state/result. Missing/failed
  startup reaches a usable ROM prompt; safe recovery skips startup.
- An evicting COM followed by COPY, plus ! and & chains and script continuation.
- TED → Baza compile → evicting generated program → startup → TED, including
  compile failure, program failure and abort, with session/diagnostic checks.
- Old COMs and non-evicting programs remain compatible; every OS call and protected continuation has bounded validation and unambiguous failure behavior.

After this foundation, proceed with TAS reliability/capacity work and the
measured disk-backed TED design. Baza remains the baseline; any generated startup call requests workspace only,
and must not be confused with pre-load eviction or a COM-format change.


## Unified command-source continuation: provisional review model

Startup and a user chain are instances of the same resumable-command-source
concept: inline text or script identity, position, origin/context and conditional
result. Keep the retained representation free of service addresses. During
environment recovery, startup is active and the user context is suspended.
Loading/entering SHELL.SVC hands the remaining startup source to the shell;
startup EOF then hands it the suspended user source. The shell may be the first
startup service; it need not be last. The current hardcoded “skip first startup
line” behavior is not a general continuation mechanism yet and must be reviewed
for replacement by explicit saved positions.

Use one command-source mechanism with a bounded active/suspended pair initially,
not two independent interpreters or an unbounded nesting feature. Protect the
user context and target result while startup runs. Distinguish NORMAL,
EVICTED/RESTORE_DUE and RESTORING (or equivalent existing startup state), so
service entries returning through zero during startup do not restart startup.
Advance/resume the user context only at startup completion, not merely when the
shell installs. A recovery failure must remain explicit and cancellable at the
ROM prompt; it cannot silently consume pending work.

The model is accepted provisionally for planning, not as a reviewed ABI. A
harder design review must check: ROM/protected-RAM byte budgets; exact lifecycle
and cancellation rules; duplicate/lost command prevention; script and function-47
interaction; precise !/& status handling; startup handoff and failure; bulk
removal refusal/reentrancy; callable-COM stack and memory-ceiling contract; and
legacy COM/shell compatibility. First implement and measure a bounded vertical
prototype after that contract, before adding unrelated shell features.
