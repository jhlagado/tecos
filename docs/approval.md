# Approved BZ1 specification baseline

The project owner answered **"Yes"** to the consolidated five-part approval request on 6 November 2026. Origo P7 records this as **BZ-14**. The approved engineering content is Baza commit `15f6736ef8ff24aca9b212ff4283c4002e150662`; the reviewed decision report and gate proposal are in Origo commit `883c1320084f2765ac85be05134a5733a08cf30d`.

The approval selects:

1. Editor-style source insert/replace/delete normalization followed by three native compilation scans; fixed absolute output and no PRL relocation bitmap.
2. Selective native runtime helper inclusion inside each standalone generated COM.
3. The complete finite-f32 profile: exact decimal conversion, seven-significant-digit display, the specified SQR/4-ULP mathematical gates and replacement u32 RND sequence, in addition to the previously approved representation.
4. D2 portable channels and the documented ASCII, console, memory, interpreter-command and device exceptions.
5. The proposed BZ2 gates and bounded resource calibration. No numerical compiler-size ceiling is selected. Modeled capacity and stack figures remain prospective calibration targets, not measured guarantees.

BZ1 is closed. BZ2 is opened at its bounded native resource/harness milestone under the registered gates. Old "proposal", "pending approval", D1 rejection fixtures and alternative recommendations remain investigation history; they do not reopen the selected package. D1-only fixtures are excluded from the active D2 acceptance set. No native Baza result has passed by virtue of approval.

The approved numerical, language and runtime contracts are in this directory. Authoritative decisions, registered gates, stage status and evidence remain in [Origo P7](https://github.com/jhlagado/origo/tree/main/studies/p7-baza); see `gates-bz2.md` and `stages/bz2.md`. Any material change follows a new recorded decision; no gate is weakened after observing a result.
