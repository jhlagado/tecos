# Runtime and emitted-code ABI proposal v1

No Z80 compiler/runtime body is authorised. This contract defines the intended interfaces; byte/cycle budgets remain model allocations until a build measures them.

## Image and startup

0100h contains JP startup. Fixed runtime routines follow, then user native code, constants, line-address/debug map and DATA, then initialised descriptors. Image footer gives checked image-end and minimum dynamic-space request. All pointers absolute little-endian; floating bytes retain their own big-endian encoding. A .COM has no relocation loader requirement. Round file bytes up to 128, pad zeros; startup uses logical image-end, not padding, for heap floor. Check address additions before wrap. No compiler memory, source files, token dispatch loop, external interpreter or bank switching is available to a generated program.

Startup reads word at 0006h for exclusive ceiling, validates image and requested space below it, saves initial DMA convention, copies needed command data, initialises variables/DATA/FN/RNG and stack. Set SP below ceiling with a guarded CPU stack; normal exit resets DMA to 0080h and jumps 0000h. Never jump a ROM warm-boot address. Runtime calls BDOS 0005h with C function, DE parameter; caller saves all live registers except documented results. OS may use its private stack but caller return words still need space. No graphics/native ABI dependency is introduced.

## Storage layouts

| Record | Offsets (bytes) | Lifetime/ownership |
| --- | --- | --- |
| f40 | 0 exponent; 1 sign/fraction high; 2..4 remaining fraction | Canonical five-byte format, language contract |
| i16 | 0 low, 1 high two's complement | % variable only; convert on load/store |
| string descriptor | 0 length u8; 1..2 pointer u16 | Empty pointer 0; byte data immutable |
| compiler symbol (model) | 0..1 canonical name; 2 kind; 3 flags; 4..5 runtime offset; 6..7 auxiliary | 8 bytes, compiler only, not historical variable layout |
| scalar runtime cell | descriptor by type in statically assigned slot | Zeroed at startup/CLR; distinct array slots |
| array descriptor | 0 type; 1 rank; 2..3 data pointer; 4..5 allocated bytes; 6..(6+2r-1) inclusive bounds u16 | Header 6+2r, heap data count product(bounds+1) × element size |
| DATA item | 0 kind numeric/text; 1..2 payload length; 3.. payload | Original field bytes for runtime conversion/errors; read-only image |
| line map | 0..1 BASIC line; 2..3 machine entry | Sorted; emitted only where required for diagnostics/dispatch |
| GOSUB frame | 0 tag=1; 1..2 previous frame; 3..4 continuation; 5..6 source line | 7 bytes in separate checked control arena |
| FOR frame | 0 tag=2; 1..2 previous; 3..4 variable address; 5..9 limit; 10..14 step; 15..16 loop entry; 17..18 source line | 19 bytes; scope search stops at GOSUB |
| FN frame | 0 tag=3; 1..2 previous; 3..4 continuation; 5..6 parameter address; 7..11 saved value | 12 bytes; checked before any parameter mutation |
| evaluation slot | 0 tag (0 f40,1 str); 1..5 value (string uses 1..3, 4..5 zero) | 6 bytes, explicit bounded evaluation arena |

All pointer regions obey imageEnd <= dynamicLow <= stringHigh <= controlLow <= cpuStackLow < ceiling. Check reservations in wide arithmetic BEFORE any writes. The model's allocations do not prove this runtime fits.

String literals can point into immutable image; dynamic strings allocate downward. Numeric/array data grows upward. Compact GC visits every live scalar/array string descriptor, evaluation temporary and saved FN root; adjust descriptors after moving data, never retain a raw dynamic pointer across an allocating call. Empty descriptors canonicalised. Descriptor aliasing is allowed but copying collection must preserve shared contents, including slices. Do not free an aliased payload on assignment; collect unreachable data. Concatenation reserves complete result after overflow check, roots both inputs and intermediate before any collection. Collect once on failed request, then OUT OF MEMORY if still unavailable. Never move code, DATA or static literals. CLR removes dynamic objects/roots and zeroes static scalar cells while preserving currently executing native continuation; resets control frames and DATA.

## Register interfaces

All calls use CALL/RET; IX/IY and alternate register set preserved by runtime helpers. AF/BC/DE/HL destroyed unless declared result; no helper uses machine stack as an unbounded BASIC stack. Error paths do not return. Before each allocating/effectful helper, generated code records BASIC line and statement id in runtime context, roots live values and checks arena room. No raw compiler-side address is emitted.

| Entry family | Arguments | Result/effects |
| --- | --- | --- |
| NUM_LOAD / NUM_STORE | HL cell, A type; DE f40 buffer | Copy/convert value; store traps before mutation on range error |
| NUM_UNARY / NUM_BINARY | A operation id; HL left/result f40; DE right f40 | Reference f40 rounding; trap uses current BASIC line |
| STR_CONCAT / STR_SLICE | HL result rooted descriptor; DE argument descriptor; BC second descriptor or packed start/count per distinct entry | Result descriptor; may GC, no retained raw pointer |
| ARRAY_REF | HL descriptor; DE vector of rank u16 subscripts; B rank | HL element address, A type; implicit allocate if needed |
| PRINT_VALUE | HL rooted slot | Stream bytes, update column; no expression evaluation |
| INPUT_VALUES | HL target vector with type/address, B count | Prompt/retry historical contract; no unrooted temporary strings |
| DATA_READ | HL target cell, A type | Advance runtime DATA cursor; trap at historical conversion point |
| CONTROL_PUSH / NEXT / RETURN | Dedicated distinct entry for each frame format, HL frame payload | Checked control arena, resulting continuation HL |
| FN_CALL | HL definition slot, DE argument f40 | Save parameter root/frame; native function entry; f40 result in designated result buffer |
| MEMORY_READ / WRITE | HL CPU address; E byte for WRITE | A byte for READ; validate before WRITE |
| RAISE | A error id | Uses current line, diagnostic, cleanup, warm boot |

Before Z80 body work, replace family labels with individual routine contracts that bind every argument layout (including INPUT target vector, operation enum and slice start/count) and measure each helper's stack/cycles. These are implementation-stage obligations, not permission to guess shared formats. Runtime language semantics above remain controlling.

## Compiler disk protocol

Independent 36-byte FCBs for source and temporary output; own 128-byte DMA buffers. Initialise every FCB before open/make, preserve returned EX/S2/CR/allocation state across sequential calls. Reopen source from freshly initialised FCB at each pass, never zero extent bookkeeping midway. Open/make/close success A=0..3, FFh failure; sequential record success 0, nonzero error/EOF differentiated by function. Keep DMA under compiler ownership and set it before each record call. All I/O failures are diagnostics, not successful EOF.

Refuse existing final output before make. Choose unused private temporary basename BZ000000.$$$..BZ999999.$$$ by probing; never delete another run's stale file. If exhausted, fail. Stream records, check every write; close and check it; recheck final name absent; rename using separate rename FCB and check result. No delete-old-output step. If final appeared meanwhile or rename fails, report failure and preserve temp name as recovery evidence (or delete only a temp owned by this run after reporting cleanup failure). No success text until successful close AND rename. Source closes checked on all exits. Failed cleanup is a secondary diagnostic; original error retained. Fatal BDOS read-only/media errors may warm boot without returning: old final remains untouched, temporary may survive; no atomicity/power-loss guarantee. This also defines collision/recovery behaviour and why historical overwrite policy is not copied.
