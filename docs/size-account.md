# First native compiler size account

Current native compiler: **11,520 file / 11,288 logical bytes**, SHA256
`9bcf546df48021d3cee211832e24214a0a8d6f1cb376dcbbf9d968bb39e4273e`, with
a 3,072-byte runtime library `BAZA.RTL`. BZ4a removed source
normalisation (896 file bytes). BZ4b made the compiler two-pass and the
output postfix. BZ4c moved the console, transfer, control, formatter and
arithmetic code into the library, leaving the decimal conversion and
wide helpers the compiler runs itself. The logical image is 9,716 bytes
of code and constants, including 400 bytes of numeric work, 804 bytes of
workspace and 768 bytes of reserved stack. Earlier partitions below
describe the compilers they name.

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

The851-byte existing f32 core is measured external helper code;complete numerical-code allocation9235and complete-runtime-code allocation17427remain BZ1 estimates. Decimal conversion,formatting,trig and other numerical functions can outweigh the compiler skeleton. Selective inclusion saves generated-program bytes;templates carried inside BAZA still consume compiler residency.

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
