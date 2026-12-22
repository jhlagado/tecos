; Constants and work areas that more than
; one part uses. Nothing here takes space.

; The tokens below 20h that hold values.

BZVAR     EQU   $01
BZINT     EQU   $08
BZSTR     EQU   $0A
BZNUM     EQU   $0C
BZF32     EQU   $0E
BZLADDR   EQU   $0D

; The scanner's state, 57 bytes. The
; names lie in [MemTop,Win), the program
; from Win to TextEnd. A zero word there
; ends it, at the top of memory. All that
; is free lies below, down to Foot.

Win       EQU   LoadTop+2
nNum      EQU   LoadTop+11
nStr      EQU   LoadTop+12
DefTab    EQU   LoadTop+13
LastNo    EQU   LoadTop+39
NStart    EQU   LoadTop+43
CvOut     EQU   LoadTop+45
LenPl     EQU   LoadTop+47
FKind     EQU   LoadTop+49
NSlots    EQU   LoadTop+50
MemTop    EQU   LoadTop+51
LResv     EQU   LoadTop+53
CallMd    EQU   LoadTop+55
CallNm    EQU   LoadTop+56

FileFCB   EQU   $5C
Record    EQU   $80

; What errCode holds at the end of a run
; that no error ended. ERR codes lie
; below these.
RanOff    EQU   253
BadClose  EQU   254
Broken    EQU   255
