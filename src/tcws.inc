; TC's workspace, included last by
; tc.asm. It follows the image. The
; stack sits below the two tables. The
; editor's text, a copy's records, the
; saved names and D's list use the
; memory from WsEnd.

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
Len       EQU   Recs+2
TxtCap    EQU   Len+2
TxtEnd    EQU   TxtCap+2
Anc       EQU   TxtEnd+2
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

; A copy's destination name: Nm, or
; the name F5 asks for on one volume.

DNm       EQU   Dd+1
Nm        EQU   DNm+11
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

; Launch and rename use this field at
; different times.

RunAsk    EQU   Inp+1
Pend      EQU   Inp+12
PNm       EQU   Pend+1
PTmp      EQU   PNm+11
PRecs     EQU   PTmp+11
Place     EQU   PRecs+2
Repl      EQU   Place+1

; Shift+F4's file: NewOn bit 0 while
; it is edited, bit 1 until its first
; save renames it, bit 2 after that
; rename, with no NAME.BAK to delete.
; NewRec holds its name and end record
; as a table entry does.

NewOn     EQU   Repl+1
NewRec    EQU   NewOn+1

; The display: Term set for the GLCD
; or the VDP, its columns and rows, the
; editor's cursor, 0Eh when shown, and
; MemTop, the TPA's end below the
; terminal's shadow, SHAD bytes. XLim
; is the first byte xlat changes, ShRow
; and Lst the row and its last changed
; cell, Parked set while the cursor
; waits in the last cell.

Term      EQU   NewRec+ESIZE
Size      EQU   Term+1
CurOn     EQU   Size+2
MemTop    EQU   CurOn+1
XLim      EQU   MemTop+2
ShRow     EQU   XLim+1
Lst       EQU   ShRow+1
Parked    EQU   Lst+1

; The editor's workspace. Its stack's
; deepest measured use is 46, with
; CONOUT on the GLCD or the VDP.

EdMode    EQU   Parked+1
Dirty     EQU   EdMode+1
Vert      EQU   Dirty+1
Eol       EQU   Vert+1
Row       EQU   Eol+1
Sp0       EQU   Row+1
Buf       EQU   Sp0+2
Lim       EQU   Buf+2
Gap       EQU   Lim+2
Tail      EQU   Gap+2
Top       EQU   Tail+2
EdLeft    EQU   Top+2
EdStart   EQU   EdLeft+2
Col       EQU   EdStart+2
Want      EQU   Col+2
Cur       EQU   Want+2
Len0      EQU   Cur+2
Msg       EQU   Len0+2
SelOn     EQU   Msg+2
SelWas    EQU   SelOn+1
SelOff    EQU   SelWas+1
Clip      EQU   SelOff+2
FndHow    EQU   Clip+1
FndDir    EQU   FndHow+1
FndEnd    EQU   FndDir+1
FndHdr    EQU   FndEnd+2
FndDst    EQU   FndHdr+2
FndStr    EQU   FndDst+2
RepStr    EQU   FndStr+20
FndInp    EQU   RepStr+20
Rows      EQU   FndInp+20
StkLo     EQU   Rows+80
Stack     EQU   StkLo+96

LcdSave   EQU   Stack
CgBuf     EQU   LcdSave+81
Scr       EQU   CgBuf+64
Keys      EQU   Scr+80
VolL      EQU   Keys+8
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
