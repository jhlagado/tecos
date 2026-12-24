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
; The files: the one on the disk and the
; serial channel.
DestExt   EQU   RunVars+41
Offset    EQU   RunVars+44
Writing   EQU   RunVars+45
DiskChan  EQU   RunVars+46
Serial    EQU   RunVars+47
NewChan   EQU   RunVars+48
Route     EQU   RunVars+49
OldCol    EQU   RunVars+50
CtA       EQU   RunVars+51
CtBc      EQU   RunVars+52
CtDe      EQU   RunVars+54
CtHl      EQU   RunVars+56
Craf      EQU   RunVars+58
Crbc      EQU   RunVars+60
Crde      EQU   RunVars+62
Crhl      EQU   RunVars+64
Varend    EQU   RunVars+66
LetSrc    EQU   RunVars+68
StrLen    EQU   RunVars+70
CellLen   EQU   RunVars+72
CurLine   EQU   RunVars+74
BodyAt    EQU   RunVars+76
ForCell   EQU   RunVars+78
NxPtr     EQU   RunVars+80
ForKind   EQU   RunVars+82
LastTag   EQU   RunVars+83
VarBase   EQU   RunVars+84
StrBase   EQU   RunVars+86
FnTpl     EQU   RunVars+88
limitF    EQU   RunVars+90
RdKind    EQU   RunVars+94
DtPtr     EQU   RunVars+95
DtScan    EQU   RunVars+97
DtNextL   EQU   RunVars+99
DtCurN    EQU   RunVars+101
DtLNum    EQU   RunVars+103
; ON CHANGE: the first record.
Watches   EQU   RunVars+105
RdVal     EQU   RunVars+107
RdWord    EQU   RunVars+111
TgTop     EQU   RunVars+113
ClCell    EQU   RunVars+115
ClSrc     EQU   RunVars+117
ClaTab    EQU   RunVars+119
; NEXT and CALL never overlap.
FORWRD    EQU   ClaTab
FORCTMP   EQU   ClaTab+2
CLnAdr    EQU   RunVars+131
ClrOff    EQU   RunVars+132
; A list of ON CHANGE and the target in
; hand, which it compares together.
WGroup    EQU   RunVars+133
Rdadr     EQU   RunVars+135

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
