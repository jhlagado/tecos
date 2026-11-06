# First native compiler size account

The tested native slice has6016file bytes:5955logical allocation,28development symbol-receipt bytes and33record-padding bytes. Native TAS builds the compiler twice identically. This is a measured small PRINT-string/END/GOTO compiler,not a prediction for the finished product.

| Compiler component | Measured bytes |
| --- | ---: |
| Compiler instructions,including initial jump |3076|
| Embedded console/transfer templates |519|
| Compiler constants |808|
| Static compiler workspace |784|
| Reserved compiler stack |768|
| Logical total |5955|

The336-byte console template includes301instruction bytes,4magic bytes,2footer-pointer bytes,28context bytes and1temporary byte. Those28context bytes are already in the emitted image;do not add them again as dynamic state for this slice. Compiler runtime-template residency is charged once. Largest observed owned-stack use is22bytes for the compiler and30for generated programs, including OS entry but excluding OS private stacks;768 remains reserved,not a measured full-language requirement. On the smallest native fixture,46564TPA minus5955logical allocation leaves40609bytes before future tables;the28receipt+33padding bytes are disposable development data beyond the logical allocation.

HELLO output has391logical bytes and512record bytes,including its selected console template and footer. Its768-byte dynamic minimum reserves CPU stack. Generated programs have no compiler-residency cost:the fresh run removes compiler,assembler and BASIC source.

## Interpretation for the complete compiler

TAS's10295bytes are a useful compactness reference,not a Baza ceiling. An assembler's instruction catalogue is broad;BASIC also needs expression precedence,types,strings,arrays and runtime control state. The current3076instruction bytes establish a small I/O/parser/emitter skeleton. They do not price those missing features.

The851-byte existing f32 core is measured external helper code;complete numerical-code allocation9235and complete-runtime-code allocation17427remain BZ1 estimates. Decimal conversion,formatting,trig and other numerical functions can outweigh the compiler skeleton. Selective inclusion saves generated-program bytes;templates carried inside BAZA still consume compiler residency.

Illustrative risk calculation,not a target:if non-template resident compiler code/tables total8KiB and all runtime templates match the17427allocation,resident bytes become25619. Adding normalizer index8*2048 plus fixed2688 yields44691,leaving1873of46564. At12KiB non-template residency,the same calculation is48787,2223overTPA. These figures assume every estimated template allocation and are not native full-compiler measurements. The earlier28KiB resident/2048-line model failure remains valid.

Aim for a compact shared parser/emitter and measure each added module. Investigate tighter metadata/lifetimes before adding an overlay framework or external resource interface. A20–24KiB resident envelope is an aspiration to test,not a selected ceiling or proven all-language fit. Bring an evidence-backed size/capacity recommendation after substantial parser/math/library components exist;do not pick a limit from HELLO or sacrifice approved semantics to meet one.

The784workspace bytes include19mutable normalization-index state bytes and one tokenizer scratch byte embedded before CODEEND. The408-byte vocabulary table there belongs to constants. These428bytes are excluded from the3076instruction-byte total. Normalization temporarily reserves free TPA for eight-byte index entries. At2048retained lines this adds16384bytes to5955resident logical bytes (22339total,24225margin in46564TPA). Later semantic tables reuse that arena. This is normalization-phase evidence, not a promise for all future language/runtime modules.

The519resident template bytes comprise336console bytes and183optional transfer/error bytes. Generated programs select only needed helpers: HELLO includes336runtime bytes, not519. Compiler residency is charged for both stored templates even when a particular program omits the optional helper. The compiler line table uses4bytes/line after the8byte normalization table is released; at2048lines its8192bytes are not simultaneously live with16384normalization bytes.

Tokenizer integration adds471logical bytes (384file bytes after record rounding).
Its575-byte component replaces104bytes of old matching/dispatch/constants.
The observed whole-compiler stack peak stays22bytes; generated HELLO is byte
identical. The76-entry transient tokenizer does not imply complete parsing.
