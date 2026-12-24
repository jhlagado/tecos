; Constants and work areas that more than
; one part uses. Nothing here takes space.

; The tokens below 20h that hold values.

BZVAR     EQU   $01
BZINT     EQU   $08
BZSTR     EQU   $0A
BZNUM     EQU   $0C
BZF32     EQU   $0E
BZLADDR   EQU   $0D

; The scanner's state. The names lie in
; [MemTop,Win), the program from Win to
; TextEnd. A zero word there ends it, at
; the top of memory. All that is free
; lies below, down to Foot. PkTypes is
; part of it, so that a scan undone
; restores it.
; The two bytes at 34 are LResv.

StLen     EQU   36
Win       EQU   LoadTop+0
nNum      EQU   LoadTop+2
nStr      EQU   LoadTop+3
DefTab    EQU   LoadTop+4
PkTypes   EQU   LoadTop+30
NSlots    EQU   LoadTop+31
MemTop    EQU   LoadTop+32
LResv     EQU   LoadTop+34

; What errCode holds at the end of a run
; that no error ended. ERR codes lie
; below these.
RanOff    EQU   253
BadClose  EQU   254
Broken    EQU   255
