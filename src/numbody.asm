; The compiler's resident numeric code,
; NuBegin to NuEnd: the exact decimal
; kernel, which converts numeric
; literals while compiling, the
; streaming binder and the literal
; bridge. The kernel's 400 bytes of
; work, DWORK, are NUMWORK in the
; cleared workspace, so they are not in
; the file and are never copied out.

NuBegin:
DWORK     EQU   NUMWORK
FWORK     EQU   NUMWORK
%include "DECSTATE.ASM"

; The wide helpers are also copied into
; a program that prints a number, for
; the library's formatter. numPRef
; streams their 147 bytes with the
; empty fixup table Nw_Fix, as they
; hold no absolute address.

NwBase:
%include "DECWIDE.ASM"
NpBase:
%include "DECPARSE.ASM"
%include "DECF32.ASM"
%include "NUMBIND.ASM"
Nw_Fix:   DB    0
%include "NUMLIT.ASM"

; Division by zero. Nothing assembled
; into the compiler jumps here, as the
; division routine is only in BAZC.RTL.
; Reaching it would be a compiler
; fault, so it is reported as changed.

trap_Div:
  jp changed     ; a compiler fault

; The kernel's invariant trap. Its exact
; work cannot overflow for a line of at
; most 255 bytes, so reaching it is a
; compiler fault, reported as changed.
; A program's ILLEGAL QUANTITY error is
; the NOUTERR hook, not this.

trap_Iq:
  jp changed     ; a compiler fault

; A literal too large for f32. Only the
; compiler's own conversions, nlParse
; and DATA's dtNum, reach it. nlFov
; gives their caller status 1 with the
; literal's tail.

trap_Fov:
  jr nlFov       ; status 1, the tail
NuEnd:
