; TAS is a one-pass Z80 assembler for
; CP/M (see docs/language.md). It
; assembles the image above its code.
; Symbols and pending references grow
; down from the top of the TPA. When the
; arena fills, a sliding window copies
; older image records to a work file.
; Final output is written and renamed
; at the end.
;
; TAS NAME
;   NAME.ASM to NAME.COM and NAME.TBG
; TAS NAME OUT.TYP
;   NAME.ASM to OUT.TYP and NAME.TBG
;
; SVC makes a driver; HEX writes Intel
; HEX records. Other types are flat.

%INCLUDE "equs.asm"
%INCLUDE "data.asm"
%INCLUDE "main.asm"
%INCLUDE "stmt.asm"
%INCLUDE "dirs.asm"
%INCLUDE "encode.asm"
%INCLUDE "fits.asm"
%INCLUDE "operand.asm"
%INCLUDE "expr.asm"
%INCLUDE "arith.asm"
%INCLUDE "lex.asm"
%INCLUDE "sym.asm"
%INCLUDE "src.asm"
%INCLUDE "out.asm"
%INCLUDE "hex.asm"
%INCLUDE "drv.asm"
%INCLUDE "debug.asm"
%INCLUDE "tbg.asm"
%INCLUDE "tbgfld.asm"
%INCLUDE "err.asm"
%INCLUDE "cond.asm"
%INCLUDE "msg.asm"
%INCLUDE "win.asm"
%INCLUDE "table.asm"

; The workspace's addresses are known
; from the first line, so that this
; source costs no pending references for
; them. A negative size here is an
; error, which says the code has reached
; BSS0 or the page scalars have reached
; NAMBUF.

  DS (BSS0-$)>>15
  DS (NAMBUF-(HDP+2))>>15

; The spool must end before the first
; routine following startup.

  DS (defType-SPLBUF-RECLEN)>>15
