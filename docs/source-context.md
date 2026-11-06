# Native source context

Before each active supported statement, generated code records its BASIC line
and zero-based statement identifier through the shared SETSRC helper. Identifiers
restart at zero for each canonical line and advance once per nonempty statement,
not once per PRINT item or literal/newline helper call. REM emits no effects or
stamp. These are internal compiler coordinates, not new language syntax.

The generated sequence is nine bytes: LD DE,line; LD BC,statement; CALL SETSRC.
The helper is nine bytes and writes only runtime context bytes0..3. All registers
and flags survive; there is no allocation, OS call or dynamic stack reservation.
The CALL return word is transient CPU-stack use. Statements that transfer control
or terminate record their own source before the effect. Line-table addresses bind
before this prefix, so a GOTO enters the target's context update. Literal and raw
REM/DATA bytes cannot create spurious statement identities.

Runtime template metadata exports RT_CTX and RT_SRC. Exact declaration-payload,
source and template digests bind both addresses, and the optional transfer template
is regenerated against the changed console core. Generated programs remain
standalone; no host or compiler state is consulted at execution.

The console core grows336to345bytes. HELLO's PRINT and END add18statement bytes,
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
