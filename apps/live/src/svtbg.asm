; NAME.TBG for a single NAME.ASM,
; without comments or private symbols.

TbgType:  DB    "TBG"
TbgHead:  DB    "TDBG",4,0
AsmExt:   DB    ".ASM"

; NAME.$$$ as the TBG. Carry and A the
; error if it fails.

exTbg:
  call wrOpen
  ld a,8
  ret c
  ld (AsSp),sp   ; Errors from here.
  ld hl,ExPos
  ld b,13        ; To ExSince.
  call zeroB
  ld a,32
  ld (ExSince),a
  ld hl,ExTab
  ld (ExTp),hl

; The statements, Import uses 16-bit
; section lengths and at most 8192 rows.

  call exWalk
  ld a,(ExPos+2)
  ld hl,CErr
  or (hl)
  scf
  ret nz
  ld hl,(ExCnt)
  ld de,LINEMAXN+1
  or a
  sbc hl,de
  ccf
  ret c
  ld a,4
  call exSec
  ld a,3         ; no privates,
  call exSec
  ld hl,(ExIx)   ; the index,

.index:
  ld de,(ExIp)
  or a
  sbc hl,de
  add hl,de
  jr z,.indexed
  ld a,(hl)
  call exOut
  inc hl
  jr .index

.indexed:
  ld a,5
  call exSec
  call exFill    ; Cache by number.
  call exNames
  ld a,1
  call exSec
  call exLabels  ; Definition order.
  ld a,2
  call exSec
  call lbZero    ; The header, last.
  ld hl,TbgHead
  ld de,LineBuf
  ld bc,6
  ldir
  ld hl,(PjOrg)
  ld (LineBuf+6),hl
  ld de,(PjLen)
  add hl,de
  ld (LineBuf+8),hl
  call tSum
  ld (LineBuf+10),de
  ld a,5
  ld (LineBuf+12),a
  ld hl,ExTab
  ld de,LineBuf+16
  ld bc,40
  ldir
  ld a,(CErr)
  or a
  scf
  ret nz
  ld bc,LineBuf
  call wrRec
  ld a,8
  ret

; The slot map uses two bytes per slot.
; Each symbol allows a two-byte label
; number and a twelve-byte name entry.
; The index grows after these tables.
; Carry and E_ROOM on overflow.

; ExT counts labels in this walk.

exInit:
  ld hl,(PjOrg)
  ld de,(PjLen)
  add hl,de
  jr c,.room
  ld (ExMap),hl
  ld de,(PjCap)
  add hl,de
  jr c,.room
  add hl,de
  jr c,.room
  ld (ExList),hl
  ld de,(PjSyms)
  add hl,de
  jr c,.room
  add hl,de
  jr c,.room
  ld (ExNm),hl
  ex de,hl
  call nmAt
  jr c,.room
  ld (ExIx),hl
  ld (ExIp),hl
  ex de,hl
  ld hl,(Ceiling)
  or a
  sbc hl,de

.room:
  ld a,E_ROOM
  ret c
  ld hl,(ExMap)
  ld bc,(ExList)

.fill:
  ld (hl),$FF
  inc hl
  or a
  sbc hl,bc
  add hl,bc
  jr nz,.fill
  ld hl,0
  ld (ExNum),hl
  ld (ExT),hl
  ret

; The statements, as TAS reads the
; source projectText gives.

exWalk:
  ld a,$0C       ; The include:
  call recBeg0   ; file 0,
  call rPut
  ld hl,TgtName  ; NAME.ASM,
  ld b,8

.len:
  ld a,(hl)
  cp ' '
  jr z,.named
  inc hl
  djnz .len

.named:
  ld a,8+4
  sub b
  call rPut
  sub 4
  ld b,a
  ld hl,TgtName
  call rCopy
  ld hl,AsmExt
  ld b,4
  call rCopy
  xor a          ; and no path.
  call rPut
  call recEnd
  ld hl,(PjOrg)  ; ORG.
  call exStmt
  ld a,$08
  call recBeg0
  call rPut
  call rPut
  ld hl,(PjOrg)
  call rWide
  call recEnd
  call lsTop

.line:
  call lsLeft
  jr nc,.end
  call lnLoad
  call exLine
  call lnNext
  jr .line

.end:
  call lsEnd
  ld a,$0D       ; The file's end.
  call recBeg0
  call rPut
  jp recEnd

; The line read: its statements.

exLine:
  call symOf
  jr z,.body
  ld hl,(LnAddr)
  call exStmt
  ld hl,(LnSym)
  call stGet
  and ST_LABEL
  jr z,.equ
  call exLbl
  ld a,(ExWait)  ; A label waits.
  cp 8
  jr nc,.label
  inc a
  ld (ExWait),a
  add a,a
  ld e,a
  ld d,0
  ld hl,ExWl-2
  add hl,de
  ld de,(LnSym)
  ld (hl),e
  inc hl
  ld (hl),d

.label:

; Keep a string's own label in the
; same DB statement, as TAS does.

  ld a,(LnFlags)
  cp $50
  ld a,$21
  jr z,exQuote
  ld a,$2B
  call recDef
  call recEnd

.body:
  ld a,(LnLen)
  or a
  ret z
  ld a,(LnFlags)
  cp $50
  jr z,exBare
  and $30
  jr nz,.data
  call fmFind
  jr c,.raw
  ld a,(FmLen)
  ld b,a
  ld a,(LnLen)
  cp b
  jr nz,.raw
  xor a          ; An instruction.
  ld (ExWait),a
  ld hl,(LnAddr)
  call exStmt
  ld a,(LnLen)
  ld b,a
  xor a
  call recBeg
  call exIns
  jp recEnd

.raw:
  ld a,(RefN)    ; Fields are lost.
  or a
  jp nz,exBad
  ld a,$10

.data:
  rrca
  rrca
  rrca
  rrca
  jp exData

.equ:
  ld a,$2A
  call recDef
  ld hl,(LnSym)
  call stGet
  call vtGet
  ex de,hl
  and ST_NEG
  call z,rWide
  ld a,$31
  call nz,rStyle
  jp recEnd

; Quoted DB. A single field covers
; the whole line. Text lives in COM.

exBare:
  ld hl,(LnAddr)
  call exStmt
  ld a,1

exQuote:
  ld hl,LnLen
  ld b,(hl)
  call recBeg
  call fullCnt
  call symOf
  call nz,recName
  xor a
  call rPut      ; offset zero
  ld a,$37       ; byte, string
  call rPut
  ld a,(LnLen)
  call rPut
  call fullCnt
  call markData
  jp recEnd

; 255 counts use a following word.

fullCnt:
  inc a
  ret nz
  dec a
  call rPut
  xor a
  jp rPut

; A record of kind A that names the
; line's symbol, with two zeros.

recDef:
  call recBeg0
  ld hl,(LnSym)

recName:
  call rRef      ; HL is the number.
  ex de,hl       ; Its map entry.
  bit 5,(hl)     ; Already defined?
  jp nz,exFault
  set 5,(hl)
  ex de,hl
  ld a,(XRec+1)
  cp $2A         ; No scope on EQU.
  jr z,.zeros
  push hl
  ld hl,(ExT)
  inc hl
  ld (ExT),hl
  dec hl
  add hl,hl
  ld de,(ExList)
  add hl,de
  pop de
  ld (hl),e
  inc hl
  ld (hl),d

.zeros:
  xor a          ; Scope or EQU field.
  call rPut
  jp rPut

; The fields of the instruction at FmAt,
; in their order.

exIns:
  ld a,(FmCur0)
  ld (FmCur),a
  ld hl,(FmAt)
  inc hl
  inc hl
  call .op
  inc hl

.op:
  ld a,(hl)
  or a
  ret z
  push hl
  call opMap
  call opMk
  jr nc,.text
  call slStep
  ld e,d
  ld d,0
  ld hl,MkField
  add hl,de
  ld a,(hl)
  rlca
  rlca
  rlca
  rlca
  ld h,a
  ld b,c
  call exFld

.text:
  pop hl
  ret

; The field at the line's offset C, as
; the record's at B, of field kind H
; times 16: a name, or a number, which
; a displacement leaves out.

exFld:
  call refFind
  jr nz,.number
  inc de
  inc de
  ld a,(de)
  rra
  jr c,.number   ; Fixed.
  ld a,b
  call rPut
  inc de
  push de
  inc de
  inc de
  ld a,(de)
  pop de
  inc a          ; $, not a slot
  jp z,exHere
  ld a,(de)      ; its form
  cp 3
  jp nc,exFault
  or h
  call rPut
  inc de
  ex de,hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  push hl
  push af
  ex de,hl
  call rRef
  call wOper
  pop af
  pop hl
  rra
  ret c
  call wNewAt
  ld a,(hl)
  inc hl
  call rPut
  ld a,(hl)
  jr rPut

.number:
  ld a,h
  cp $40
  ret z
  ld a,b
  call rPut
  ld a,h
  call rPut
  ld a,(WStyle)
  jr rPut

; Symbol HL's number, which it gets now
; if it has none.

rRef:
  ld a,(WStyle)
  or a
  jp z,wRefOut   ; the source writer
  call mapAt
  bit 7,(hl)
  jr z,.has
  push hl
  ld hl,(ExNum)
  ld de,(PjSyms)
  or a
  sbc hl,de
  jp nc,exFault
  add hl,de
  inc hl
  ld (ExNum),hl
  dec hl
  pop de
  ex de,hl
  ld (hl),d
  dec hl
  ld (hl),e
  inc hl

.has:
  ld d,h         ; Map high byte to DE.
  ld e,l
  call numAt
  ld a,l
  call rPut
  ld a,h
  jr rPut

; A number: style $21, word HL. Keeps
; BC, DE, HL.

rWide:
  ld a,$21

rStyle:
  call rPut
  ld a,l
  call rPut
  ld a,h
  jr rPut

; A record of kind A, its count of bytes
; 0, or B. Keeps all but A.

recBeg0:
  ld b,0

recBeg:
  push hl
  ld hl,XRec+1
  ld (ExPtr),hl
  pop hl
  call rPut
  ld a,b

; A into the record. Keeps all.

rPut:
  push hl
  ld hl,(ExPtr)
  ld (hl),a
  inc hl
  ld (ExPtr),hl
  pop hl
  ret

; B bytes from HL into the record.

rCopy:
  ld a,(hl)
  call rPut
  inc hl
  djnz rCopy
  ret

; HL to the high byte of symbol HL's
; number. Keeps BC.

mapAt:
  add hl,hl
  ld de,(ExMap)
  add hl,de
  inc hl
  ret

; Number HL to its twelve-byte entry.
; PjSyms is bounded by PjCap (1536).

nmAt:
  ld d,h
  ld e,l
  add hl,hl
  add hl,de
  add hl,hl
  add hl,hl
  ld de,(ExNm)
  add hl,de
  ret

; HL the number whose high byte is at
; HL.

numAt:
  ld a,(hl)
  and $1F        ; Drop map flags.
  dec hl
  ld l,(hl)
  ld h,a
  ret

; A data line, A 1 for DB or 2 for DW:
; records of at most 8 items.

exData:
  ld (ExK),a
  call markData
  jr datItems

markData:
  ld hl,ExWait   ; The labels waiting
  ld b,(hl)      ; are data.
  ld (hl),0
  ld hl,ExWl
  inc b
  jr .mark

.label:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  push hl
  ex de,hl
  call mapAt
  set 6,(hl)
  pop hl

.mark:
  djnz .label
  ret

datItems:
  ld c,0         ; Its offset.

.chunk:
  ld a,(LnLen)
  sub c
  ret z
  ld b,a
  ld a,(ExK)
  add a,a
  add a,a
  add a,a
  cp b
  jr nc,.fits
  ld b,a

.fits:
  ld a,b
  add a,c
  ld (ExEnd),a
  push bc
  ld hl,(LnAddr)
  ld b,0
  add hl,bc
  call exStmt
  pop bc
  ld a,(ExK)
  call recBeg
  ld b,0         ; The field's offset.

.item:
  ld a,(ExK)
  dec a
  ld h,$30
  jr z,.byte
  ld h,$10

.byte:
  push bc
  call exFld
  pop bc
  ld a,(ExK)
  ld d,a
  add a,c
  ld c,a
  ld a,d
  add a,b
  ld b,a
  ld a,(ExEnd)
  cp c
  jr nz,.item
  push bc
  call recEnd
  pop bc
  jr .chunk

; The record ends: its length first. It
; moves the stream on, and in the first
; pass goes out. Keeps BC.

recEnd:
  push bc
  ld hl,(ExPtr)
  ld de,XRec
  or a
  sbc hl,de
  ld a,l
  ld (de),a
  ld b,a
  ld hl,ExPos
  add a,(hl)
  ld (hl),a
  inc hl
  ld a,(hl)
  adc a,0
  ld (hl),a
  inc hl
  ld a,(hl)
  adc a,0
  ld (hl),a
  ld hl,(ExGap)
  ld e,b
  ld d,0
  add hl,de
  ld (ExGap),hl
  ld hl,XRec
  call outN
  pop bc
  ret

; A statement at address HL: an index
; entry before it after 32 statements
; or 512 bytes.

exStmt:
  ld a,(ExSince)
  cp 32
  jr nc,.entry
  ld a,(ExGap+1)
  cp 2
  jr c,.count

.entry:
  ex de,hl
  push de
  ld de,(ExIp)   ; If there is room.
  ld hl,(Ceiling)
  ld bc,16
  or a
  sbc hl,bc
  or a
  sbc hl,de
  ld a,E_ROOM
  jr c,exFail
  pop hl
  ex de,hl
  ld (hl),e      ; The address,
  inc hl
  ld (hl),d
  inc hl
  ex de,hl
  ld hl,ExPos    ; its place, no
  ld bc,7        ; privates, its
  ldir           ; number,
  xor a
  ld (de),a      ; File 0.
  inc de
  ld hl,ExT      ; Earlier labels.
  ldi
  ldi
  ld b,4

.zero:
  ld (de),a
  inc de
  djnz .zero
  ld (ExIp),de
  ld (ExSince),a
  ld h,a
  ld l,a
  ld (ExGap),hl

.count:
  ld hl,(ExCnt)
  inc hl
  ld (ExCnt),hl
  ld hl,ExSince
  inc (hl)
  ret

; A out, through LineBuf. Keeps BC, DE,
; HL. If the write fails, the export
; does, from AsSp.

exOut:
  push bc
  push de
  push hl
  ld hl,ExN
  ld c,(hl)
  inc (hl)
  ld b,0
  ld hl,LineBuf
  add hl,bc
  ld (hl),a
  ld a,c
  cp 127
  jr nz,.done
  xor a
  ld (ExN),a
  ld bc,LineBuf
  call wrRec
  ld a,8
  jr c,exFail

.done:
  pop hl
  pop de
  pop bc
  ret

; The export fails, A the error.

exFail:
  ld sp,(AsSp)
  scf
  ret

; The section of kind A ends: its entry
; in ExTab, its first record and length,
; and zeros to the record's end.

exSec:
  ld de,(ExTp)
  ld (de),a
  inc de
  xor a
  ld (de),a
  inc de
  ld hl,ExFirst
  ldi
  ldi
  push de
  ld hl,(SvRec)
  ld de,(ExFirst)
  or a
  sbc hl,de
  ld a,(ExN)
  add a,a
  srl h
  rr l
  rra
  pop de
  ld (de),a
  inc de
  ld a,l
  ld (de),a
  inc de
  ld a,h
  ld (de),a
  inc de
  xor a
  ld (de),a
  inc de
  ld (ExTp),de

.pad:
  ld a,(ExN)
  or a
  jr z,.done
  xor a
  call exOut
  jr .pad

.done:
  ld hl,(SvRec)
  ld (ExFirst),hl
  ret

exFault:
  ld a,E_FAULT
  jr exFail

; B bytes from HL out.

outN:
  ld a,(hl)
  call exOut
  inc hl
  djnz outN
  ret

; Read slots sequentially. One entry
; holds a name, value, flags and pad.

exFill:
  ld hl,0

.slot:
  push hl
  call mapAt
  bit 7,(hl)
  jr nz,.skip
  bit 5,(hl)     ; Referenced only?
  jr z,exFault
  ld a,(hl)
  and $40        ; Data label.
  rrca
  rrca
  rrca
  rrca
  rrca
  or 8           ; Defined.
  ld c,a
  call numAt
  call nmAt
  ex de,hl
  pop hl
  push hl
  push bc
  push hl
  call symAt
  ld bc,8
  ldir
  pop hl
  pop bc
  push de
  call stGet
  bit 0,a
  jr z,exFault
  bit 1,a        ; ST_LABEL.
  jr z,.equ
  inc c

.equ:
  and ST_NEG
  or c
  push af
  call vtGet
  pop af
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),a

.skip:
  pop hl
  call symNext
  jr c,.slot
  ret

; Names in order of first use.

exNames:
  ld hl,(ExNm)
  ld de,(ExNum)

.next:
  ld a,d
  or e
  ret z
  ld b,8

.char:
  ld a,(hl)
  cp ' '
  jr nz,.put
  xor a

.put:
  call exOut
  inc hl
  djnz .char
  ld b,3         ; Value and flags.
  call outN
  inc hl         ; Skip the pad.
  ld b,5         ; Case and reserved.

.zero:
  xor a
  call exOut
  djnz .zero
  dec de
  jr .next

; One address and global number per
; label. The list keeps aliases in
; source order even after a forward use.

exLabels:
  ld hl,(ExList)
  ld bc,(ExT)

.next:
  ld a,b
  or c
  ret z
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  push hl
  push bc
  push de
  ex de,hl
  call nmAt
  ld de,8
  add hl,de
  ld b,2
  call outN
  bit 0,(hl)
  jp z,exFault
  pop de
  ld a,e
  call exOut
  ld a,d
  call exOut
  pop bc
  pop hl
  dec bc
  jr .next
