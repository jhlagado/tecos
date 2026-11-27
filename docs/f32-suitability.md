# f32 suitability for Baza

## Approved numerical direction

Owner approval is recorded in Origo P7 BZ-12: use the existing f32 representation with eight exponent bits and 24 significant bits, and the required BASIC/domain/ABI adaptations. Approval accepts the known precision differences from historical f40. At approval, exact decimal formatting, complete adapters, source parity and native qualification remained open; the completion section below records subsequent work; this approval is not a claim those tests passed or permission to begin compiler implementation during BZ1.

Use the existing eight-exponent-bit,24-significant-bit f32 core as the leading **compact numerical design candidate**,with BASIC-specific conversion,error and decimal-I/O adapters. Do not reduce its exponent width merely to gain one or two mantissa bits. Historical f40 remains the higher-accuracy alternative;it is no longer treated as an immutable decision after the owner's explicit numerical-design discretion. This is BZ1 investigation/design,not compiler or arithmetic implementation in Baza.

The candidate preserves BASIC source grammar but deliberately differs from C64 f40 arithmetic. Approximately6–7 significant decimal digits and exact integers through16777216 are adequate for many interactive,game and general calculation programs;they are not a promise for every existing BASIC program. Workloads needing nine-digit historical values or large exact counters favour f40. No program-representativeness percentage is invented from the microtests.

## Actual implementation inspected and exercised

Vea source pin1ad187cfcfbd1e14678076b950059d944e8991e6:runtime/cpm22/f32.asm. FP_UNPK restores24significant bits into32-bit working mantissas,FP_SHR aligns with sticky bits,FP_PACK rounds nearest/ties-even and flushes small values to signed zero. FADD has an exponent-difference fast path;FMUL iterates24bits;FDIV generates31quotient bits. F2I/F2U truncate magnitude,so they cannot directly implement BASIC floor conversion or signed16 % limits. Exponent255/NaN/infinity and raw subnormal inputs are outside the intended stored-value domain;this is a finite/normal-or-zero implementation,not complete IEEE754.

An independently fetched released artifact,release/2026-10-26.1/CPM22.VRL at that pin,was CRC-checked and parsed using docs/object-format.md. Existing code was relocated in an isolated memory image and run on jhlagado/z80-runtime source pin5f9800c737231168552a6e41773dc09ccd540739. Node type-erasure/import-elision changes no opcode semantics. No dependency source is modified or copied into the delivered product. The original2130-case experiment used the release directly. Subsequent native TAS assembly establishes parity of the17 selected source/release blocks, as recorded below; the full emulator suite and full BASIC runtime remain separate qualifications.

Results:2130boundary/conversion/deterministic normal-value cases passed,with nonzero initial scratch registers and flags,checked IX,stack balance and allowed writes. Arithmetic expected results use exact BigInt ratios with ties-even/subnormal rounding then flush;comparisons/integer conversions use their documented finite domains. Nine corrupted result observations and three actual entry-RET arithmetic mutants were rejected. This is a limited fail-path proof,not a95%mutation score or proof over all inputs.

A separate40-case off-domain probe found8comparison disagreements for raw positive/negative subnormals:arithmetic treats them as zero but FCMP compares their raw bits. This confirms the domain invariant is essential,not merely commentary. The proposed boundary policy is to canonicalise exponent0 payloads (including nonzero fraction and signed zero) to positive zero at every numeric load/store boundary;reject exponent255 raw payloads with ILLEGAL QUANTITY. Arithmetic overflow remains OVERFLOW at the operation. These adapters are required before the core is admitted as a BASIC helper. A POKE-modified numeric cell cannot silently be admitted as an ordinary valid operand. Direct unadapted FCMP is unsuitable for a profile promising arbitrary IEEE subnormals.

The linked nine-operation closure occupies851stored code bytes plus24BSS scratch bytes,including required comparison/negation/shared helpers. It excludes trap diagnostic bodies,decimal parsing/formatting,transcendentals,RND,BASIC adapters and the rest of the runtime. Runtime template bytes carried by BAZC still count against compiler size. The whole compiler is not thereby851bytes or proven to fit10KB.

| Operation | Observed T-states,including early/trap paths | Max extra stack below entrySP |
| --- | --- | --- |
| Add |664–4510|4bytes|
| Subtract |697–4596|4bytes|
| Multiply |578–3629|4bytes|
| Divide |464–6792|4bytes|
| Compare |76–187|6bytes|

These are sampled emulator readings,not worst-case bounds or hardware benchmarks. They include helper RET but exclude caller CALL,interrupts,I/O and BASIC adaptation. The entry return word adds2bytes to total caller stack demand. Trap bodies were intercepted before diagnostics. IY is clobbered by arithmetic;FCMP may clobber D'. Baza's previous helper ABI preserves IY/alternates,so wrappers or a revised explicit ABI are necessary. Saving/restoring IY alone costs4code bytes and29T-states per wrapper/call site;other adaptation costs remain unmeasured. Do not silently reuse an incompatible ABI.

## Exponent versus precision alternatives

Each candidate below uses one sign bit and an implicit leading mantissa bit;no extra NaN/infinity encodings are assumed for custom formats.

| Format | Stored bytes / significant bits | Normal binary exponents | Exact integers through | Assessment |
| --- | --- | --- | --- | --- |
| Existing f32 |4 /24|−126..127|2^24|Tested compact core;preferred first candidate |
| Rebiased B32-range |4 /24|−128..126|2^24|Can match historical range with bias129/all255exponents;changes pack/unpack,range logic and rounding if half-up chosen;no precision gain |
| Custom B32-p25 |4 /25|−63..63|2^25|One extra precision bit but huge range reduction;new arithmetic/packing;no measured code saving |
| Custom B32-p26 |4 /26|−31..31|2^26|Two bits gained,range only about±4.3e9;ordinary1e10constants overflow;not recommended |
| Historical f40 |5 /32|−128..126|2^32|One extra byte buys eight significand bits and historical numerical fidelity;native adapted-core byte/cycle price unknown |

The8-bit exponent already costs one byte naturally on Z80. Reducing it does not shrink four-byte cells,and changing precision invalidates more than FMUL's loop count:unpack/pack masks,alignment cutoff,guard/sticky handling,product width,division precision,conversions and decimal routines all depend on it. Keeping standardf32 maximises direct reuse and evidence. A rebiased24-bit format is a possible later experiment if matching extreme historical range matters;there is no demonstrated reason to spend code on that edge now.

The executed rational model quantizes10,000additions of0.01:result100.0029525756836forf32 versus99.99998062849045for the historical-width/half-up storage model. These are quantization experiments,**not ROM arithmetic transcripts**. More precision need not monotonically improve one particular accumulation path:the25-bit example happens to drift more. This one example is not a workload score. Decimal currency should not be promised exact under either binary format.

At2^24,f32's nearest-even `x+1` returnsx;the historical-range/24-bit half-up variant jumps tox+2. Wider25/26/32-bit models advance by1 there. Do not special-case FOR to secretly use wider arithmetic or force progress:the selected numeric profile must govern control variables consistently. STEP0 and rounding-induced nonprogress are observable BASIC behaviour under the chosen profile.

## Proposed BASIC adapter contract to complete

- Finite normal-or-zero stored values;canonicalise zero for BASIC observations if selected,with explicit tests for underflow/unary minus/comparison. Reject overflow with BASIC OVERFLOW rather than expose infinity/NaN.
- Implement INT and % assignment with floor semantics and signed16bounds,not Vea's truncating32-bit conversion. Keep address/byte conversions and Boolean signed16 rules independently specified.
- Parse decimal literals/VAL/INPUT into the selected format consistently;constant folding must use exactly the runtime model. Preserve error timing and valid prefix effects.
- Decide PRINT/STR$ significant digits and scientific thresholds in the numerical profile:7display digits is the compact/human-oriented recommendation;9digits may be needed for full f32 round-trip but do not imply9-digit accuracy. Historical fout output is not automatically retained. These observable formatting changes must be explicit in the consolidated contract before its gates judge an implementation.
- Supply/qualify SQR,power,LOG,EXP,trig and RND at selected precision. The851byte core contains none of them. No full numerical gate is passed by this isolated study.

The owner has authorised numerical redesign;the design can move away from f40 where evidence supports it. Keep f32 as the leading reusable-core candidate,record known behavioural differences,and freeze the complete numerical/ABI/formatting contract only after remaining adapter costs and required BASIC workloads are evaluated. No compiler implementation begins during BZ1.

Reproduce with Node24:materialise the pinned emulator source and released VRL,run `node tools/prepare-f32-study.mjs EMULATOR_SOURCE GENERATED_DIR`,then `node tools/f32-study.mjs CPM22.VRL GENERATED_DIR/z80/cpu.js`;run `node tools/basic-number-formats.mjs` for format trade-offs. Evidence manifests pin input hashes. This is isolated Z80-helper execution,not the BAZC.COM→generatedCOM→TEC-OS acceptance path.

Independent critical review reproduced the2130passing cases and identified the subnormal comparison invariant,ABI/scratch adaptation and artifact/source limits. All are explicitly carried into the recommendation;no unchanged Vea helper is declared a drop-in BASIC runtime. Shared24-byte scratch makes helpers non-reentrant;evaluate/finish nested operands before entering a helper,and prohibit interrupt/FN reentry into the numeric core or save its complete scratch state with priced overhead.

## Completion qualification

Source/release parity is now established by native TAS: all17selected code/BSS blocks match after self ABS16normalization and exact end-marker checks. TAS self-assembly is also byte-identical. See qualification.md. Numeric contract and four-byte ABI are reconciled in numeric-contract.md/runtime.md; full code allocations are runtime-budget.md. Later prospective display/math/RND choices are still explicitly pending, not covered by BZ-12's representation approval.
