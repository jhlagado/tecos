; The editor's work areas and variables.

; Editing borrows the lower execution
; stack.
; At least 512 bytes remain for calls.
PkState   EQU   BzStack+320
PkLine    EQU   PkState+57
PkSrc     EQU   PkLine+256
PkCanon   EQU   PkSrc+256
; The page: top row and row lengths,
; above the expander's 768 bytes. A row
; opened or closed moves 23 lengths from
; any row, up to PkLens+46.
PkTop     EQU   PkCanon+768
PkLens    EQU   PkTop+2
; Between LastNo and NStart. Include
; type state in scanner transactions.
PkTypes   EQU   LoadTop+41
EDSIZE    EQU   141
PkSP      EQU   CtA+0
PkBody    EQU   CtA+2
PkEndIn   EQU   CtA+4
PkStart   EQU   CtA+6
PkTail    EQU   CtA+8
PkAt      EQU   CtA+10
PkName    EQU   CtA+12
PkPrev    EQU   CtA+14
PkDest    EQU   CtA+15
PkNest    EQU   CtA+16
PkBack    EQU   CtA+17
PkSave    EQU   CtA+20
PkPass    EQU   CtA+77
PkIndexV  EQU   CtA+79
PkLimit   EQU   CtA+80

; The editor's variables use the space of
; a running program's.

; The last letter dropped from a name in
; the row being scanned. The high byte
; is 0 if the row kept its spelling.

Respelt   EQU   CtA+18
Unswept   EQU   CtA+78
current   EQU   CtA+82
after     EQU   CtA+84
pending   EQU   CtA+86
pageNo    EQU   CtA+88
nextPage  EQU   CtA+89
NavKey    EQU   CtA+90
RowOn     EQU   CtA+91
Stale     EQU   CtA+92
Some      EQU   CtA+93
From      EQU   CtA+94
KeyArg    EQU   CtA+95
Low       EQU   CtA+96
High      EQU   CtA+98
Anchor    EQU   CtA+100
Target    EQU   CtA+102
Len       EQU   CtA+104
GoCol     EQU   CtA+105
Changed   EQU   CtA+106
LowBack   EQU   CtA+107
Near      EQU   CtA+109
Rebind    EQU   CtA+111
Staging   EQU   CtA+112
RetSP     EQU   CtA+113
RetPC     EQU   CtA+115
Loading   EQU   CtA+117
WriteOut  EQU   CtA+118
WasCR     EQU   CtA+119
Sum       EQU   CtA+120
NewTail   EQU   CtA+122
ClipAt    EQU   CtA+124
Replace   EQU   CtA+126
FindLen   EQU   CtA+127
HitRow    EQU   CtA+128
HitAt     EQU   CtA+130
FromCol   EQU   CtA+131
Wrapped   EQU   CtA+132
Width     EQU   CtA+133
Height    EQU   CtA+134
Row       EQU   CtA+135
Column    EQU   CtA+136
PageX     EQU   CtA+137
DecBuf    EQU   CtA+141
Stage     EQU   CtA+138
; The command tail lies past the cold start
; that reads it, which may run over Draft.
BcArgs    EQU   PkState-128
BuildErr  EQU   CtA+140
Draft     EQU   BzStack+64
KeyCopy   EQU   PkSrc
HShift    EQU   PageX
PRow      EQU   Column
