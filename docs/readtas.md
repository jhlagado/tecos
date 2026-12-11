# Reading TAS

Start with [tas.asm](../tas/src/tas.asm). It gives the assembler's memory model
and the assembly include order. For the language a source program can use, keep
[language.md](language.md) beside the code. The route below follows an assembly
from its entry point to its output, so it differs from the include order.

1. Read [equs.asm](../tas/src/equs.asm) and
   [data.asm](../tas/src/data.asm) for constants, record fields and workspace
   addresses, then [main.asm](../tas/src/main.asm). `START` sets up the stack,
   arena and filenames before opening the source and debug files. The workspace
   declarations in `data.asm` assign addresses with `EQU`, rather than emitting
   storage into the program.
2. Follow `NEWLINE` and `STMT` in [stmt.asm](../tas/src/stmt.asm), with
   [lex.asm](../tas/src/lex.asm) open for name scanning. `MNLOOK` finds an entry
   in [table.asm](../tas/src/table.asm). `OPERATE` distinguishes an instruction's
   form count from a directive's handler number. Read
   [dirs.asm](../tas/src/dirs.asm) and [cond.asm](../tas/src/cond.asm) for those
   other paths, including conditional source and includes.
3. Read [operand.asm](../tas/src/operand.asm),
   [expr.asm](../tas/src/expr.asm) and [arith.asm](../tas/src/arith.asm).
   These turn source text into operand records and expression values. Keep the
   value kind beside the number: an unresolved reference or relocatable address
   needs different treatment from an absolute value.
4. Follow `DOINS` in [encode.asm](../tas/src/encode.asm), then `FITS` in
   [fits.asm](../tas/src/fits.asm). The form table supplies the choices and
   `FITS` tests each operand against a form's classes. `ENCODE` places the
   operand codes in the opcode and writes prefixes and fields in Z80 order.
5. Read [sym.asm](../tas/src/sym.asm) with [win.asm](../tas/src/win.asm).
   `DEFINE` and `PATCH` resolve pending references. Symbols grow down through
   memory while the image grows up. `win.asm` can spill older image records to
   the work file and patch a field there through `PATCHH`. This image window is
   separate from the source window in [src.asm](../tas/src/src.asm).
6. Finish with [out.asm](../tas/src/out.asm), [drv.asm](../tas/src/drv.asm),
   [debug.asm](../tas/src/debug.asm), [tbg.asm](../tas/src/tbg.asm) and
   [tbgfld.asm](../tas/src/tbgfld.asm). They cover final output,
   service-image relocation and the program file. Read the writer alongside
   [the program file's format](tbg3.md). [err.asm](../tas/src/err.asm) and
   [msg.asm](../tas/src/msg.asm) connect failure branches to printed diagnostics.

For a first trace, follow `LD A,1` through `STMT`, `MNLOOK`, `OPERATE` and
`DOINS`. `OPER` fills the operand records and `DOINS` uses `FITS` to find a
matching form. `ENCODE` writes its bytes before returning to `STMTEND`. Then try a forward label and
follow its pending reference into `DEFINE` and `PATCH`. That second trace
explains how the one-pass assembler can emit a field before knowing its value.

The following naming groups are defined by the code. They help navigation but
do not form a universal rule for decoding every label.

| Labels | Meaning and where to look |
| --- | --- |
| `K_`, such as `K_R8` | Parsed operand kinds in `equs.asm` and `operand.asm`. |
| `C_`, such as `C_R8` | Instruction-form operand classes used by `FITS`. |
| `VK_`, such as `VK_FWD` | Expression value kinds, including deferred and relocation cases. |
| `FK_`, such as `FK_WORD` | Emitted field kinds used when recording and patching references. |
| `FB`, such as `FBOPEN` | BDOS function numbers in `equs.asm`. |
| `MN`, such as `MNLOOK` and `MNTAB` | Mnemonic lookup and its tables. |
| `DBG`, such as `DBGOPEN` | Debug-file writing routines and state. |
| `ER`, such as `ERUNK` | Error entries that lead to the shared `ERROR` routine. |

Check the declaration before interpreting a short name. For example, `OP1` is
an operand record, while `OPADD` is an arithmetic operation. Their shared
letters do not imply the same record type or calling convention.
