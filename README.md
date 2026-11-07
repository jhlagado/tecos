# Baza

Native Z80 compiler for classic Microsoft BASIC, targeting C64 BASIC V2 language semantics under TEC-OS / CP/M services. `BAZA.COM` compiles natively; standalone generated programs load at `0100h`.

The BZ1 specification is approved and closed under Origo P7 decision BZ-14. BZ2 is active after bounded native resource calibration and harness preparation; see [the approved baseline](docs/approval.md). BZ2 now has a native normalized numeric-literal/default-numeric/scalar-string LET/PRINT/END/GOTO/GOSUB/RETURN/REM compiler slice with transient tokenization;see [native implementation](docs/native-slice.md) and [measured size](docs/size-account.md). Native arithmetic expressions support +, -, *, /, unary signs, parentheses, SGN(), INT() and ABS(); see [expressions](docs/native-expressions.md) and [numeric functions](docs/native-int.md). Full BASIC/runtime gates remain open.

Read [language](docs/language.md), [token matrix](docs/compatibility.md), [runtime](docs/runtime.md), [architecture](docs/architecture.md), [platform](docs/platform.md), [numerical alternatives](docs/numerics.md), [dynamic semantics](docs/dynamic-semantics.md), [source/device alternatives](docs/source-and-device-alternatives.md), [D2 channel proposal](docs/portable-channels-proposal.md), and [qualification](docs/qualification.md). The authoritative study decisions, reviews, gates and evidence live in [Origo P7](https://github.com/jhlagado/origo/tree/main/studies/p7-baza).

Node 20 or later, no dependencies: `npm run check`, `npm test`, `npm run model`. These validate the specification and price layouts; they do not compile BASIC or certify the native product. `test/cases.json` contains the registered executable corpus. Forty-nine cases now have qualified native evidence; the other active cases remain pending.

The latest [f32 suitability investigation](docs/f32-suitability.md) compares source,2130isolated released-code cases and alternative exponent/mantissa allocations. It supersedes f40 as an inevitable numerical choice;full BASIC/TEC-OS qualification remains separate. `npm run model:formats` runs the precision/range model. Optional released-helper study requires pinned externalVRL/emulator inputs and Node24preparation;see the investigation for exact reproduction.

Native development artifacts are in [dist](dist/README.md);source is [src/baza.asm](src/baza.asm). The full approved specification remains controlling.

Assembly policy and enforced checks: [docs/assembly-style.md](docs/assembly-style.md).
