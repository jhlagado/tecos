# Qualification and implementation boundary

BZ1 supplies contracts, executable case inputs, reproducible capacity models and design checks. User approval of architecture and gates is required before compiler implementation. Formal BZ1 closure additionally requires baseline/separation qualification and resolved independent review findings. Product checks do not assert BASIC compatibility.

## Future native harness contract

Use pinned TEC-OS whole-ROM boot/card rig, insert BAZA.COM and each source, invoke through CCP; capture BDOS trace, source/output bytes, stack watermarks, ceiling and compiler code/data allocations. Reboot or fresh machine to run emitted COM with compiler/source absent. Capture output bytes and final RAM observations via debug map; timeouts/failures are failures, never empty-output success. Successful output must survive close/reopen/warm boot and card-byte comparison. Every test result identifies compiler/runtime/ROM/harness/corpus SHA256, input seed, gate-registration commit and exit status. A permissive BDOS stub is a fast supplement only.

Small cases in test/cases.json are inputs for this harness. `oracle` expectations identify historical routine comparisons and require independent qualification before freezing native gates. The JSON checker checks structure/coverage only; it never executes BASIC. Additional adversarial corpus must be authored independently of implementation and compared separately. Numeric vectors include zeros, signed limits, half-ULP rounding, under/overflow, decimal parse/print boundaries, domain errors and RND negative-seed sequences. Record exact historical outputs, not host Math.* approximations.

## Gate proposals (Origo gates.md is authoritative)

1. 100% of all classified supported corpus cases pass bytes/error/line and final effects; 0 unexpected writes. Unsupported cases yield explicit compile diagnostic and no final COM. This is not a percentage of all imaginable V2 behaviour.
2. Native provenance: every accepted case compiled by BAZA.COM in TEC-OS and generated COM run on fresh TEC-OS without compiler/source; include a deliberately host-built substitute which must fail provenance.
3. Real-BDOS output record/extent tests at 127/128/129 records, disk/directory-full, close returns 1 success, close FFh failure, rename FFh failure, input mutation, existing-output collision. Every failure lacks success message and protects existing final; retained temp reported.
4. Compiler/runtime resource floors and time ceilings remain proposed until model is calibrated by native measurements. Always enforce ceiling discovery, checked address arithmetic and canaries; test one byte below/at/above every adopted bound and deterministic refusal. No guessed 16KiB resident budget becomes binding.
5. Reproducibility: two clean builds at identical pins produce byte-identical executable/runtime, full TEC-OS suite exits 0, official Origo separation check exits 0. No build currently exists.

Do not mark any native gate passed until a deliberately faulty implementation/trace demonstrates its fail path. Mutation target for future regeneration case sets is Origo's 95% of non-equivalent mutants; no mutation score is claimed by the structural JSON tests. No scheduled jobs or releases are authorised here.

Supplement: source-backed dynamic error cases now preserve unreachable errors, loop-entry state and output prefixes before SYNTAX. Numeric storage-model assertions are not historical oracle results. Source-derived byte/predicate expectations are fully specified where justified; remaining qualification-phase cases await exact historical observations. All cases remain oracleStatus=not-qualified until executed independently. Prior D1 file rejection cases are conditional fixtures, not approval of reduced compatibility.
