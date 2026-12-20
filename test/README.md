# BASEC checks

Run `npm test` for the host checks. After [building](../docs/guide.md#build-and-test),
use `node test/base.mjs ../tecos` for interpreter and editor checks
and `node test/maths.mjs ../tecos` for numerical comparisons.
The [development card](../docs/guide.md#development-card) checks the
editor and native compiler together on a pinned version of Tecos.

## Historical corpus status

cases.json stores BASIC input and expected contract observations for each token. Every case is unexecuted. These are seed cases, not an exhaustive semantic suite or a historical oracle transcript. Qualification must resolve the historical-oracle-required entries and add independent adversarial cases before native acceptance. `npm test` checks only specification infrastructure and model arithmetic. It cannot certify a language implementation.

Completion update: all260 remain native-unexecuted. The seven undefined observation placeholders are resolved into explicit proposed-profile expected bytes; raw historical observations are separate evidence. A172fixture historical-derived audit has169 projected matches and3 explicitly assessed terminal/diagnostic differences, not172 Baza passes. `f32-math-targets.json` contains108 high-precision seed targets, not full mathematical conformance. Numerical reference tests44 assertions plus8 storage assertions execute independently of any compiler. Cases conditional on priorD1 are excluded ifD2 is approved; do not count a rejection fixture as supported file behavior.

BZ2 now has a separate38-case native slice qualifier in tools/qualify-native-slice.mjs. Its native results do not change execution statuses in the260-case full-language inventory. See docs/native-slice.md and Origo evidence/bz2 for exact scope/results.
