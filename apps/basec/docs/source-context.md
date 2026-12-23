# Native source context

At the start of each line, generated code records its BASIC line in runtime
context bytes 0 and 1: `LD HL,line` and `LD (RT_CTX),HL`, six bytes and 26
cycles. Later statements on the line record nothing. Only the line names an
error, and control comes back into the middle of a line only after a `RETURN`
or a `NEXT`, both of which restore the line themselves. Context bytes 2 and 3,
the statement, stay zero in compiled code. No value is live in a register where
a line starts, so HL is free. The compiler still counts the statements, and a
statement number above 255 is CAPACITY at compile time; a 255-byte line cannot
reach it. REM emits nothing.

Before this, a line's first statement was `RST 1` and the line, and a later
statement `RST 2`, the line and the statement byte. Those cost about 150 and 160
cycles through the RST vector and the helper. The helpers, SRCLINE and SRCSTMT,
are still in the console core, and the program still claims RST 1 to 5 at start
and gives them back on every exit, as docs/compact-code.md describes.

Line-table addresses bind before the line store, so a GOTO enters the target's
context update. Literal and raw
REM/DATA bytes cannot create spurious statement identities.

Runtime template metadata exports RT_CTX, RT_SRC and RT_SRS, the two entries. Exact declaration-payload,
source and template digests bind both addresses, and the optional transfer template
is regenerated against the changed console core. Generated programs remain
standalone; no host or compiler state is consulted at execution.

Historical first source-context integration: the console core grew336to345bytes. HELLO's PRINT and END add18statement bytes,
so its logical image grows391to418bytes and its file remains512bytes. At that integration milestone the compiler
was6021logical/6144file bytes:3131instructions,528stored templates,808constants,
786workspace and768reserved stack. Those are this limited slice's measurements,
not a complete-language capacity guarantee or a compiler-size ceiling.

Qualification records a context each time a program executes the line store,
checks that the statement bytes stay zero, and compares ordered source-context
events for selected multi-statement and transfer cases. Existing
whole-ROM file, memory, provenance, reproducibility and error-output tests remain
controlling. Full runtime/parser gates, including GOSUB/RETURN integration, stay
open.
