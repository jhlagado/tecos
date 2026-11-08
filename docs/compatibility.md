# Compatibility matrix

Tokens and behaviour of 8K Microsoft BASIC, version 2, as the reference
implementation, Commodore BASIC V2, defines them.

Approval candidate; all native cases unexecuted. Exact spellings/order checked against pinned basic/tokens.s. PI at FFh and special identities ST/TI/TI$ are inventoried in language.md. A rejection is a proposed exception requiring user approval. Examples are executable BASIC inputs with contract observations, not oracle-qualified golden results.

| Token | Hex | Proposed disposition | Positive / negative / boundary |
| --- | --- | --- | --- |
| `END` | 80 | supported-proposal | T80-positive / T80-negative / T80-boundary |
| `FOR` | 81 | supported-proposal | T81-positive / T81-negative / T81-boundary |
| `NEXT` | 82 | supported-proposal | T82-positive / T82-negative / T82-boundary |
| `DATA` | 83 | supported-proposal | T83-positive / T83-negative / T83-boundary |
| `INPUT#` | 84 | supported-proposal (D2 pending) | T84-positive / T84-negative / T84-boundary |
| `INPUT` | 85 | supported-proposal | T85-positive / T85-negative / T85-boundary |
| `DIM` | 86 | supported-proposal | T86-positive / T86-negative / T86-boundary |
| `READ` | 87 | supported-proposal | T87-positive / T87-negative / T87-boundary |
| `LET` | 88 | supported-proposal | T88-positive / T88-negative / T88-boundary |
| `GOTO` | 89 | supported-proposal | T89-positive / T89-negative / T89-boundary |
| `RUN` | 8A | unsupported-interactive | T8A-positive / T8A-negative / T8A-boundary |
| `IF` | 8B | supported-proposal | T8B-positive / T8B-negative / T8B-boundary |
| `RESTORE` | 8C | supported-proposal | T8C-positive / T8C-negative / T8C-boundary |
| `GOSUB` | 8D | supported-proposal | T8D-positive / T8D-negative / T8D-boundary |
| `RETURN` | 8E | supported-proposal | T8E-positive / T8E-negative / T8E-boundary |
| `REM` | 8F | supported-proposal | T8F-positive / T8F-negative / T8F-boundary |
| `STOP` | 90 | supported-proposal | T90-positive / T90-negative / T90-boundary |
| `ON` | 91 | supported-proposal | T91-positive / T91-negative / T91-boundary |
| `WAIT` | 92 | unsupported-platform | T92-positive / T92-negative / T92-boundary |
| `LOAD` | 93 | unsupported-platform | T93-positive / T93-negative / T93-boundary |
| `SAVE` | 94 | unsupported-platform | T94-positive / T94-negative / T94-boundary |
| `VERIFY` | 95 | unsupported-platform | T95-positive / T95-negative / T95-boundary |
| `DEF` | 96 | supported-proposal | T96-positive / T96-negative / T96-boundary |
| `POKE` | 97 | supported-proposal | T97-positive / T97-negative / T97-boundary |
| `PRINT#` | 98 | supported-proposal (D2 pending) | T98-positive / T98-negative / T98-boundary |
| `PRINT` | 99 | supported-proposal | T99-positive / T99-negative / T99-boundary |
| `CONT` | 9A | unsupported-interactive | T9A-positive / T9A-negative / T9A-boundary |
| `LIST` | 9B | unsupported-interactive | T9B-positive / T9B-negative / T9B-boundary |
| `CLR` | 9C | supported-proposal | T9C-positive / T9C-negative / T9C-boundary |
| `CMD` | 9D | supported-proposal (D2 pending) | T9D-positive / T9D-negative / T9D-boundary |
| `SYS` | 9E | unsupported-platform | T9E-positive / T9E-negative / T9E-boundary |
| `OPEN` | 9F | supported-proposal (D2 pending) | T9F-positive / T9F-negative / T9F-boundary |
| `CLOSE` | A0 | supported-proposal (D2 pending) | TA0-positive / TA0-negative / TA0-boundary |
| `GET` | A1 | supported-proposal | TA1-positive / TA1-negative / TA1-boundary |
| `NEW` | A2 | unsupported-interactive | TA2-positive / TA2-negative / TA2-boundary |
| `TAB(` | A3 | supported-proposal | TA3-positive / TA3-negative / TA3-boundary |
| `TO` | A4 | supported-proposal | TA4-positive / TA4-negative / TA4-boundary |
| `FN` | A5 | supported-proposal | TA5-positive / TA5-negative / TA5-boundary |
| `SPC(` | A6 | supported-proposal | TA6-positive / TA6-negative / TA6-boundary |
| `THEN` | A7 | supported-proposal | TA7-positive / TA7-negative / TA7-boundary |
| `NOT` | A8 | supported-proposal | TA8-positive / TA8-negative / TA8-boundary |
| `STEP` | A9 | supported-proposal | TA9-positive / TA9-negative / TA9-boundary |
| `+` | AA | supported-proposal | TAA-positive / TAA-negative / TAA-boundary |
| `-` | AB | supported-proposal | TAB-positive / TAB-negative / TAB-boundary |
| `*` | AC | supported-proposal | TAC-positive / TAC-negative / TAC-boundary |
| `/` | AD | supported-proposal | TAD-positive / TAD-negative / TAD-boundary |
| `^` | AE | supported-proposal | TAE-positive / TAE-negative / TAE-boundary |
| `AND` | AF | supported-proposal | TAF-positive / TAF-negative / TAF-boundary |
| `OR` | B0 | supported-proposal | TB0-positive / TB0-negative / TB0-boundary |
| `>` | B1 | supported-proposal | TB1-positive / TB1-negative / TB1-boundary |
| `=` | B2 | supported-proposal | TB2-positive / TB2-negative / TB2-boundary |
| `<` | B3 | supported-proposal | TB3-positive / TB3-negative / TB3-boundary |
| `SGN` | B4 | supported-proposal | TB4-positive / TB4-negative / TB4-boundary |
| `INT` | B5 | supported-proposal | TB5-positive / TB5-negative / TB5-boundary |
| `ABS` | B6 | supported-proposal | TB6-positive / TB6-negative / TB6-boundary |
| `USR` | B7 | unsupported-platform | TB7-positive / TB7-negative / TB7-boundary |
| `FRE` | B8 | supported-proposal | TB8-positive / TB8-negative / TB8-boundary |
| `POS` | B9 | supported-proposal | TB9-positive / TB9-negative / TB9-boundary |
| `SQR` | BA | supported-proposal | TBA-positive / TBA-negative / TBA-boundary |
| `RND` | BB | supported-proposal | TBB-positive / TBB-negative / TBB-boundary |
| `LOG` | BC | supported-proposal | TBC-positive / TBC-negative / TBC-boundary |
| `EXP` | BD | supported-proposal | TBD-positive / TBD-negative / TBD-boundary |
| `COS` | BE | supported-proposal | TBE-positive / TBE-negative / TBE-boundary |
| `SIN` | BF | supported-proposal | TBF-positive / TBF-negative / TBF-boundary |
| `TAN` | C0 | supported-proposal | TC0-positive / TC0-negative / TC0-boundary |
| `ATN` | C1 | supported-proposal | TC1-positive / TC1-negative / TC1-boundary |
| `PEEK` | C2 | supported-proposal | TC2-positive / TC2-negative / TC2-boundary |
| `LEN` | C3 | supported-proposal | TC3-positive / TC3-negative / TC3-boundary |
| `STR$` | C4 | supported-proposal | TC4-positive / TC4-negative / TC4-boundary |
| `VAL` | C5 | supported-proposal | TC5-positive / TC5-negative / TC5-boundary |
| `ASC` | C6 | supported-proposal | TC6-positive / TC6-negative / TC6-boundary |
| `CHR$` | C7 | supported-proposal | TC7-positive / TC7-negative / TC7-boundary |
| `LEFT$` | C8 | supported-proposal | TC8-positive / TC8-negative / TC8-boundary |
| `RIGHT$` | C9 | supported-proposal | TC9-positive / TC9-negative / TC9-boundary |
| `MID$` | CA | supported-proposal | TCA-positive / TCA-negative / TCA-boundary |
| `GO` | CB | supported-proposal | TCB-positive / TCB-negative / TCB-boundary |
| `PI` | FF | unsupported-input-format | TFF-positive / TFF-negative / TFF-boundary |

Case records: [cases.json](../test/cases.json); machine-readable inventory: [matrix.json](../test/matrix.json). Every row refers to the complete [language contract](language.md). Unqualified historical numeric observations block native gate registration as frozen golden outputs. Unsupported rows use rejection cases for all three categories; they do not demonstrate supported behaviour.

Each machine-readable matrix row now carries reference behaviour/source anchors, proposed Baza behaviour, compatibility classification, implementation implications, linked tests and unresolved decisions. Source normalisation, dynamic error timing, numerical alternatives and file/device mapping investigations refine the earlier profile. Rejection fixtures for file commands are marked prior-D1-only; they cannot be used as acceptance for proposed portable channels. Runtime BASIC syntax/undefined-target errors are deferred thunks, not blanket compile failure. See dynamic-semantics.md and source-and-device-alternatives.md.
