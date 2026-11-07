; TAS: a one-pass Z80 assembler for
; CP/M, for the language of Atom. The
; image is assembled into memory above
; the code, and goes to a work file
; through a sliding window if the arena
; fills; symbols and pending references
; come down from the top of the TPA; the
; output is written once, at the end,
; and renamed.
;
; TAS NAME
;   NAME.ASM to NAME.COM and NAME.DBG
; TAS NAME OUT.TYP
;   NAME.ASM to OUT.TYP and NAME.DBG
;
; A type of SVC makes a driver. Any type
; but COM and SVC is a flat image.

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
%INCLUDE "drv.asm"
%INCLUDE "debug.asm"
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
; BSS0 and BSS0 must move up a page.

  DS (BSS0-$)>>15
