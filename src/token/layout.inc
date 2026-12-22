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

FNROOM    EQU   2048
Work      EQU   ImageEnd
BzStack   EQU   Work+134
BzStkTop  EQU   BzStack+2232
FileFCB   EQU   $5C
Record    EQU   $80
Foot      EQU   BzStkTop

; Scratch is written before use. INPUT
; targets may evaluate maths functions,
; so their storage stays separate.

InPrm     EQU   Work+0
InList    EQU   Work+2
Incur     EQU   Work+4
INPROMP   EQU   Work+6
INRET     EQU   Work+8
INEXIT    EQU   Work+10
INSP      EQU   Work+12
INPTR     EQU   Work+14
INTEXT    EQU   Work+16
INDEST    EQU   Work+18
INPLEN    EQU   Work+20
INLEFT    EQU   Work+21
INLEN     EQU   Work+22
INKIND    EQU   Work+23
INTAKEN   EQU   Work+24
INKEY     EQU   Work+25
INRPEND   EQU   Work+26
INBUF     EQU   Work+27
MQ        EQU   Work+109
MREM      EQU   Work+115
MROOT     EQU   Work+119
MT        EQU   Work+122
MSQEX     EQU   Work+126
MN        EQU   Work+127
MFDST     EQU   Work+129
MSIGN     EQU   Work+131
MQSUM     EQU   Work+132
MPASS     EQU   Work+133

FnFloor   EQU   BzStack+FNROOM
