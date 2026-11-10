; The compiler's resident numeric code,
; NUBEGIN to NUEND: the exact decimal
; kernel, which converts numeric
; literals while compiling, the
; streaming binder and the literal
; bridge. The kernel's 400 bytes of
; work, DWORK, are NUMWORK in the
; cleared workspace, so they are not in
; the file and are never copied out.

NUBEGIN:
DWORK     EQU   NUMWORK
FWORK     EQU   NUMWORK
%include "DECSTATE.ASM"

; The wide helpers are also copied into
; a program that prints a number, for
; the library's formatter. NUMPREF
; streams their 147 bytes with the
; empty fixup table NW_FIX, as they
; hold no absolute address.

NWBASE:
%include "DECWIDE.ASM"
NPBASE:
%include "DECPARSE.ASM"
%include "DECF32.ASM"
%include "NUMBIND.ASM"
NW_FIX:   DB    0
%include "NUMLIT.ASM"

; Division by zero. Nothing assembled
; into the compiler jumps here, as the
; division routine is only in BAZA.RTL.
; Reaching it would be a compiler
; fault, so it is reported as CHANGED.

TRAP_DIV:
  jp CHANGED     ; a compiler fault

; The kernel's invariant trap. Its exact
; work cannot overflow for a line of at
; most 255 bytes, so reaching it is a
; compiler fault, reported as CHANGED.
; A program's ILLEGAL QUANTITY error is
; the NOUTERR hook, not this.

TRAP_IQ:
  jp CHANGED     ; a compiler fault

; A literal too large for f32. Only the
; compiler's own conversions, NLPARSE
; and DATA's DTNUM, reach it. NLFOV
; gives their caller status 1 with the
; literal's tail.

TRAP_FOV:
  jr NLFOV       ; status 1, the tail
NUEND:
