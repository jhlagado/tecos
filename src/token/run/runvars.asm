; The variables of a running program.

FWORK:    DS    73
CtA:      DB    0
CtBc:     DW    0
CtDe:     DW    0
CtHl:     DW    0
Craf:     DW    0
Crbc:     DW    0
Crde:     DW    0
Crhl:     DW    0
Varend:   DW    0
LetSrc:   DW    0
StrLen:   DW    0
CurLine:  DW    0
BodyAt:   DW    0
ForCell:  DW    0
NxPtr:    DW    0
ForKind:  DB    0
LastTag:  DB    0
VarBase:  DW    0
StrBase:  DW    0
FnTpl:    DW    0
limitF:   DS    4
RdKind:   DB    0
DtPtr:    DW    0
DtScan:   DW    0
DtNextL:  DW    0
DtCurN:   DW    0
DtLNum:   DW    0
Rdadr:    DW    0
RdVal:    DS    4
RdWord:   DW    0
TgTop:    DW    0
ClCell:   DW    0
ClSrc:    DW    0
ClaTab:   DS    12

; NEXT and CALL never overlap.

FORWRD    EQU   ClaTab
FORCTMP   EQU   ClaTab+2
CLnAdr:   DB    0
ClrOff:   DB    0
VStk:     DS    160
VStkEnd:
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
