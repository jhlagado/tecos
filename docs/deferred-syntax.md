# Deferred syntax faults

Malformed END suffixes, invalid assignment initials and a closing parenthesis
where PRINT requires an item or statement boundary now lower to a runtime
SYNTAX fault. They do not become compiler refusals. Unreached faults remain
harmless, and already emitted PRINT effects occur before the diagnostic.

DEFSYNT is entered by a compiler tail jump with no helper return frame live.
It selects the shared transfer/error module and emits the existing nine-byte
fault transfer using FFFFh. The active source context identifies the BASIC
line and statement. Fatal transfer discards the remaining physical line;
this does not implement general parser recovery or future DATA extraction.

These checks admit no new valid expression forms. Numeric assignments and
numeric type errors remain explicitly unimplemented. Other unsupported
expressions still receive incomplete-slice refusal rather than invented
semantics. Full deferred grammar qualification remains open.

The compiler adds 26 logical instruction bytes, reaching 7,632 logical bytes.
Record rounding absorbs this increment: BAZC.COM remains 7,680 file bytes.
Programs using a new fault site include the 183-byte shared error module
unless already selected, plus the nine-byte site and existing source stamp.
Valid HELLO bytes remain unchanged.

The `syntax` native harness group runs HELLO and ten historical-derived
regressions in `test/deferred-syntax-cases.json`. Error framing follows the
approved target contract. They cover partial output, unreachable errors,
missing assignment names and malformed END/PRINT. Formal control-corpus
qualification now reaches 22 matching cases; two numeric LET cases remain
blocked. This is separate from the independent adversarial review.
