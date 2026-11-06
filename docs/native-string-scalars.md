# Native literal-backed scalar strings

BAZA now compiles implicit/explicit LET for scalar string variables, assignment
from a quoted literal or another scalar string, and PRINT of those variables
alongside the existing literal/semicolon/colon forms. Canonical identity remains
the first two alphanumerics plus kind, with selected ASCII case/space/TAB rules.
The historical cruncher still recognizes reserved keywords inside spellings:
LETTER$ begins with LET and names TER$, rather than introducing a modern opaque
long-name rule. Scalars and arrays remain different namespaces.

String values use the approved three-byte descriptor: length at+0 and little-
endian pointer at+1..2. Cells are static image data, initially all zero. Literal
payloads are immutable inline image bytes. Assignment copies value descriptors,
so changing A$ after B$=A$ leaves B$ pointing at its original immutable value.
Empty descriptors are canonical length0/pointer0. This module set has no dynamic
string/evaluation/heap consumer and requires no collection or extra installed
runtime. Concatenation, arrays, functions and numeric expressions remain explicit
incomplete-slice refusals, not a changed final language or GC architecture.

Reserved identity handling is kind/namespace sensitive. ST$ and longer aliases
such as STUFF$ are ordinary scalar strings. TI$ and longer canonical aliases
such as TIMER$ receive the approved compile-time UNSUPPORTED PLATFORM FEATURE.
TI% and TI$ arrays do not become scalar timer exceptions; those currently receive
the relevant unimplemented numeric/array refusal. Full status/time/array policy
remains controlled by the approved contract.

After normalization, the retained eight-byte editor extent supplies exact4N
line capacity. STINIT releases that index, gives the first4Nbytes to the line
map and initializes the remaining owned TPA as the eight-byte symbol table.
The intervals cannot overlap. Pass1 inventories canonical keys; later scans
only look them up. No moving compiler-row pointer is retained across insertion.
Runtime descriptor addresses are payload bindings, not compiler arena pointers.

The compiler appends one zeroed three-byte cell per frozen symbol after the
fall-through exit and before the footer. Pass2 binds those addresses after code
sizing, and pass3 checks each binding while emitting the same layout. Source
code references can therefore precede a variable's eventual address binding.
Forward BASIC lines and variable bindings remain separate fixed-width concerns;
no complete output image, AST, PRL bitmap or installed runtime is introduced.

Each active statement retains its nine-byte context prefix. Literal assignment
emits14bytes plus payload: store length/pointer and jump over inline data.
Descriptor assignment emits12bytes; PRINT variable emits10bytes loading the
cell and calling the existing counted console helper. Literal pointers are
compiled-image addresses; source-buffer or compiler-table addresses never enter
the output. An empty PRINT value returns before dereferencing its zero pointer.

Existing GOSUB/RETURN startup still assigns otherwise unused free TPA to control
frames. Static cells and immutable literals are included in imageEnd, so they
are excluded from that arena. No new allocator consumer is enabled by this
increment. Sharing future dynamic strings/evaluation/arrays with live control
frames still needs its explicit lifetime design/calibration.

Measured compiler allocation is7606logical/7680file bytes:4246instructions,
925stored templates,839constants,828workspace and768reserved stack; file adds
34development receipt bytes and40padding bytes. The20symbol state/scratch bytes
inside CODEEND are classified as workspace, not instructions. HELLO remains
418logical/512file bytes, byte-identical. No compiler-size ceiling is selected.

The combined2048line/256string-scalar fixture passes in the46564-byte TPA.
Normalization peak is7606+16384=23990bytes, leaving22574; semantic tables use
4*2048+8*256=10240bytes after normalization is released. Generated program is
28774logical bytes and all256runtime values are checked. Compilation takes
799508790Tstates with an explicit1billion observation allowance, not a latency
SLA. This is current-slice evidence, not a full-language capacity guarantee.

Native qualification snapshots actual compiler symbols at warm boot, checks
sorted immutable keys and frozen contiguous cell addresses, verifies all image
cells initially zero, then executes fresh COMs without compiler/source. Runtime
snapshots check expected values, canonical empties and pointers before mutable
cells; write/stack/provenance checks remain active. Independent execution and
fresh historical outputs qualify additional alias, keyword, maximum-line and
cross-TPA examples. Full numerical/string/array/file and260case gates stay open.
