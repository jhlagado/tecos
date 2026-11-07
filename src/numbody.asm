; Resident numeric source is shared with
; selected output helpers. Mutable work
; stays separate and is never copied.

NUBEGIN:
NUMWORK:
  DS 400
DWORK     EQU   NUMWORK
FWORK     EQU   NUMWORK
%include "DECSTATE.ASM"
%include "FMTSTATE.ASM"
NWBASE:
%include "DECWIDE.ASM"
NPBASE:
%include "DECPARSE.ASM"
%include "DECF32.ASM"
NFBASE:
%include "F32FMT.ASM"
%include "NUMBIND.ASM"
%include "NUMFIX.INC"
%include "NUMLIT.ASM"
%include "MATHBODY.ASM"

; Arithmetic source is copied, never
; called by the compiler. A direct
; division trap is an invariant fault.

TRAP_DIV:
  jp CHANGED     ; invariant fault

; Impossible numeric work corruption is
; a compiler invariant failure. This is
; not the generated-program hook.

TRAP_IQ:
  jp CHANGED     ; no deferred invariant

; Only compiler decimal parsing reaches
; this hook. Recover a literal OVERFLOW
; status, preserving its exact cursor.

TRAP_FOV:
  jp NLFOV       ; private bridge
NUEND:
