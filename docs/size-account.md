# Compiler size account

## Current: 13,824 file bytes

`BAZC.COM` is 13,824 file bytes. It is self-extracting: a 43-byte loader,
the compiler image packed into 13,617 bytes, and an 82-byte decoder, all
from `src/compiler/unpack.asm` and assembled by native TAS. The loader moves the
packed bytes and the decoder up to their working place, and the decoder
rebuilds the image at 0100h and enters it at `START`. The image is the
compiler as it was built before packing: 18,048 file bytes, 17,969 of
code and initialised data. `tools/pack-com.mjs` chooses the packed
stream, and `tools/build-native.mjs` boots the packed file under Tecos
and requires the exact image at `START`, with 0100h entered once.
The runtime library `BAZC.RTL` is 13,568 bytes. The 144-byte build
receipt is kept to a probe assembly (`RECEIPTS` set), so the shipped file
does not hold it. The zero-filled workspace starts at `BSSBASE`, 4800h:
1,995 bytes of numeric work, the operator and type stacks, FCBs, buffers
and compiler state, then the 768-byte stack. The compiler's memory image
is 20,939 bytes, which is what limits the size of the program it can
compile. The packed bytes and the decoder are rebuilt within it, so
packing needs no more memory. When the BDOS sits below the end of that
image the loader warm boots before anything is unpacked, so no `NOMEM`
message or `TED.ERR` is written. The Tecos TPA is more than twice that
size, so the case does not arise there.

[compact-code.md](compact-code.md) records the two latest rounds on
the code the compiler emits: Caverns 6,751 logical bytes smaller.

Unpacking takes about 0.8 seconds at 4 MHz, once per compile, and the
smaller file loads about 0.6 seconds sooner, so a compile takes about a
quarter of a second longer: `BOUNCE.BAS` compiled in 24.2 seconds instead
of 24.0, and the progress mark adds 0.2 more.
That packing change preserved generated code. The subsequent runtime
linking changes select smaller RND and string-input modules; see
[runtime linking](runtime-linking.md) for current measurements.

Bytes of the image by source file, measured by `tools/measure-sources.mjs`
from the TAS debug file:

| File | Bytes |
| --- | ---: |
| `exprcomp.asm` | 1,381 |
| `callcomp.asm` | 1,348 |
| `intcomp.asm` | 929 |
| `expr.asm` | 918 |
| `data.asm` | 841 |
| `strexpr.asm` | 759 |
| `decf32.asm` | 685 |
| `errors.asm` | 669 |
| `level2.asm` | 666 |
| `datacomp.asm` | 654 |
| `emit.asm` | 649 |
| `scan.asm` | 529 |
| the other 28 files | 7,122 |

The compression pass after the BASIC-80 additions took the file from
17,536 bytes to 13,056. Rewrites in the source took 523 bytes from the
code: one shared error-message suffix, table-driven statement dispatch
and operator priorities, token sets tested with one routine, shared
literal emission and shared tails. Packing took 3,968 more. The progress
mark then added 47 bytes to the image and 14 to the loader, which took
the file to 13,184.

Compression took the compiler from 17,152 bytes, once the Level II and V2
features were in, to 14,848 in round one and 13,952 in round two (Origo P7
BZ-27). The main steps were: the compiler's state moved into the workspace;
shared emit helpers, with byte strings inline after the call; a table-driven
runtime layout; the keyword table as spellings alone; shared tails and
register saves; and RST 1 to RST 6 for the six most-called routines.
The release review then added a few bytes, within the same 128-byte
records: the compiler keeps the six vectors it claims and puts them back
on exit, a number copied between
variables goes through the checked loader, and `INPUT` stores a number's
parsed prefix before it asks again.
TED's build interface (Origo P3 KD-262) added 384 file bytes and moved the
workspace up a page, to 3A00h: the line counted in the file, `THOR.ERR`,
replacing `NAME.COM`, and `BAZC.RTL` from the load drive.
Its review's fixes added 128 more and moved the workspace to 3B00h: the old
`NAME.COM` kept as a backup until the new one is in place, BDOS error mode
FEh, CR-only line ends counted, and `THOR.ERR` written when the TPA is too
small. `CALL`, `DEF CALL` and `REG` then added 1,280 file bytes and moved
the workspace to 3F00h, and `VARPTR` 128 more, to 4000h. The speed work,
whole-number `CALL` arguments and literals among it, added 256 and moved
the workspace to 4100h. Integer statements as 16-bit code added 256 more,
to 4200h, and integer array elements and `CALL` arguments 384 more,
to 4300h. Integer multiply and divide took it 10 bytes past that, so the
workspace is at 4400h. The `OUT` and `POKE` shortcut used 129 of the
252 bytes that left spare, and the five additions from BASIC-80 moved
the workspace to 4600h, and the fixes from their review to 4700h.
Integer values in expressions, `src/compiler/wordcomp.asm`, moved it to 4800h.
`tools/compress-report.mjs` finds the repeats and shared tails that remain.

## History

The account below describes the first native compiler, at 9,984 bytes, and
is kept as a record.

Current native compiler: **9,984 file bytes**, SHA256
`4f0ed0efced95527887c85aaafcd0621d5ca1245ba591b69017aa2993593ab02`, with a
3,456-byte runtime library `BAZC.RTL`. The file holds 9,749 bytes of code
and initialised data and the 130-byte build receipt. Like TAS, the
compiler keeps its zero-filled workspace outside the file: 1,348 bytes of
buffers, FCBs, numeric work and the operator stack, then the 768-byte
stack, from BSSBASE (2A00h). Start-up clears the workspace. In memory the
compiler occupies 12,612 bytes including a 617-byte gap below BSSBASE.
Earlier partitions below describe the compilers they name.

The tested native slice has7680file bytes:7632logical allocation,34development symbol-receipt bytes and14record-padding bytes. Native TAS builds the compiler twice identically. This is a measured small PRINT/scalar-string LET/END/GOTO/GOSUB/RETURN compiler,not a prediction for the finished product.

| Compiler component | Measured bytes |
| --- | ---: |
| Compiler instructions,including initial jump |4272|
| Embedded console/transfer templates |925|
| Compiler constants |839|
| Static compiler workspace |828|
| Reserved compiler stack |768|
| Logical total |7632|

The345-byte console template includes310instruction bytes,4magic bytes,2footer-pointer bytes,28context bytes and1temporary byte. Those28context bytes are already in the emitted image;do not add them again as dynamic state for this slice. Compiler runtime-template residency is charged once. Largest observed owned-stack use is24bytes for the compiler and30for generated programs, including OS entry but excluding OS private stacks;768 remains reserved,not a measured full-language requirement. On the smallest native fixture,46564TPA minus7632logical allocation leaves38932bytes before future tables;the34receipt+14padding bytes are disposable development data beyond the logical allocation.

HELLO output has418logical bytes and512record bytes,including its selected console template and footer. Its768-byte dynamic minimum reserves CPU stack. Generated programs have no compiler-residency cost:the fresh run removes compiler,assembler and BASIC source.

## Interpretation for the complete compiler

TAS's10295bytes are a useful compactness reference,not a Baza ceiling. An assembler's instruction catalogue is broad;BASIC also needs expression precedence,types,strings,arrays and runtime control state. The current4272instruction bytes establish a small I/O/parser/emitter skeleton. They do not price those missing features.

The851-byte existing f32 core is measured external helper code;complete numerical-code allocation9235and complete-runtime-code allocation17427remain BZ1 estimates. Decimal conversion,formatting,trig and other numerical functions can outweigh the compiler skeleton. Selective inclusion saves generated-program bytes;templates carried inside BAZC still consume compiler residency.

Illustrative risk calculation,not a target:if non-template resident compiler code/tables total8KiB and all runtime templates match the17427allocation,resident bytes become25619. Adding normalizer index8*2048 plus fixed2688 yields44691,leaving1873of46564. At12KiB non-template residency,the same calculation is48787,2223overTPA. These figures assume every estimated template allocation and are not native full-compiler measurements. The earlier28KiB resident/2048-line model failure remains valid.

Aim for a compact shared parser/emitter and measure each added module. Investigate tighter metadata/lifetimes before adding an overlay framework or external resource interface. A20–24KiB resident envelope is an aspiration to test,not a selected ceiling or proven all-language fit. Bring an evidence-backed size/capacity recommendation after substantial parser/math/library components exist;do not pick a limit from HELLO or sacrifice approved semantics to meet one.

The828workspace bytes include19mutable normalization-index state bytes one tokenizer scratch byte and20symbol state/scratch bytes embedded before CODEEND. The408-byte vocabulary table there belongs to constants. These448bytes are excluded from the4272instruction-byte total. Normalization temporarily reserves free TPA for eight-byte index entries. At2048retained lines this adds16384bytes to7632resident logical bytes (23990total,22574margin in46564TPA). Later semantic tables reuse that arena. This is normalization-phase evidence, not a promise for all future language/runtime modules.

The925resident template bytes comprise345console,183transfer/error and397optional control bytes. Generated programs select only needed helpers: HELLO includes345runtime bytes, not925. Compiler residency is charged for both stored templates even when a particular program omits the optional helper. The compiler line table uses4bytes/line after the8byte normalization table is released; at2048lines its8192bytes are not simultaneously live with16384normalization bytes.

Tokenizer integration adds471logical bytes (384file bytes after record rounding).
Its575-byte component replaces104bytes of old matching/dispatch/constants.
The observed whole-compiler stack peak was22bytes at that increment; generated HELLO is byte
identical. The76-entry transient tokenizer does not imply complete parsing.

Source-context recording adds66logical compiler bytes:55instructions,9stored
core-template bytes and2statement-counter bytes. Each active statement emits
9bytes; HELLO grows27logical bytes including the larger core. Its file remains
512bytes. Earlier byte-identity claims above describe the tokenizer increment
before this explicitly recorded functional change. See source-context.md.

GOSUB/RETURN integration adds611logical compiler bytes:210instructions,397
stored control-template bytes and4workspace bytes. File growth is640bytes.
Selected output runtime is345console-only,528withGOTO,925withGOSUB/RETURN.
The397-byte control module is19boot instructions plus317frame instructions,
6state and55error-string bytes. Current control-only capacity derives from
otherwise unused TPA, not a chosen1024-byte arena. See native-control.md for
its explicit lifetime assumptions and exact boundary qualification.

Scalar-string binding/assignment/PRINT integration adds974logical compiler
bytes:905instructions,31constants and38workspace (including20symbol private
bytes). File growth is896bytes; six added debug receipt bytes remain outside
the logical image. Generated descriptors cost3bytes per scalar; assignment
from literal14+length,copy12,PRINTvariable10bytes plus9context per statement.
No dynamic string allocator is enabled. Combined2048line/256scalar semantic
tables cost10240bytes after the16384byte editor index is released. See
native-string-scalars.md for native evidence and explicit remaining scope.

Deferred syntax lowering adds26instruction bytes and no mutable state.
Compiler logical7632/file7680; no file growth because record padding shrinks.
The shared183-byte error module is selected by these fault sites as well as
transfers/control. Each new runtime fault uses the existing9-byte transfer.


Native numeric integration: compiler11,314logical/11,392file bytes, up3,682/3,712.
Instruction bytes7,280(+3,008), constants1,070(+231), workspace1,271(+443);
925stored runtime-template and768stack bytes unchanged. Seventy debug receipt
bytes remain outside the logical image; file padding is8bytes. The formatter
table's21bytes are constants, not instructions (an initial candidate ledger
misclassified them, corrected before publication). Shared numeric source and
packed140byte metadata avoid a duplicate resident parser/formatter template.
See native-numeric.md for output prefixes, separate compiler/program budgets,
42byte observed compiler stack and the retained2,048line/256scalar capacity test.
