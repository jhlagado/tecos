# BASIC compatibility matrix — initial inventory

Reference: classic Microsoft BASIC at Commodore 64 BASIC V2 level (Origo P7 BZ-4). This inventory is not a verified specification. The next BZ1 task is to enumerate every token and expression form, establish an authoritative reference, and attach executable positive, negative and boundary cases.

| Group | Examples to verify | Status |
| --- | --- | --- |
| Program structure | numbered lines, colons, REM, DATA | Not specified |
| Expressions | arithmetic, comparisons, AND/OR/NOT, precedence | Not specified |
| Control | GOTO, GOSUB/RETURN, IF/THEN, FOR/NEXT, ON | Not specified |
| Console | PRINT, INPUT, GET, TAB, SPC | Not specified |
| Storage | variables, arrays, DIM, strings | Not specified |
| Functions | ABS, INT, SGN, RND, LEN, MID$, LEFT$, RIGHT$ and full baseline set | Not specified |
| Memory | PEEK, POKE, SYS, USR | TEC-OS semantics unresolved |
| Files/devices | OPEN, CLOSE, PRINT#, INPUT#, GET#, CMD, LOAD, SAVE, VERIFY | Platform mapping unresolved |

No TEC-OS graphics or sound extensions in the initial pass.
