# TAS handover, 24 November 2026

TAS moved from jhlagado/thorium (now TED's repository) to this one on
24 November 2026, with its 113 commits of history. This page lists what the TAS
owner needs: the state, the dependents, the open work and where its records
are.

## State at the move

- `main` `fdd21f5`: `dist/TAS.COM` 10,725 bytes, sha256 `78541bbd…`. It
  assembles its own source to itself. `npm test`: 57 of 57.
- `tools/tas.mjs` (sha256 `8f818e2e…`) and `package-lock.json` (`fc8bcae3…`)
  are pinned by hash in TEC-OS's `tools/lib/tas-rom.mjs`. Tell TEC-OS before
  changing either.
- Paths keep Thorium's layout (`tas/src`, `tools/`, `docs/`) so TEC-OS's host
  runner path stays the same. Flattening `tas/src` to `src` is possible, but
  coordinate it with TEC-OS.
- `tools/check-build.mjs` still carries TED's memory-partition check; only its
  TAS path is used here. It can be trimmed.

## Decisions in force (owner)

- **`.TBG` is header plus sorted globals only.** The statement stream was
  dropped. Version stays 2; TBG's `TBGSYM.SVC` refuses anything else. See
  [format.md](format.md). Agree any change with the TBG agent first.
- **TED's handoff files are `TED.SES`, `TED.ERR`, `TED.PRJ`.** TAS writes and
  clears `TED.ERR` only when `TED.SES` exists. Baza does the same. TEC-OS
  switches all three tools together.
- **Capacity is adequate for now.** No redesign for capacity alone; revisit
  when a real workload fails. See [toolchain-capacity.md](toolchain-capacity.md)
  (a copy; the original stays in TED's repository).
- **Work style.** Merge tested work to `main` yourself. No PRs and no
  long-lived branches; give short updates.

## Dependents

| Who | Uses | Agent session |
| --- | --- | --- |
| TEC-OS | `TAS.COM` on the card; ROM, MON3, GLCD and SHELL built with TAS through `tools/tas.mjs` | - |
| TBG | `.TBG` files through `TBGSYM.SVC` | - |
| TED | Pinned `TAS.COM` to build TED; chains `TAS NAME.ASM` for F7 and F5 | - |
| Baza | Same `TED.ERR` convention | - |

Pending at the move: TEC-OS's next landing takes this `fdd21f5` `TAS.COM` for
the card and moves its ROM-build host here, together with TED `8d19097` and
Baza's matching `TED.ERR` build.

## Open TAS work and where it is recorded

TAS's records are in jhlagado/origo, under study P2 (`studies/p2-thorium/`),
which is now TED's study. A TAS study of its own (P9) has not been registered
yet; that is the first housekeeping task. Use `studies/_template` and
`studies/registry.json`, and move TAS's items there.

1. **The TAS round's 18 findings.** `reviews/tas-round-result.md`: 2 High, 6
   Medium, 10 Low. Dispositions were proposed on 5 November. Independent review
   of the dispositions and acceptance are open (P2 `roadmap.md`, "Next
   deliverable"). One High finding is a `THOR.ERR` preservation clause its gate
   doesn't exercise; read it now as `TED.ERR`.
2. **Intel HEX output.** Development is complete and shipped to P3 (Thorium
   `c81ba68`, then on `main`): `stages/tas-intel-hex.md` and its resource
   proposals, `reviews/tas-intel-hex-source-review01.md`, and P3's
   `stages/mon3-tas-*.md`. No canonical, release or version adoption was
   authorised.
3. **Known reliability defects**, reproduced by
   [tools/qualification/tas-review.mjs](../tools/qualification/tas-review.mjs)
   and described in [tas-review.md](tas-review.md). A refused rename is
   reported as a written output (`T.COM written`, work files left), and a read
   error at record 1 is not detected. The probe records the defects; it does
   not assert them. These are the "TAS reliability repairs" backlog.
4. **Capacity probes**:
   [tools/qualification/tas-capacity.mjs](../tools/qualification/tas-capacity.mjs),
   with results in `docs/evidence/tool-capacity/`. Background only.
5. **T7 qualification and the group report.** `reports/t7-tas-t4-t6.md` is a
   draft. The T7 repin check is open (P2 `roadmap.md`).
6. **History.** P2 `reports/t1.md` to `t3.md`, `tas-*.md`, and stages
   `tas-chain.md`, `tas-step.md`, `tas-node-brief.md`. P3: `tas-default-toolchain`,
   `tas-distribution-build`, `tas-rom-build-model`, `tas-rom-feasibility`.

The qualification harness that drove T-series jobs (`collect.mjs`,
`compare.mjs` and the `plans/tas*.dat` jobs) stays in TED's repository under
`tools/qualification/`. It is shared with TED's jobs; copy it here if TAS
qualification resumes.

## Testing with TEC-OS

Tests that boot TEC-OS need a jhlagado/tec-os checkout (`npm ci`, `npm run
inputs`, `npm run build`) and `TECOS_TAS_HOST` set to the host commit its README
pins. TEC-OS's `tools/lib/tas-rom.mjs` checks the runner and lock hashes.
