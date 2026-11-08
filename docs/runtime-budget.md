# Runtime and compiler budgets after f32 selection

> Historical: this is the BZ1 design, which assumed runtime templates resident in the compiler and a compiler that had not yet been built. The current design is Origo P7 BZ-22 and BZ-25: two passes over source compiled as written, static errors reported by the compiler, and a postfix program with its runtime copied from `BAZA.RTL`. [The README](../README.md) and [differences.md](differences.md) describe the compiler as built.

Measured existing code is distinguished from design allocations. No Baza native body exists; a complete runtime or compiler byte count cannot honestly be measured before implementation. Model envelopes are not approved limits. All addresses use the smallest investigated TPA,0100h..B6E3h (46,564bytes), with dynamic ceiling discovery for other configurations.

## Numeric module account

| Component | Code allocation, bytes | Work/state | Basis |
| --- | ---: | ---: | --- |
| Existing nine-operation f32 closure/dependencies | 851 measured | 24 measured | Native TAS source/release parity,17 blocks,2130 isolated execution cases |
| ABI/domain/floor/Boolean/unsigned adapters | 512 estimated | call frames,16-byte minimum leaf stack | Preserve IY/alternate pairs; all raw loads normalized; no truncation shortcut |
| Exact decimal parser | 1536 estimated | 400 shared | Three1024-bit integers, counters; decimal scaling/division/tie rounding |
| Seven-digit formatter | 1024 estimated | <=128 within same400 | Three256-bit integers; scale exact ratio and round decimal quotient |
| SQR,LOG,EXP,power | 2048 estimated | within400, context result | SQR integer/root refinement; reduced polynomial/rational LOG/EXP, power exp(y*log(x)) with negative integral parity/domain branch; error bound must qualify |
| SIN,COS,TAN,ATN | 3072 estimated | within400 | Full-range reduction with192-bit 2/pi constants; polynomial/rational kernels, quadrant logic, final finite-domain conversion |
| RND | 192 estimated | u32 in context | Proposed recurrence; seed/refresh behavior explicitly pending approval |
| Numeric total | 9235 (851 measured+8384 estimated) | 424 shared/core +28 context | Not a measured complete-runtime size; no reuse of host library code is assumed |

These allocations price significant missing functions rather than calling851bytes a BASIC numeric runtime. They are engineering hypotheses to test at BZ2 module qualification. SQR must use exact-rational boundary comparisons for final rounding. LOG uses x=m*2^k and an interval-controlled approximation; EXP reduces by ln2 and reconstructs exponent with overflow checks; trig reduction must use the exact f32 input, not host double reduction. Coefficients require high-precision derivation and retained worst-error search; four-ULP acceptance is proposed, not demonstrated. A naive exp/log power composition may fail it near1 or overflow boundaries: use extended internal precision or special handling; do not weaken the gate after observing failures. No general compiler framework is required.

## Selective-link program sensitivity

Other code allocations: startup/errors/BDOS1024,strings/GC1536,arrays/DATA/FN1024,control1024,console1536,portable channels2048:8192bytes additional. Sum17427bytes if every allocation is selected; this is a priced risk, not proof every generated COM needs it. Dependency closure chooses required modules before layout. A console HELLO includes startup/errors/console only; merely parsing a keyword never includes its runtime unless emitted reachable native code or fault-prefix lowering needs it. Dynamic historical semantics still forbid ordinary compile-time unreachable-error rejection.

Synthetic program cells:128numeric scalars512;64eval slots320;array data2048;strings4096;control1024;CPU stack768;GC64;array descriptors256;root state64;numeric shared/core424;context28;console input256 =9860dynamic bytes. With12KiB user code+2KiB constants,  tools/model.mjs computes exact totals for8/12/16KiB runtime sensitivity plus this state, and includes channel-state1956 separately. All-code allocation17427 plus that application/state is41623bytes before channels, leaving4941; channels leave2985. Growth in estimates can exhaust this example. Count code and state separately: channel code selection and channel state are different costs.

Minimum guarantees, frame depths and code/time ceilings remain owner-facing gate proposals, not arbitrary parser limits. Checked allocation failure is required even for larger/smaller programs than the modeled example. Test one below/at/above each approved guarantee; no silently wrapped index/address. Static numeric variables consume their actual type widths (f32=4,i16=2,str descriptor=3), not a uniform five-byte cell.

## Compiler phases

Fixed nonresident-state allocation2688bytes: source1024,output128,parse scratch512,FCB/state256,stack768. Model resident includes compiler instructions, immutable helper templates, tables and every embedded runtime byte; no helper image is counted as disk-only by accident. Symbol8bytes,line4,DATA metadata8,FN definition8; normalization index8/peak retained line lives before semantic tables, not simultaneously. Read raw/canonical source from disk; stream output, no retained full native image or per-reference fixup list.

A compact implementation can keep one parser/template emitter shared by sizing/emission scans; selective helper bitset and ordinal directory avoid a general linker. Full runtime templates contribute significant resident cost; a separate compiler resource file or overlay could recover TPA but is an external-interface decision, not selected here. Compare after actual component assembly before requesting a numerical size ceiling. TAS self-assembled10295bytes demonstrates toolchain compactness, not a fair equality target for this language/runtime workload. The12/16/20KiB resident sensitivities and stack768 estimate do not settle a Baza limit.

Because17427estimatedtemplatebytes alone exceed16KiB,compiler sensitivity now also includes24/28KiB resident totals. Normalization of2048lines peaks43648/47744 respectively at those two points;the latter fails the46564TPA by1180. This is an actual model failure retained in the resource account,not a reason to redefine2048capacity as already achieved. First-native module sizing must determine whether compact resident code can meet the proposed floor or whether an owner-approved index/overlay trade-off is needed.
