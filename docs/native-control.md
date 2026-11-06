# Native GOSUB and RETURN

The current compiler lowers GOSUB/RETURN through the selectively embedded
control module. A program containing either form selects the345-byte console
core,183-byte transfer/error helper and397-byte control module. The latter is
19startup bytes plus the reviewed378-byte control-frame component. GOTO-only
programs omit control; HELLO omits both optional modules. Selection is fixed in
pass1, conservatively including retained unreachable statements.

After validated console startup, CTRLBOOT obtains the old stringHigh, which is
the reserved CPU-stack floor, and imageEnd. This current module set has no
heap/evaluation/dynamic-string consumers: literals remain immutable image data.
Startup transfers the otherwise unused [imageEnd,cpuStackLow) interval to the
control arena, sets stringHigh=imageEnd, calls CTINIT and enters compiled BASIC.
Thus imageEnd=dynamicLow=stringHigh=controlLow<=cpuStackLow remains valid. This
policy is conditional on this module set; mixing future heap, evaluation,
strings or FN consumers requires explicit partition/lifetime design and native
calibration before those modules are enabled. No fixed frame count is chosen.

GOSUB_PUSH receives HL continuation and DE BASIC source line through CALL/RET.
It reserves the entire seven-byte tagged frame before mutation and grows upward
in its checked arena. BASIC nesting does not consume the CPU stack. RETURN
receives no payload and returns the nearest GOSUB continuation in HL; generated
code jumps there. Existing frame helpers validate visited extents and descending
links, discard intervening FOR frames and refuse unsupported FN barriers. FOR/FN
compilation is still open, rather than implied by the component's tag checks.

Each statement first records its source context. The GOSUB body is eighteen
bytes: load continuation, load line, CALL push, then the fixed nine-byte GOTO
body. Continuation is the first byte after this body. A push therefore happens
before a missing/invalid target faults, preserving allocation-error precedence.
Three compiler scans use identical widths for known, forward and missing lines.
A valid RETURN emits CALL RETURN-helper then JP(HL), four bytes after context.
A malformed RETURN suffix emits deferred SYNTAX before inspecting frame state.

GOTO discards its entire physical tail. Historical GOSUB saves a text cursor
before its decimal target; RETURN finds the first unquoted colon in that tail.
The compiler scans the saved transient token suffix with that rule and emits
its continuation. Raw bytes after REM stay raw; they are never recognized again
as keyword spellings. Forms needing unimplemented statement/error lowering
remain honest compiler refusals, including raw REM-tail text that later becomes
a RETURN continuation. This is not full historical dynamic-error qualification.

Empty or partial arenas are valid startup states: the first GOSUB reports OUT
OF MEMORY if seven complete bytes are unavailable. RETURN without an active
GOSUB reports RETURN WITHOUT GOSUB using the current source context. Diagnostics
use the existing approved complete-line framing, exit status1 and warm boot.
CTERROR remains a private prefix/line adapter; the frozen public RAISE ABI is
not replaced. Ordinary END may terminate with unreturned GOSUB frames.

Generated control capacity is floor((cpuStackLow-imageEnd)/7). A recursive native
case reaches6503frames, then OOM with no outside writes or partial reservation;
that observed fixture leaves two unused bytes. It is not a product-wide minimum
or bound. Exact startup fixtures with0,6and7free bytes exercise the smaller TPA.
CPU-stack use is measured separately from frame capacity. No separately installed
runtime, compiler residency, host parser or relocation bitmap is required.

Template packaging runs native TAS twice. Source digests bind CTRLBOOT and the
frame library, core/transfer digests bind dependencies, and exact payload digests
bind every constant and byte row. Module entry addresses can alias a GOTO-only
application entry, so qualification identifies control inclusion using the full
397-byte native template digest, not the entry pointer alone.

Boundary source fixtures contain about41KiB source and45789..45796logical
program bytes. They take605.2million compile T-states under pinned TEC-OS; the
initial400million-cycle harness allowance failure is retained. Each fixture
runs separately with an explicit1billion-cycle observation allowance and the
existing60second/640MiB host guard. This is not a selected compile-time ceiling.
