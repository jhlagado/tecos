# Native source context

Before each active supported statement, generated code records its BASIC line
and zero-based statement identifier through the shared SETSRC helper. Identifiers
restart at zero for each canonical line and advance once per nonempty statement,
not once per PRINT item or literal/newline helper call. REM emits no effects or
stamp. These are internal compiler coordinates, not new language syntax.

The current generated sequence is seven bytes: CALL SETSRC followed by a
16-bit BASIC line and a 16-bit statement identifier. The helper reads those
inline words and advances the return address past them. It is nineteen bytes,
ten more than its former implementation, while saving two bytes at every site.
DE and BC receive the line and statement just as the former caller-side loads
did; HL, AF, flags, index and alternate registers survive. It writes runtime
context bytes0..3 and borrows the existing CALL return word on the CPU stack;
there is no allocation, OS call or additional stack reservation.
Statements that transfer control
or terminate record their own source before the effect. Line-table addresses bind
before this prefix, so a GOTO enters the target's context update. Literal and raw
REM/DATA bytes cannot create spurious statement identities.

Runtime template metadata exports RT_CTX and RT_SRC. Exact declaration-payload,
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
