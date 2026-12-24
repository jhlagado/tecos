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
FnCellV   EQU   RunVars+37
FnParV    EQU   RunVars+39
; The channel of the serial port and the
; one in use.
Serial    EQU   RunVars+41
NewChan   EQU   RunVars+42
Route     EQU   RunVars+43
OldCol    EQU   RunVars+44
CtA       EQU   RunVars+45
CtBc      EQU   RunVars+46
CtDe      EQU   RunVars+48
CtHl      EQU   RunVars+50
Craf      EQU   RunVars+52
Crbc      EQU   RunVars+54
Crde      EQU   RunVars+56
Crhl      EQU   RunVars+58
Varend    EQU   RunVars+60
LetSrc    EQU   RunVars+62
StrLen    EQU   RunVars+64
CellLen   EQU   RunVars+66
CurLine   EQU   RunVars+68
BodyAt    EQU   RunVars+70
ForCell   EQU   RunVars+72
NxPtr     EQU   RunVars+74
ForKind   EQU   RunVars+76
LastTag   EQU   RunVars+77
VarBase   EQU   RunVars+78
StrBase   EQU   RunVars+80
FnTpl     EQU   RunVars+82
limitF    EQU   RunVars+84
RdKind    EQU   RunVars+88
DtPtr     EQU   RunVars+89
DtScan    EQU   RunVars+91
DtNextL   EQU   RunVars+93
DtCurN    EQU   RunVars+95
DtLNum    EQU   RunVars+97
; ON CHANGE: the first record.
Watches   EQU   RunVars+99
RdVal     EQU   RunVars+101
RdWord    EQU   RunVars+105
TgTop     EQU   RunVars+107
ClCell    EQU   RunVars+109
ClSrc     EQU   RunVars+111
ClaTab    EQU   RunVars+113
; NEXT and CALL never overlap.
FORWRD    EQU   ClaTab
FORCTMP   EQU   ClaTab+2
CLnAdr    EQU   RunVars+125
ClrOff    EQU   RunVars+126
; A list of ON CHANGE and the target in
; hand, which it compares together.
WGroup    EQU   RunVars+127
Rdadr     EQU   RunVars+129

; These are written before use.
VStk      EQU   RunIdle+0
VStkEnd   EQU   RunIdle+160
FWORK     EQU   RunIdle+160
DWORK     EQU   FWORK
LOGWORK   EQU   FWORK
DNUM      EQU   DWORK
DDEN      EQU   DWORK+20
DTMP      EQU   DWORK+40
DQUOT     EQU   DWORK+40
DPOWER    EQU   DWORK+44
DSIGN     EQU   DWORK+46
DINPUT    EQU   DWORK+47
DRESULT   EQU   DWORK+49
DFRACT    EQU   DWORK+51
DSIGS     EQU   DWORK+52
DREM      EQU   DWORK+53
DOPT      EQU   DWORK+54
DSTEP     EQU   DWORK+55
