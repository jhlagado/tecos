# Native source context

Before each active supported statement, generated code records its BASIC line
and zero-based statement identifier through a shared helper. Identifiers
restart at zero for each canonical line and advance once per nonempty statement,
not once per PRINT item or literal/newline helper call. REM emits no effects or
stamp. These are internal compiler coordinates, not new language syntax.

A line's first statement is `RST 1` (`CF`) and the 16-bit line, three bytes; a
later statement is `RST 2` (`D7`), the line and the statement as a byte, four.
Both forms are absolute, so a statement entered by a jump, a `RETURN` or a
`NEXT` records its own line and statement. The helpers, SRCLINE and SRCSTMT,
read the inline bytes and return past them. DE and BC receive the line and
statement; HL, AF, flags, index and alternate registers survive. They write
runtime context bytes 0 to 3 and borrow the RST's return word on the CPU stack;
there is no allocation, OS call or additional stack reservation. A statement
number above 255 is CAPACITY at compile time; a 255-byte line cannot reach it.
The program claims RST 1 to 5 at start and gives them back on every exit, as
docs/compact-code.md describes.
Statements that transfer control
or terminate record their own source before the effect. Line-table addresses bind
before this prefix, so a GOTO enters the target's context update. Literal and raw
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

Qualification observes the actual native source-recorder entry and return,
checks exact context values and register/flag preservation, and compares ordered
source-context events for selected multi-statement and transfer cases. Existing
whole-ROM file, memory, provenance, reproducibility and error-output tests remain
controlling. Full runtime/parser gates, including GOSUB/RETURN integration, stay
open.
