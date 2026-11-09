# Runtime and emitted-code ABI proposal v1

> This is the BZ1 design proposal, kept as a record. The built runtime departs from it in places: for example the context words are laid out as `src/runtime/console.asm` gives them, and DEF FN calls link their frames from context word 4. The sources under `src/runtime` are authoritative.

> Approved under BZ-14; see [approval.md](approval.md). The selected package supersedes historical pending-approval labels and alternative recommendations below. Estimates and unexecuted qualification remain explicitly unmeasured.

> Selected representation: owner-approved f32 (BZ-12). [numeric-contract.md](numeric-contract.md) defines its arithmetic/adapters and explicitly pending numerical-profile choices. All layouts below use four-byte values; no historical f32 ABI remains normative.

BZ-14 authorizes native implementation under this contract. Console/startup/error and transfer modules are now measured; remaining runtime budgets stay model allocations until their implementations are qualified. See native-slice.md for implemented scope.

## Image and startup

0100h contains JP startup. Fixed runtime routines follow, then user native code, constants, line-address/debug map and DATA, then initialised descriptors. The final 10 logical image bytes are footer: +0..3 ASCII BZ01, +4..5 logical imageEnd (exclusive CPU address including footer), +6..7 minimum dynamic bytes, +8..9 startup address; startup has an absolute pointer to footer, validated before reading the remaining fields. All pointers absolute little-endian; f32 values are little-endian. A .COM has no relocation loader requirement. Round file bytes up to 128, pad zeros; startup uses logical image-end, not padding, for heap floor. Check address additions before wrap. No compiler memory, source files, token dispatch loop, external interpreter or bank switching is available to a generated program.

Startup reads word at 0006h for exclusive ceiling, validates image and requested space below it, saves initial DMA convention, copies needed command data, initialises variables/DATA/FN/RNG and stack. Set SP below ceiling with a guarded CPU stack; normal exit resets DMA to 0080h and jumps 0000h. Never jump a ROM warm-boot address. Runtime calls BDOS 0005h with C function, DE parameter; caller saves all live registers except documented results. OS may use its private stack but caller return words still need space. No graphics/native ABI dependency is introduced.

## Storage layouts

| Record | Offsets (bytes) | Lifetime/ownership |
| --- | --- | --- |
| f32 | 0..3 little-endian binary32 | Canonical finite four-byte profile; see numeric contract |
| i16 | 0 low, 1 high two's complement | % variable only; convert on load/store |
| string descriptor | 0 length u8; 1..2 pointer u16 | Empty pointer 0; byte data immutable |
| compiler symbol (model) | 0..1 canonical name; 2 kind; 3 flags; 4..5 runtime offset; 6..7 auxiliary | 8 bytes, compiler only, not historical variable layout |
| scalar runtime cell | descriptor by type in statically assigned slot | Zeroed at startup/CLR; distinct array slots |
| array descriptor | 0 type; 1 rank; 2..3 data pointer; 4..5 allocated bytes; 6..(6+2r-1) inclusive bounds u16 | Header 6+2r, heap data count product(bounds+1) × element size |
| DATA item | 0 kind quoted/unquoted; 1..2 next item pointer; 3..4 BASIC DATA line; 5..6 payload length; 7.. payload | Original field bytes for runtime conversion/errors; read-only image |
| line map | 0..1 BASIC line; 2..3 machine entry | Sorted; emitted only where required for diagnostics/dispatch |
| GOSUB frame | 0 tag=1; 1..2 previous frame; 3..4 continuation; 5..6 source line | 7 bytes in separate checked control arena |
| FOR frame | 0 tag=2; 1..2 previous; 3..4 variable address; 5..8 limit; 9..12 step; 13..14 loop entry; 15..16 source line | 17 bytes; scope search stops at GOSUB |
| FN frame | 0 tag=3; 1..2 previous; 3..4 continuation; 5..6 parameter address; 7..10 saved value | 11 bytes; checked before any parameter mutation |
| evaluation slot | 0 tag (0 f32,1 str); 1..4 value (string uses 1..3, 4 zero) | 5 bytes, explicit bounded evaluation arena |

All pointer regions obey imageEnd <= dynamicLow <= stringHigh <= controlLow <= cpuStackLow < ceiling. Check reservations in wide arithmetic BEFORE any writes. The model's allocations do not prove this runtime fits.

String literals can point into immutable image; dynamic strings allocate downward. Numeric/array data grows upward. Compact GC visits every live scalar/array string descriptor, evaluation temporary and saved FN root; adjust descriptors after moving data, never retain a raw dynamic pointer across an allocating call. Empty descriptors canonicalised. Descriptor aliasing is allowed but copying collection must preserve shared contents, including slices. Do not free an aliased payload on assignment; collect unreachable data. Concatenation reserves complete result after overflow check, roots both inputs and intermediate before any collection. Collect once on failed request, then OUT OF MEMORY if still unavailable. Never move code, DATA or static literals. CLR removes dynamic objects/roots and zeroes static scalar cells while preserving currently executing native continuation; resets control frames and DATA.

## Register interfaces

All calls use CALL/RET; IX/IY and alternate register set preserved by runtime helpers. AF/BC/DE/HL destroyed unless declared result; no helper uses machine stack as an unbounded BASIC stack. Error paths do not return. Before each allocating/effectful helper, generated code records BASIC line and statement id in runtime context, roots live values and checks arena room. No raw compiler-side address is emitted.

| Entry family | Arguments | Result/effects |
| --- | --- | --- |
| NUM_LOAD / NUM_STORE | HL cell, A type; DE f32 buffer | Copy/convert value; store traps before mutation on range error |
| NUM_UNARY / NUM_BINARY | A operation id; HL left/result f32; DE right f32 | Selected f32 rounding; trap uses current BASIC line |
| STR_CONCAT | HL result descriptor; DE left descriptor; BC right descriptor | Result rooted before possible GC |
| STR_LEFT / STR_RIGHT | HL result descriptor; DE source descriptor; C count u8 | Copy substring to new immutable payload |
| STR_MID | HL result descriptor; DE source descriptor; B start (1..255); C count | Copy substring; omitted count=255 |
| ARRAY_REF | HL descriptor; DE vector of rank u16 subscripts; B rank | HL element address, A type; implicit allocate if needed |
| PRINT_VALUE | HL rooted slot | Stream bytes, update column; no expression evaluation |
| INPUT_VALUES | HL target vector with type/address, B count | Prompt/retry historical contract; no unrooted temporary strings |
| DATA_READ | HL target cell, A type | Advance runtime DATA cursor; trap at historical conversion point |
| CONTROL_PUSH / NEXT / RETURN | Dedicated distinct entry for each frame format, HL frame payload | Checked control arena, resulting continuation HL |
| FN_CALL | HL definition slot, DE argument f32 | Save parameter root/frame; native function entry; f32 result in designated result buffer |
| MEMORY_READ / WRITE | HL CPU address; E byte for WRITE | A byte for READ; validate before WRITE |
| RAISE | A error id | Uses current line, diagnostic, cleanup, warm boot |

The shared ABI completion below fixes family operation IDs and layouts. Before each Z80 body, attach its clobber/stack/cycle contract and measure it; no argument layout may be guessed. Runtime language semantics remain controlling.

## Compiler disk protocol

Independent 36-byte FCBs for source and temporary output; own 128-byte DMA buffers. Initialise every FCB before open/make, preserve returned EX/S2/CR/allocation state across sequential calls. Reopen source from freshly initialised FCB at each pass, never zero extent bookkeeping midway. Open/make/close success A=0..3, FFh failure; sequential record success 0, nonzero error/EOF differentiated by function. Keep DMA under compiler ownership and set it before each record call. All I/O failures are diagnostics, not successful EOF.

Refuse existing final output before make. Choose unused private temporary basename BZ000000.$$$..BZ999999.$$$ by probing; never delete another run's stale file. If exhausted, fail. Stream records, check every write; close and check it; recheck final name absent; rename using separate rename FCB and check result. No delete-old-output step. If final appeared meanwhile or rename fails, report failure and preserve temp name as recovery evidence (or delete only a temp owned by this run after reporting cleanup failure). No success text until successful close AND rename. Source closes checked on all exits. Failed cleanup is a secondary diagnostic; original error retained. Fatal BDOS read-only/media errors may warm boot without returning: old final remains untouched, temporary may survive; no atomicity/power-loss guarantee. This also defines collision/recovery behaviour and why historical overwrite policy is not copied.

## Shared ABI completion

Operation IDs: unary 0 NEG,1 ABS,2 SGN,3 INT,4 SQR,5 LOG,6 EXP,7 SIN,8 COS,9 TAN,10 ATN,11 NOT. Binary 0 ADD,1 SUB,2 MUL,3 DIV,4 POW,5 AND,6 OR,7 EQ,8 LT,9 GT,10 LE,11 GE,12 NE. Any other ID is an internal compiler error, never user-controlled dispatch. Numeric inputs/result buffers may alias left/result; right must remain rooted until return. Helpers round at each reference operation boundary.

Replace packed STR_SLICE by three entries: STR_LEFT and STR_RIGHT take HL=result descriptor, DE=source descriptor, C=count u8; STR_MID takes HL=result descriptor, DE=source, B=start (1..255), C=count. Compile omitted MID length to C=255. Conversion/range checks occur before entry. STR_CONCAT takes HL=result, DE=left, BC=right descriptor; output descriptor may alias either input but root old contents before collection. NUM_LOAD reads HL cell into DE f32; NUM_STORE reads DE f32 into HL cell, A type 0=f32,1=i16,2=string invalid for numeric entry. All f32 argument/result buffers are exactly 4 bytes.

INPUT target vector: B entries, each5bytes: +0 type0=f32/1=i16/2=string; +1..2 native target-resolver entry (0 for static); +3..4 static cell address. A nonzero resolver executes when that target is reached, returns HL cell address/type in A and leaves its side effects visible. HL points to vector in compiler-generated runtime scratch and resolved string targets and current field are roots. PRINT_VALUE receives five-byte evaluation slot. ARRAY_REF index vector is B little-endian u16 entries, source order; descriptor bounds in source order, linear index i0 + (b0+1)*(i1+(b1+1)*(i2+...)) (first index varies fastest). DATA item kinds 0=unquoted field,1=quoted field; next pointer at +1..2 links across interspersed native code, source BASIC line at +3..4, payload length at +5..6 excludes delimiters, payload begins +7. DATA cursor is an address or zero at end. FN definition slot is 7 bytes: +0 active flag; +1..2 native entry; +3..4 parameter f32 cell; +5..6 definition line. FN_CALL argument in DE f32; result in the context's NUM_RESULT four-byte field. Definition updates slot only on execution. Context fields in fixed order: currentLine u16, statementId u16, dataCursor u16, controlTop u16, evalTop u16, heapLow u16, stringHigh u16, imageEnd u16, ceiling u16, column u8, errorId u8, NUM_RESULT f32, RNG_STATE u32 (28 bytes total; sequence pending approval). Every context offset follows from this order and no hidden host pointer exists.

Concrete control entries: GOSUB_PUSH takes HL=continuation and DE=source line, returns no value; FOR_PUSH takes HL=pointer to 14-byte payload (variable u16,limit f32,step f32,loop entry u16,line u16), copies to 17-byte frame; NEXT takes HL=variable address or zero for innermost, returns HL=loop entry or zero when complete; RETURN returns HL=continuation. Function parameter/result/continuation frame handling uses FN_CALL/FN_RETURN with contexts rooted. Each control helper uses tagged linked frames; no search follows a link outside control arena or across an invalid tag.

GC algorithm: string allocation owns whole immutable payloads (no interior slice descriptors: slice allocates a copy). Scan roots repeatedly to select the highest-address live dynamic payload below the previous selection, move it upward to the current compaction cursor with overlap-safe backward copy, and rescan all roots to update equal source pointers. Coalesce duplicate roots by pointer equality; shared payloads have identical lengths. This needs no forwarding table: 64-byte fixed GC scratch (old pointer, length, destination, next cursor and root-enumerator state), charged to runtime model scratch. Source payload order means destination never overwrites a still-unmoved lower payload. Enumerate scalar cells, all allocated string arrays, live eval slots and saved FN values (currently numeric only); no raw dynamic pointers across allocation. All descriptors checked against immutable-image or dynamic-heap bounds. Quadratic root scanning is accepted provisionally for bounded memory; GC time must be measured before a time gate is adopted.

INPUT prompt descriptor: three bytes length u8, pointer u16, passed in DE to INPUT_VALUES; HL target vector and B count unchanged. Empty descriptor chooses default question-mark prompt; quoted prompt uses exact bytes then question-mark-space according to language INPUT contract. Resolve each target at the historical point in the target-list walk; do not pre-evaluate all array subscripts before prompting. Re-evaluate on REDO as the reference restarts that walk. Executed historical probes confirm invalid numeric prefix assignment precedes delimiter validation, and assignments survive REDO plus subsequent blank-line abort; see qualification.md. Follow the explicit field-walk/target-resolver rules, not atomic rollback. Console acquisition and256-byte saved-field buffer follow language.md.

If D2 portable channels are approved,the exact per-channel/shared scratch contract and module-selection obligation are in portable-channels-proposal.md. Its1956-byte worst-case state is additional to the old console-only sensitivity envelope,not hidden in existing FCB scratch. File syntax/EOF/status are owner-facing portability decisions.

## Numeric work and allocation accounting

Reserve one shared 400-byte parser/formatter region, separate 24-byte non-reentrant core scratch, and the 28-byte context above. RNG_STATE occupies context offsets24..27 and is not allocated again. Context offsets0..17 are nine u16 fields in the stated order,18 column,19 errorId,20..23 NUM_RESULT. GC scratch64bytes is separate. Numeric adapters preserve the public ABI: IY and three alternate pairs add8 stack bytes above the core's measured6 plus caller return2 (16bytes minimum for that leaf path, before surrounding helper/BDOS frames). A generic adapter has18 instruction bytes including CALL/RET, excluding argument loading and BASIC error/normalization logic.

Numeric cells4bytes; evaluation slots5bytes; FOR17bytes; FN11bytes; GOSUB7bytes. Neither a frame-count minimum nor a resident ceiling is inferred from these widths. Runtime module allocations and uncertainty are recorded in runtime-budget.md. Calls must reserve whole frames before mutation; exhaustion is FORMULA TOO COMPLEX for evaluation and OUT OF MEMORY for heap/control reservations. CPU stack must be bounded from call-graph analysis plus measured high-water marks; never infer its budget from the arithmetic core alone.
