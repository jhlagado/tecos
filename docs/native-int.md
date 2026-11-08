# Native INT expressions

The compiler lowers INT(expr) in numeric LET/PRINT expressions through a
selectively included exact-floor helper. INT returns f32, without signed16
narrowing: INT(32768) is32768 and INT(-32768.5) is-32769. Integer-variable
storage and Boolean conversion remain separate, unimplemented frontend work.
General typed/string function arguments remain pending their historical error
checkpoints. The approved complete language contract remains controlling.

The shared helper source is split without duplicating instructions. FLOORENT
contains the8-byte floor entry; FLOOROPS contains113bytes of calculation/store.
F32FLOOR includes both as one121-byte closure, with zero static workspace. The
full259-byte conversion closure includes the same bodies at their old positions;
its complete native fixture remains byte-identical (SHA256
`27ee7549bdecd8e9f892b7406d45d4cdab8592ea28d792463b4a05a2b74e92d3`).
The full fixture again passes6,763cases, and the selected121-byte closure passes
2,447floor cases, including finite exponents, random raw values, invalid/FTZ
inputs, unaligned spans, atomic failures and ABI/stack/memory guards. Observed
helper stack use is8bytes; there is no shared scratch or allocation.

Seven native TAS builds identify the three absolute address words, encode them
in four metadata bytes and compare complete bound bytes at three independent
origins. Seventeen host metadata controls reject source/include/payload/class,
export/layout/hash and workspace drift. These are build-time bindings of fixed
library code, not general relocation or a runtime loader.

Math flag8 selects floor after any binary-core scratch and before tagged
expression slots. Flags12..15 retain the common expression group and optionally
binary/unary groups. The native compiler writer binds floor self/quantity-hook
addresses through the existing checked stream callback. A CALL receives the
already rooted four-byte numeric payload; floor changes neither tag nor live
root depth. Input is read and validated before any result byte is stored.
Error hooks retain the current BASIC source context. The readonly source-watch
range now covers941carried math instruction bytes, including the121-byte floor
closure, plus65metadata bytes. None may execute or change in the compiler.

At this INT increment the reproducible compiler had SHA256
`16114721e7c56ad8c09170bf1c771cbd99f7438fe800ace44b19a1029fa8df81`:
14,720file/14,482logical bytes. Growth from SGN/ABS is256file/227logical bytes:
221instructions (including121carried floor),4metadata and2compiler workspace
bytes for the selected floor output address. The full partition is10,053
instructions+925templates+1,162constants+1,574workspace+768reservedstack.
The130-byte debug receipt and108record padding bytes are outside logical
allocation. The current compiler is in [size-account.md](size-account.md), and
its ceiling is Origo P7's BZ-23.

INT-only runtime inclusion saves138code bytes against copying all259conversion
bytes; it adds no runtime static workspace. The persisted `PRINT INT(-1.2)`
example is1,940logical/2,048file bytes, with flags14 (unary negation plus floor)
and one live numeric slot. Fresh execution prints-2 without compiler/source.
Fifteen host mutation controls check its complete selected prefix, bound floor
words, root initialization, flags and entry; they do not replace actual native
execution or claim new emulator runs.

Final qualification includes15native groups with385observations/368distinct
scenarios,317fresh standalone output executions and51expected compiler failures.
All49qualified formal cases pass among233active (21.03%);184remain unqualified.
These are case counts, not effort or full compatibility. INT/GOSUB execution and
error context, an unreached valid INT prefix, source limits and real callback
clobber/write failure are covered. Compiler observed stack remains46bytes; the
2,048-line/256-scalar fixture peaks at31,122 below46,820 (15,698margin). HELLO
remains418logical/512file bytes and byte-identical. The full-language/hardware
gates remain open. Native receipts, resource reports and independent review are
retained in Origo P7 evidence/bz2/int-language-*; ordinary Git publishes updates.
