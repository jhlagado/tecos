; The editor's work areas and variables.

; From the end of the editor part: the
; buffers, the variables and the stack.
; The cold start runs over Draft.
Draft     EQU   EditWork
PkState   EQU   Draft+256
PkLine    EQU   PkState+36
PkSrc     EQU   PkLine+256
PkCanon   EQU   PkSrc+256
; The page: top row and row lengths,
; above the expander's 704 bytes, for 510
; and a last item of up to 170. A row
; opened or closed moves 23 lengths from
; any row, up to PkLens+46.
PkTop     EQU   PkCanon+704
PkLens    EQU   PkTop+2
EdVars    EQU   PkLens+47
EDSIZE    EQU   129
PkSP      EQU   EdVars+0
PkBody    EQU   EdVars+2
PkEndIn   EQU   EdVars+4
PkStart   EQU   EdVars+6
PkTail    EQU   EdVars+8
PkAt      EQU   EdVars+10
PkName    EQU   EdVars+12
PkPrev    EQU   EdVars+14
PkDest    EQU   EdVars+15
PkNest    EQU   EdVars+16
PkBack    EQU   EdVars+17
PkSave    EQU   EdVars+20
; What the scanner writes before it
; reads.
NStart    EQU   EdVars+56
CvOut     EQU   EdVars+58
LenPl     EQU   EdVars+60
FKind     EQU   EdVars+62
CallMd    EQU   EdVars+63
CallNm    EQU   EdVars+64
PkPass    EQU   EdVars+65
PkIndexV  EQU   EdVars+67
PkLimit   EQU   EdVars+68

; The variables are zero after a load.

; The last letter dropped from a name in
; the row being scanned. The high byte
; is 0 if the row kept its spelling.

Respelt   EQU   EdVars+18
Unswept   EQU   EdVars+66
current   EQU   EdVars+70
after     EQU   EdVars+72
pending   EQU   EdVars+74
pageNo    EQU   EdVars+76
nextPage  EQU   EdVars+77
NavKey    EQU   EdVars+78
RowOn     EQU   EdVars+79
Stale     EQU   EdVars+80
Some      EQU   EdVars+81
From      EQU   EdVars+82
KeyArg    EQU   EdVars+83
Low       EQU   EdVars+84
High      EQU   EdVars+86
Anchor    EQU   EdVars+88
Target    EQU   EdVars+90
Len       EQU   EdVars+92
GoCol     EQU   EdVars+93
Changed   EQU   EdVars+94
LowBack   EQU   EdVars+95
Near      EQU   EdVars+97
Rebind    EQU   EdVars+99
Staging   EQU   EdVars+100
RetSP     EQU   EdVars+101
RetPC     EQU   EdVars+103
Loading   EQU   EdVars+105
WriteOut  EQU   EdVars+106
WasCR     EQU   EdVars+107
Sum       EQU   EdVars+108
NewTail   EQU   EdVars+110
ClipAt    EQU   EdVars+112
Replace   EQU   EdVars+114
FindLen   EQU   EdVars+115
HitRow    EQU   EdVars+116
HitAt     EQU   EdVars+118
FromCol   EQU   EdVars+119
Wrapped   EQU   EdVars+120
Width     EQU   EdVars+121
Height    EQU   EdVars+122
Row       EQU   EdVars+123
Column    EQU   EdVars+124
PageX     EQU   EdVars+125
; Digits and the end of a sequence.
DecBuf    EQU   EdVars+129
EdStack   EQU   DecBuf+9
EdStkTop  EQU   EdStack+512

; The free gap starts here.
Foot      EQU   EdStkTop
Stage     EQU   EdVars+126
; The command tail waits at the foot of
; the stack until the cold start is done.
BcArgs    EQU   EdStack
KeyCopy   EQU   PkSrc
HShift    EQU   PageX
PRow      EQU   Column
