; TC's workspace, included last by
; tc.asm. It follows the image. The
; stack sits below the two tables and
; TCEDIT.OVL loads at WsEnd, where F7
; keeps its list while it runs.

ImageEnd:
SavSp     EQU   ImageEnd
Active    EQU   SavSp+2
Shown     EQU   Active+1
Left      EQU   Shown+1
Left1     EQU   Left+1
Bat       EQU   Left1+1
KeyNum    EQU   Bat+1
KeyMod    EQU   KeyNum+1
Link      EQU   KeyMod+1
Slot      EQU   Link+2
RowPtr    EQU   Slot+2
NumV      EQU   RowPtr+2
LenL      EQU   NumV+3
DescIx    EQU   LenL+1
Usr       EQU   DescIx+1
InitRO    EQU   Usr+1
ExeDrv    EQU   InitRO+1
ExeIx     EQU   ExeDrv+1
ExeId     EQU   ExeIx+1
Mode      EQU   ExeId+4
Recs      EQU   Mode+1
Text      EQU   Recs+2
Len       EQU   Text+2
TxtCap    EQU   Len+2
OvSp      EQU   TxtCap+2
OvLen     EQU   OvSp+2
Anc       EQU   OvLen+2
AncOn     EQU   Anc+2
Tgt       EQU   AncOn+1
VList     EQU   Tgt+1
Base      EQU   VList+PTAB
Pan0      EQU   Base+64
Pan1      EQU   Pan0+PSIZE
Fcb       EQU   Pan1+PSIZE
Desc      EQU   Fcb+36
Src       EQU   Desc+32
Room      EQU   Src+2
Todo      EQU   Room+2
Off       EQU   Todo+2
NmEnd     EQU   Off+2
Sd        EQU   NmEnd+2
Dd        EQU   Sd+1
Nm        EQU   Dd+1
Tmp       EQU   Nm+11
Dst       EQU   Tmp+11
Bak       EQU   Dst+36
Ent       EQU   Bak+11
Full      EQU   Ent+2
Stage     EQU   Full+2
Own       EQU   Stage+1
Wrote     EQU   Own+1
Role      EQU   Wrote+1
Hits      EQU   Role+1
Op        EQU   Hits+1
Mkd       EQU   Op+1
Touch     EQU   Mkd+1
Total     EQU   Touch+1
Did       EQU   Total+2
OldC      EQU   Did+2
InpLen    EQU   OldC+2
Inp       EQU   InpLen+1
Pend      EQU   Inp+12
PNm       EQU   Pend+1
PTmp      EQU   PNm+11
PRecs     EQU   PTmp+11
Place     EQU   PRecs+2
LcdSave   EQU   Place+1
CgBuf     EQU   LcdSave+81
Scr       EQU   CgBuf+64
VolL      EQU   Scr+80
VolR      EQU   VolL+14
Heads     EQU   VolR+14
Links     EQU   Heads+256
StkBase   EQU   Links+CAP*2
StkTop    EQU   StkBase+64
Tab0      EQU   StkTop
Mrk0      EQU   Tab0+(CAP+1)*ESIZE
Tab1      EQU   Mrk0+64
Mrk1      EQU   Tab1+(CAP+1)*ESIZE
WsEnd     EQU   Mrk1+64
VolTab    EQU   WsEnd

; TCEDIT.OVL's header fields, its entry
; and the least the text needs.

OvLenW    EQU   WsEnd+OHLEN
OvSumW    EQU   WsEnd+OHSUM
OvEntry   EQU   WsEnd+OHSIZE
OvLeast   EQU   WsEnd+TXTMIN
