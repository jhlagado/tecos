# Expression parser callback ABI

`XPPARSE` uses callbacks to record a token span. `XPATOM` records each value
and `XPREDUCE` each operation, in reverse Polish order, into the range
pipeline's records; code is emitted afterwards, from the records. The parser
stores pending operators in a 256-byte stack. It does not build a syntax tree.

| Entry input | Meaning |
| --- | --- |
| HL | Start of readable token bytes |
| B | Byte count, 0–255 |

| Return | Meaning |
| --- | --- |
| A=0 | Expression accepted |
| A=1 | Syntax error |
| A=3 | Operator capacity or callback-contract violation |
| Other nonzero A | Callback error, propagated unchanged |
| HL/B | First unread token and remaining byte count |

Main registers and flags are scratch. The parser leaves IX, IY and alternate
registers unchanged. Both callbacks must preserve them. The parser is
nonreentrant because `XP*` variables hold the active expression state. The
complete workspace is 267 bytes.

Source, parser workspace, code and live CPU stack must be disjoint. Each span
must fit below the memory ceiling without address wrap. The parser writes its
state. Compiler callbacks write the records and bookkeeping data.

`XPATOM` receives HL/B at the primary. On A=0 it must consume at least one byte:
advance HL by exactly the decrease in B, without increasing B. The parser
validates this before updating its input position or adding a logical value. On
callback error it returns the primary's entry cursor. `XPREDUCE` receives the
operator ID in A and returns A=0 or an error. Logical depth has already been
reduced for a binary operation. Unary operations retain it. Operands have
already been recorded in source order. A callback failure stops further
reduction.

The parser consumes matching parentheses. It leaves list/statement delimiters,
an unmatched closing parenthesis and an adjacent primary for its caller. A
delimiter encountered while a primary is required is a syntax error. The
generated program performs earlier operations before a later syntax error.

| ID (hex) | Reduction |
| --- | --- |
| AA, AB, AC, AD, AE | Add, subtract, multiply, divide, power |
| AF, B0 | AND, OR |
| A8, D0 | NOT, negate |
| B4, B5, B6 | SGN, INT, ABS after the matching argument close |
| E1–E7 | Relation mask: greater=1, equal=2, less=4 |

Power is left associative and binds above negate. NOT binds below relations and
above AND/OR. Adjacent relation tokens may each occur once. Repeated tokens are
syntax errors. Function tokens sit below their own opening marker. An inner
grouping close does not apply an outer function prematurely.

Recognising an operator is separate from implementing it in a lowering callback.
General string concatenation, mixed types and relation chains need historical
type and effect checkpoints. A final generic reduction alone is insufficient.
See [dynamic semantics](dynamic-semantics.md) and the current [native INT
scope](native-int.md). The historical parser component record and its
qualification live in
[native-expression-parser.md](native-expression-parser.md).
