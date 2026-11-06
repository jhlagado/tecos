# Baza engineering notes

The authoritative study, decisions, architecture gates and specification live in [Origo P7](https://github.com/jhlagado/origo/tree/main/studies/p7-baza). This repository contains product source, tools and tests. No compiler has been implemented yet.

- `src/`: native Z80 compiler and runtime sources (future BZ2)
- `test/`: source cases, expected results and native TEC-OS integration harness
- `tools/`: reproducible local build and test entry points
- `docs/`: product-side build and integration documentation

All platform dependencies must be pinned by full commit and any executable artifact by hash before implementation gates open.
