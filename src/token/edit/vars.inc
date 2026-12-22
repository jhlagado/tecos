; The editor's work areas and variables.

; From the end of the editor part: the
; buffers, the variables and the stack.
; The cold start runs over Draft.
Draft     EQU   EditWork
PkState   EQU   Draft+256
PkLine    EQU   PkState+57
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
; Between LastNo and NStart. Include
; type state in scanner transactions.
PkTypes   EQU   LoadTop+41
EDSIZE    EQU   146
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
PkPass    EQU   EdVars+77
PkIndexV  EQU   EdVars+79
PkLimit   EQU   EdVars+80

; The variables are zero after a load.

; The last letter dropped from a name in
; the row being scanned. The high byte
; is 0 if the row kept its spelling.

Respelt   EQU   EdVars+18
Unswept   EQU   EdVars+78
current   EQU   EdVars+82
after     EQU   EdVars+84
pending   EQU   EdVars+86
pageNo    EQU   EdVars+88
nextPage  EQU   EdVars+89
NavKey    EQU   EdVars+90
RowOn     EQU   EdVars+91
Stale     EQU   EdVars+92
Some      EQU   EdVars+93
From      EQU   EdVars+94
KeyArg    EQU   EdVars+95
Low       EQU   EdVars+96
High      EQU   EdVars+98
Anchor    EQU   EdVars+100
Target    EQU   EdVars+102
Len       EQU   EdVars+104
GoCol     EQU   EdVars+105
Changed   EQU   EdVars+106
LowBack   EQU   EdVars+107
Near      EQU   EdVars+109
Rebind    EQU   EdVars+111
Staging   EQU   EdVars+112
RetSP     EQU   EdVars+113
RetPC     EQU   EdVars+115
Loading   EQU   EdVars+117
WriteOut  EQU   EdVars+118
WasCR     EQU   EdVars+119
Sum       EQU   EdVars+120
NewTail   EQU   EdVars+122
ClipAt    EQU   EdVars+124
Replace   EQU   EdVars+126
FindLen   EQU   EdVars+127
HitRow    EQU   EdVars+128
HitAt     EQU   EdVars+130
FromCol   EQU   EdVars+131
Wrapped   EQU   EdVars+132
Width     EQU   EdVars+133
Height    EQU   EdVars+134
Row       EQU   EdVars+135
Column    EQU   EdVars+136
PageX     EQU   EdVars+137
; The file. An editor's file is not on a
; channel.
Offset    EQU   EdVars+141
Writing   EQU   EdVars+142
DiskChan  EQU   Writing
DestExt   EQU   EdVars+143
; Digits and the end of a sequence.
DecBuf    EQU   EdVars+146
EdStack   EQU   DecBuf+9
EdStkTop  EQU   EdStack+512

; The free gap starts here.
Foot      EQU   EdStkTop
Stage     EQU   EdVars+138
; The command tail waits at the foot of
; the stack until the cold start is done.
BcArgs    EQU   EdStack
KeyCopy   EQU   PkSrc
HShift    EQU   PageX
PRow      EQU   Column
