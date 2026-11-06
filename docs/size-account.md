# First native compiler size account

The tested native slice has3968file bytes:3931logical allocation,24development symbol-receipt bytes and13record-padding bytes. Native TAS builds the compiler twice identically. This is a measured small PRINT-string/END compiler,not a prediction for the finished product.

| Compiler component | Measured bytes |
| --- | ---: |
| Compiler instructions,including initial jump |1725|
| Embedded console runtime template |336|
| Compiler constants |410|
| Static compiler workspace |692|
| Reserved compiler stack |768|
| Logical total |3931|

The336-byte template includes301instruction bytes,4magic bytes,2footer-pointer bytes,28context bytes and1temporary byte. Those28context bytes are already in the emitted image;do not add them again as dynamic state for this slice. Compiler runtime-template residency is charged once. Largest observed owned-stack use is22bytes for the compiler and24for generated programs, including OS entry but excluding OS private stacks;768 remains reserved,not a measured full-language requirement. On the smallest native fixture,46564TPA minus3931logical allocation leaves42633bytes before future tables;the24receipt+13padding bytes are disposable development data beyond the logical allocation.

HELLO output has391logical bytes and512record bytes,including its selected console template and footer. Its768-byte dynamic minimum reserves CPU stack. Generated programs have no compiler-residency cost:the fresh run removes compiler,assembler and BASIC source.

## Interpretation for the complete compiler

TAS's10295bytes are a useful compactness reference,not a Baza ceiling. An assembler's instruction catalogue is broad;BASIC also needs expression precedence,types,strings,arrays and runtime control state. The current1725instruction bytes establish a small I/O/parser/emitter skeleton. They do not price those missing features.

The851-byte existing f32 core is measured external helper code;complete numerical-code allocation9235and complete-runtime-code allocation17427remain BZ1 estimates. Decimal conversion,formatting,trig and other numerical functions can outweigh the compiler skeleton. Selective inclusion saves generated-program bytes;templates carried inside BAZA still consume compiler residency.

Illustrative risk calculation,not a target:if non-template resident compiler code/tables total8KiB and all runtime templates match the17427allocation,resident bytes become25619. Adding normalizer index8*2048 plus fixed2688 yields44691,leaving1873of46564. At12KiB non-template residency,the same calculation is48787,2223overTPA. These figures assume every estimated template allocation and are not native full-compiler measurements. The earlier28KiB resident/2048-line model failure remains valid.

Aim for a compact shared parser/emitter and measure each added module. Investigate tighter metadata/lifetimes before adding an overlay framework or external resource interface. A20–24KiB resident envelope is an aspiration to test,not a selected ceiling or proven all-language fit. Bring an evidence-backed size/capacity recommendation after substantial parser/math/library components exist;do not pick a limit from HELLO or sacrifice approved semantics to meet one.
