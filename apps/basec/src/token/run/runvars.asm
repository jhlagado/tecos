; The variables of a running program, after
; the record of its file. The editor zeroes
; those up to RunIdle before the load and
; sets the ones that start otherwise.

RT_CTX    EQU   RunVars+0
BrCount   EQU   RunVars+24
KeyCount  EQU   RunVars+25
KeyBuf    EQU   RunVars+26
SavChar   EQU   RunVars+34
errTrap   EQU   RunVars+35
; The channel of the serial port and the
; one in use.
Serial    EQU   RunVars+37
NewChan   EQU   RunVars+38
Route     EQU   RunVars+39
OldCol    EQU   RunVars+40
CtA       EQU   RunVars+41
CtBc      EQU   RunVars+42
CtDe      EQU   RunVars+44
CtHl      EQU   RunVars+46
Craf      EQU   RunVars+48
Crbc      EQU   RunVars+50
Crde      EQU   RunVars+52
Crhl      EQU   RunVars+54
Varend    EQU   RunVars+56
LetSrc    EQU   RunVars+58
StrLen    EQU   RunVars+60
CellLen   EQU   RunVars+62
CurLine   EQU   RunVars+64
BodyAt    EQU   RunVars+66
ForCell   EQU   RunVars+68
NxPtr     EQU   RunVars+70
ForKind   EQU   RunVars+72
LastTag   EQU   RunVars+73
VarBase   EQU   RunVars+74
StrBase   EQU   RunVars+76
FnTpl     EQU   RunVars+78
limitF    EQU   RunVars+80
RdKind    EQU   RunVars+84
DtPtr     EQU   RunVars+85
DtScan    EQU   RunVars+87
DtNextL   EQU   RunVars+89
DtCurN    EQU   RunVars+91
DtLNum    EQU   RunVars+93
; ON CHANGE: the first record.
Watches   EQU   RunVars+95
RdVal     EQU   RunVars+97
RdWord    EQU   RunVars+101
TgTop     EQU   RunVars+103
ClCell    EQU   RunVars+105
ClSrc     EQU   RunVars+107
ClaTab    EQU   RunVars+109
; NEXT and CALL never overlap.
FORWRD    EQU   ClaTab
FORCTMP   EQU   ClaTab+2
CLnAdr    EQU   RunVars+121
ClrOff    EQU   RunVars+122
; A list of ON CHANGE and the target in
; hand, which it compares together.
WGroup    EQU   RunVars+123
Rdadr     EQU   RunVars+125

; These are written before use.
VStk      EQU   RunIdle+0
VStkEnd   EQU   RunIdle+160
FWORK     EQU   RunIdle+160
; The work cells of the maths functions,
; clear of what F32BIN uses at FWORK.
MVBASE    EQU   FWORK+24
DWORK     EQU   FWORK
LOGWORK   EQU   FWORK
DNUM      EQU   DWORK
DDEN      EQU   DWORK+20
DPOWER    EQU   DWORK+40
DSIGN     EQU   DWORK+42
DFRACT    EQU   DWORK+43
DSIGS     EQU   DWORK+44
DTMP      EQU   DWORK+45
DQUOT     EQU   DWORK+45
DINPUT    EQU   DWORK+49
DRESULT   EQU   DWORK+51
DREM      EQU   DWORK+53
DOPT      EQU   DWORK+54
DSTEP     EQU   DWORK+55
