; Export and Run. Both reconcile first
; and refuse a project with faults or no
; bytes, so the last good NAME.COM
; stays.

ComType:  DB    "COM"

; Reconcile; carry and E_FAULT unless
; the target can run. NAME.TBG, TAS's
; debug file.

TbgType:  DB    "TBG"
TbgHead:  DB    "TDBG",4,0

; NAME.COM, or NAME.BIN: a new project
; NAME from that image and NAME.TBG,
; TAS's debug file for it. A line is
; made for each statement: a label or an
; equate, and a reference for each field
; that is a name alone. A private name,
; a name of hex digits alone and one the
; Editor cannot hold are renamed; other
; names keep their names. The image is
; read high, below the work, and each
; line's bytes are copied from it. HL is
; left the message to print.

F_SIZE    EQU   35  ; File size.

imMain:
  xor a
  ld (RichSrc),a
  ld (insState),a
  ld (Envelope),a
  ld hl,FCBTYPE
  ld de,ImType
  ld bc,3
  ldir
  ld de,TbFcb    ; NAME.TBG: its last
  ld hl,TbgType  ; record, the header.
  call imOpen
  jr nc,.tbg
  jp rawCom

.bad:
  ld hl,NoTbgIn
  ret

.tbg:
  ld c,F_SIZE
  ld de,TbFcb
  call BDOS
  ld a,(TbFcb+FCB_R+2)
  or a
  jr nz,.bad
  ld hl,(TbFcb+FCB_R)
  ld a,h
  or l
  jr z,.bad
  dec hl
  ld (HeadAt),hl
  ld de,TbFcb
  ld bc,NmRec
  call recRead
  jr c,.bad
  ld hl,NmRec
  ld de,TbgHead
  ld b,5

.mark:
  ld a,(de)
  cp (hl)
  jr nz,.bad
  inc hl
  inc de
  djnz .mark
  ld hl,(NmRec+6)   ; The origin.
  dec h
  ld a,h
  or l
  jr nz,.bad
  inc h
  ld (ImOrg),hl
  ex de,hl
  ld hl,(NmRec+8)   ; The end.
  or a
  sbc hl,de
  jr c,.bad
  ld a,h
  or l
  jr z,.bad
  ld (ImLen),hl
  ld hl,(NmRec+10)
  ld (ImSum),hl
  ld hl,SecTab   ; Sections by kind,
  ld b,32        ; 0 to 7: the first
  call zeroB     ; record and length.
  ld a,(NmRec+12)
  or a
  jr z,.bad
  cp 15          ; 14 descriptors fit
  jr nc,.bad
  ld b,a
  ld c,0
  ld ix,NmRec+16

.sec:
  ld a,(ix+0)
  cp 8
  jr nc,.next
  cp 6
  jr nc,.next
  or a
  jp z,.bad
  push bc
  ld b,a
  ld a,1

.bit:
  rlca
  djnz .bit
  pop bc
  ld d,a
  and c
  jp nz,.bad
  ld a,d
  or c
  ld c,a
  ld a,(ix+6)
  ld e,a
  ld a,(ix+0)
  cp 4
  ld a,e
  jr nz,.short
  ld (StHigh),a
  xor a

.short:
  or (ix+7)
  jp nz,.bad
  ld a,(ix+0)
  add a,a
  add a,a
  ld e,a
  ld d,0
  ld hl,SecTab
  add hl,de
  ld a,(ix+2)
  ld (hl),a
  inc hl
  ld a,(ix+3)
  ld (hl),a
  inc hl
  ld a,(ix+4)
  ld (hl),a
  inc hl
  ld a,(ix+5)
  ld (hl),a

.next:
  ld de,8
  add ix,de
  djnz .sec
  ld a,c
  cp 62
  jp nz,.bad
  ld a,(NmLen)
  ld hl,PvLen
  or (hl)
  and 15
  jp nz,.bad
  ld hl,(StLen)
  ld a,(StHigh)
  or h
  or l
  jp z,.bad
  ld a,(NmRec+12)
  ld b,a
  ld ix,NmRec+16

; Compare the statement range to
; each other nonempty descriptor.

.nextSec:
  ld a,(ix+0)
  cp 4
  jr z,.advance
  ld a,(ix+4)
  or (ix+5)
  or (ix+6)
  or (ix+7)
  jr z,.advance
  ld l,(ix+2)
  ld h,(ix+3)
  ld de,(StFirst)
  or a
  sbc hl,de
  jr nc,.later

; Earlier section must finish by
; the first statement record.

  ld hl,(StFirst)
  ld e,(ix+2)
  ld d,(ix+3)
  or a
  sbc hl,de
  call .bytes
  ld e,(ix+4)
  ld d,(ix+5)
  or a
  sbc hl,de
  sbc a,(ix+6)
  jp c,.bad
  ld a,(ix+7)
  or a
  jp nz,.bad
  jr .advance

.later:
  call .covers
  jp c,.bad

.advance:
  ld de,8
  add ix,de
  djnz .nextSec
  ld hl,(HeadAt)
  ld de,(StFirst)
  or a
  sbc hl,de
  jp c,.bad
  call .covers
  jp c,.bad
  jr .valid

.bytes:
  ld a,h
  ld h,l
  ld l,0
  srl a
  rr h
  rr l
  ret

.covers:
  call .bytes
  ld de,(StLen)
  or a
  sbc hl,de
  ld hl,StHigh
  sbc a,(hl)
  ret

.valid:
  ld hl,NONE
  ld (NmTag),hl
  ld hl,(NmLen)  ; 16 bytes a name.
  call by16
  ld (NmN),hl
  push hl
  ld hl,(PvLen)
  call by16
  ld (PvN),hl
  pop de
  add hl,de
  ld (ImNames),hl
  ld de,TmpFcb   ; No NAME.X01 yet.
  ld hl,Types
  call imOpen
  ld hl,Exists
  ccf
  ret c
  ld hl,(ImNames)   ; Room for them all
  ld de,64       ; and some more,
  add hl,de
  ex de,hl
  ld hl,256

.cap:            ; at most.
  push hl
  ld b,h
  ld c,l
  srl b
  rr c
  srl b
  rr c
  srl b
  rr c
  or a
  sbc hl,bc
  or a
  sbc hl,de
  pop hl
  jr nc,.capped
  add hl,hl
  ld a,h
  cp 8
  jr c,.cap
  jr nz,.full
  ld h,6
  jr .cap

.full:
  ld hl,1344+64
  sbc hl,de      ; NC at .full
  ld hl,TooMany
  ret c
  ld hl,SYMMAX

.capped:
  ld (ImCap),hl

; The map dies before the COM load.
; Every slot has a two-byte ordinal.

  ld hl,$100
  ld (ImMap),hl
  ld hl,(Ceiling)
  dec h
  ld de,(ImLen)
  or a
  sbc hl,de
  jr nc,.fits
  ld hl,NoRoom
  ret

.fits:
  call imNew     ; The project, empty.
  ld hl,NoMake
  ret c
  call pjLoad
  ld hl,NoMake
  jp c,.fail
  call btClear
  ld hl,NoRoom
  jr c,.fail
  call psInit
  call imBody
  jr c,.imErr
  call psFinish
  jr c,.imErr
  call btSave
  call xtWrite
  jr c,.imErr
  call cFlush
  ld a,(CErr)
  or a
  jr z,.loaded

.imErr:
  jr .err

.loaded:

; Check the total before reading any
; image bytes into the guest area.

  ld hl,(PjLen)
  ld de,(ImLen)
  or a
  sbc hl,de
  ld hl,BadSum
  jr nz,.fail
  ld hl,ImType
  call imgOpen
  ld hl,NoImage
  jr c,.fail
  call imgLoad
  ld hl,BadSum
  jr c,.fail
  ld hl,(ImSum)
  or a
  sbc hl,de
  ld hl,BadSum
  jr nz,.fail

; Editor checks fields after loading
; the saved private table header.

  ld a,1
  ld (RcOk),a
  ld hl,(PjLen)
  ld de,(ImLen)
  or a
  sbc hl,de
  ld hl,BadSum
  jr nz,.fail
  call tSum
  ld hl,(ImSum)
  or a
  sbc hl,de
  ld hl,BadSum
  jr nz,.fail
  call pjSave
  ld hl,NoMake
  jr c,.fail
  ld hl,Made
  ret

.err:
  ld hl,NoMake

.fail:
  push hl
  ld de,TmpFcb   ; No NAME.X01 then.
  ld hl,Types
  call mkFcb
  ld c,F_DEL
  call BDOS
  pop hl
  ret

; HL divided by 16.

by16:
  ld b,4

.shift:
  srl h
  rr l
  djnz .shift
  ret

; Open the FCB at DE for TgtName and the
; type at HL. Carry if it is not there.

imOpen:
  call mkFcb
  ld c,F_OPEN
  call BDOS
  inc a
  scf
  ret z
  or a
  ret

; The project's files, as pjNew makes
; them, with ImCap slots at ImOrg.

imNew:
  ld hl,Types+3  ; NAME.LIN.
  call wrEmpty
  ret c
  ld hl,Types+6  ; NAME.REF.
  call wrEmpty
  ret c
  call wrOpen    ; NAME.SYM.
  ret c
  ld a,(FreshTbl)
  or a
  jr nz,.close   ; Import fills SYM.
  call lbZero
  ld hl,(ImCap)  ; 8 slots a record.
  srl h
  rr l
  srl h
  rr l
  srl h
  rr l
  ld b,l

.sym:
  push bc
  ld bc,LineBuf
  call wrRec
  pop bc
  ret c
  djnz .sym

.close:
  ld hl,Types+9
  call wrClose
  ret c
  ld hl,(ImOrg)
  ld (PjOrg),hl
  ld hl,PjLen
  ld b,H_FLT+2-H_LEN
  call zeroB
  ld hl,(ImCap)
  ld (PjCap),hl
  jp pjHead

; The lines: the names kept first, then
; each statement. Carry and A an error.
; After the ordinal map and the short
; calculation stream, before COM load.
; Fourteen live bytes per disk slot.

Batch     EQU   $1700
BatchEnd  EQU   Batch+SYMMAX*14

btClear:
  ld a,(PjCap+1)    ; 1, 2, 4 or 6
  ld c,a
  add a,a
  add a,a
  add a,a
  sub c
  add a,a        ; 14 bytes a slot
  ld b,a
  add a,Batch/256   ; the end's page

; Save works to 6000h, so what opens
; must have that and a page more.

  cp $61
  jr nc,.end
  ld a,$61

.end:
  ld c,a
  ld a,(Ceiling+1)
  cp c
  ret c
  ld hl,Batch
  ld d,h
  ld e,1
  ld c,l
  dec bc
  ld (hl),l
  ldir
  ret

; Same HL contract as symAt and symKd.

btKind:
  call btAt
  ld de,8
  add hl,de
  ret

btAt:
  push de
  add hl,hl
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,hl
  or a
  sbc hl,de
  ld de,Batch
  add hl,de
  pop de
  ret

; Pack eight slots per disk record.
; Import fills the file from record 0.

btSave:
  ld hl,(PjCap)
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld b,h         ; Capacity / 8.
  ld hl,0
  ld de,Batch

.loop:
  push bc
  push hl
  ld a,FSYM
  call cGet
  ex de,hl
  ld a,8

.slot:
  ld bc,14
  ldir
  push af
  xor a
  ld (de),a
  inc de
  ld (de),a
  inc de
  pop af
  dec a
  jr nz,.slot
  ex de,hl
  call cDirty
  pop hl
  inc hl
  pop bc
  djnz .loop
  ret

; XText holds a private record header.
; Clear every gap before writing it.

xtWrite:
  ld (AsSp),sp
  ld hl,(ImNames)
  add hl,hl
  inc h          ; End of ordinal map.
  ld de,XCode
  call xtZero
  ld hl,(XOut)
  ld de,Batch
  call xtZero
  ld hl,(NmN)
  ld (XText),hl
  ld hl,(ImNames)
  ld (XText+2),hl
  ld hl,(PjCap)
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld de,(XOut)   ; File offset of
  add hl,de      ; end of code.
  ld (XText+4),hl
  ld hl,(XOut)
  ld de,127
  add hl,de
  add hl,hl
  ld b,h         ; Whole records.
  ld a,(PjCap+1)
  rrca
  rrca
  rrca
  ld l,a         ; Capacity / 8.
  ld h,0
  ld de,$100

.next:

; The file has a page more before the
; stream. Write the last gap twice.

  ld a,l
  and 31
  cp 26
  jr nz,.same
  dec d

.same:
  push bc
  push hl
  ld a,FSYM
  call cGet
  ex de,hl
  ld bc,128
  ldir
  ex de,hl
  call cDirty
  pop hl
  inc hl
  pop bc
  djnz .next

; Form the Editor's tables and write the
; copy. The names, their map and the
; code stream in guest memory are done.
; Without a copy E walks the rows, so a
; failure here is not one of the import.

CoBuf     EQU   $400
CoLen     EQU   4096

coWrite:
  call coMark    ; at a whole block
  ld hl,CoBuf
  ld de,CoBuf+1
  ld bc,CoLen-1
  ld (hl),0
  ldir
  exx
  ld hl,CoBuf+3072  ; states
  ld c,1
  exx
  ld hl,Batch+8  ; kind, sign, value
  ld de,CoBuf

.slot:
  ld a,(hl)
  inc hl
  or a
  jr z,.state    ; no definition
  dec a
  ld a,3
  jr z,.state    ; label
  ld a,(hl)
  inc a          ; equate, 2 if negative

.state:
  inc hl
  ldi
  ldi
  exx
  ld b,a
  inc b
  ld a,(hl)
  jr .in

.add:
  add a,c

.in:
  djnz .add
  ld (hl),a
  inc hl
  bit 1,h        ; 512 slots a bank
  jr z,.same
  ld h,CoBuf/256+12
  sla c
  sla c

.same:
  exx
  ld bc,10
  add hl,bc
  ld a,(PjCap+1)
  add a,a
  add a,CoBuf/256
  cp d
  jr nz,.slot
  ld hl,CkBuf
  ld de,CoBuf+3584
  ld bc,480
  ldir
  ld a,(CoN)
  ld (de),a
  inc de
  inc de
  ld hl,PjLen
  ld c,14
  ldir
  call coSum
  call wrOpen
  jr c,.none
  ld hl,CoBuf
  ld de,CoLen
  call wrMem
  jr c,.none
  ld hl,Copy
  call wrClose
  sbc a,a
  inc a
  ld (CoGood),a

.none:
  or a
  ret

; The sum of the block, for its readers.
; The Editor and the Debugger take their
; tables only when they give it.

coSum:
  ld de,CoBuf
  ld hl,0
  ld a,16

.part:
  push af
  ld c,255
  call crcBytes
  pop af
  dec a
  jr nz,.part
  ld (CoCrc),hl
  ret
CoCrc:    DW    0

crcBytes:

.byte:
  ld a,(de)
  inc de
  xor h
  ld b,a
  rrca
  rrca
  rrca
  rrca
  and 15
  xor b          ; x ^= x >> 4
  ld b,a
  rlca
  rlca
  rlca
  rlca
  and $F0
  xor l
  ld h,a
  ld a,b
  rlca
  rlca
  rlca
  rlca
  rlca
  ld l,a
  and 31
  xor h
  ld h,a
  ld a,l
  and $E0
  xor b
  ld l,a
  dec c
  jr nz,.byte
  ret

; At each 128th row keep its line, its
; offset and its first reference.

coMark:
  ld hl,(PjLines)
  ld a,l
  and 127
  ret nz
  ld a,(CoN)
  inc a
  ld (CoN),a
  call .word
  ld hl,(PjLen)
  call .word
  ld hl,(PjRefs)

.word:
  ex de,hl
  ld hl,(CoAt)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (CoAt),hl
  ret
CoAt:     DW    CkBuf
CoN:      DB    0
CoGood:   DB    0

; HL first unused, DE exclusive end.

xtZero:
  xor a
  sbc hl,de
  ret z
  jr nc,probeBad
  add hl,de

.loop:
  xor a
  ld (hl),a
  inc hl
  ld a,h
  cp d
  jr nz,.loop
  ld a,l
  cp e
  jr nz,.loop
  ret

probeBad:
  ld a,7
  jp asErr

imBody:
  xor a
  ld (VwEd),a
  ld hl,(ImMap)  ; No symbols yet.
  ld bc,(ImNames)

.none:
  ld a,b
  or c
  jr z,.kept
  ld (hl),$FF
  inc hl
  ld (hl),$FF
  inc hl
  dec bc
  jr .none

.kept:
  ld hl,0

.name:
  ld de,(NmN)
  or a
  sbc hl,de
  add hl,de
  jr nc,.stmts
  push hl
  call imKeep
  pop hl
  ret c
  inc hl
  jr .name

.stmts:

; Keep the statement extent when a
; symbol lookup seeks in the TBG.

  ld hl,TbFcb
  ld de,StFcb
  ld bc,FCBLEN
  ldir
  ld hl,(StFirst)
  ld (SRec),hl
  xor a
  ld (SLeft),a
  ld hl,0
  ld (SPos),hl
  ld (ImPb),hl
  ld hl,TbFcb
  ld de,ImFcb
  ld bc,FCBLEN
  ldir
  xor a
  ld (DirOff),a

.stmt:
  ld hl,(StLen)
  ld a,(StHigh)
  or h
  or l
  jr nz,.row
  ld hl,(SecTab+10)
  ld a,h
  or l
  ret z
  scf
  ret

.row:
  call imStmt
  ret c
  jr .stmt

; Global name HL: its symbol now, if the
; Editor can hold the name as it is.
; Each label must agree with the next
; address and absolute name in section
; 2.

DirOff:   DB    0

dirNext:
  ld hl,(SecTab+10)
  ld de,4
  or a
  sbc hl,de
  jr c,.bad
  ld (SecTab+10),hl
  ld a,(DirOff)
  or a
  jr nz,.have
  ld hl,(SecTab+8)
  push hl
  inc hl
  ld (SecTab+8),hl
  pop hl
  ld de,ImFcb
  ld bc,DirBuf
  call recRead
  jr c,.bad
  xor a

.have:
  ld e,a
  ld d,0
  add a,4
  and 127
  ld (DirOff),a
  ld hl,DirBuf
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  push hl
  ld hl,(PjLen)
  ld bc,(ImOrg)
  add hl,bc
  ld b,h
  ld c,l
  pop hl
  ld a,d
  cp b
  jr nz,.bad
  ld a,e
  cp c
  jr nz,.bad
  ld de,(ImF)
  ld bc,(PvFirst)
  ld a,d
  cp b
  jr nz,.global
  ld a,e
  cp c

.global:
  ld de,(ImX)
  jr nz,.id
  set 7,d

.id:
  ld a,(hl)
  cp e
  jr nz,.bad
  inc hl
  ld a,(hl)
  cp d
  ret z

.bad:
  ld a,7
  jp asErr

imKeep:
  ld (AsSp),sp
  push hl
  ld de,(NmFirst)
  call ent
  push hl
  ld de,11       ; Case mask.
  add hl,de
  ld a,(hl)
  or a
  call nz,rich
  pop hl
  call nmTake
  call nmOk
  pop hl
  ret nz
  push hl
  ld de,AsDefN
  call intern
  ex de,hl
  pop hl
  jp mapSet

; One statement record: its lines. Carry
; and A an error.

imStmt:
  ld (AsSp),sp
  ld hl,0
  ld (SPos),hl
  dec hl
  ld (SEnd),hl
  call sByte     ; Its length.
  push af
  sub 3
  cp 14
  call nc,insBad
  pop af
  ld l,a
  ld h,0
  or a
  call z,sWord
  ld (SEnd),hl
  ld de,(SPos)
  or a
  sbc hl,de
  ld a,7
  jp c,asErr
  xor a
  ld (AsDefK),a
  ld (AsRefN),a
  ld (AsDefS),a
  ld (ImText),a
  ld hl,NONE
  ld (EdDefId),hl
  call sByte
  ld (ImKb),a
  and 31
  ld (ImK),a
  call insShape
  call classify
  call sCount    ; Bytes placed.
  ld (ImCnt),hl
  ld a,(ImK)
  cp 12
  jr c,.def

; Non-emitting metadata cannot move
; the COM cursor.

  ld a,h
  or l
  ld a,E_LINE
  jp nz,asErr
  jp insFile

.def:
  ld a,(ImKb)
  and 32
  jr z,.fields
  call sRef
  push af
  push hl
  jr c,.named
  ld a,(ImK)
  cp 10
  jr z,.named
  call sWord     ; The scope's first
  ld (ImPb),hl   ; private.

.named:
  pop hl
  pop af
  call imName
  ld (EdDefId),hl
  ld a,(ImK)
  cp 10
  call nz,dirNext
  ld a,1
  ld (AsDefK),a
  ld a,(ImK)
  cp 10
  jr nz,.fields
  ld hl,(ImX)    ; An equate: its value
  ld de,(ImF)    ; and sign.
  call ent
  ld de,8
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld (AsDefV),de
  ld a,(hl)
  rrca
  rrca
  and 1
  ld (AsDefS),a
  ld a,2
  ld (AsDefK),a

.fields:
  ld hl,(SPos)
  ld de,(SEnd)
  or a
  sbc hl,de
  jp nc,.line
  call sByte
  ld (ImOff),a
  call sByte
  ld (ImFb),a
  and $8F
  cp 2           ; number or bare name
  call nc,rich
  and 15
  cp 8
  jr c,.safe
  ld a,E_LINE
  jp asErr

.safe:
  cp 8
  jp nc,.rest    ; Not known: the rest
  or a           ; is skipped.
  jr nz,.form
  call sByte     ; A number's style:
  cp 3           ; a character in a
  jr nz,.minus   ; word, $10, sets bit 4
  ld a,(ImFb)    ; and one in a byte,
  rrca           ; $30, does not.
  cpl

.minus:
  bit 4,a
  jr z,.unsigned
  ld (ImText),a

.unsigned:
  cp 1
  jr z,.style
  cp $21
  call nz,rich

.style:
  ld a,(ImFb)    ; and in no field its
  and $70        ; value.
  call z,sWord
  jr .fields

.form:
  cp 5
  jr c,.ref
  cp 7
  jr z,.text
  ld (XFixed),a

; Keep the position of the text count
; relative to this statement, plus
; the length of the expression.

  ld hl,(SPos)
  push hl
  call sCount
  ld (ImExtra),hl
  call xCompile
  pop de
  ld hl,ImFb
  bit 1,(hl)     ; Form 6: a name.
  jr nz,.keep
  inc (hl)       ; 5 with $ is as 6.
  ld a,(XFixed)
  or a
  jr z,.keep
  ld (ImText),a  ; Numbers alone.
  ld hl,(XStart)
  ld (XOut),hl
  jr .nextFld

.keep:
  ex de,hl
  jr .put

.text:
  call sCount
  jr .string

.ref:
  call sRef
  call imName
  push hl
  ld a,(ImFb)
  and 15
  dec a
  ld hl,0
  call nz,sWord
  ld (ImExtra),hl
  pop hl

.put:
  call imRef

.nextFld:
  jp .fields

; Accept a single DB field at offset
; zero covering the entire statement.
; Mixed items keep the byte layout.

.string:
  ld de,(ImCnt)
  or a
  sbc hl,de
  jr nz,.nextFld
  ld a,(ImOff)
  or d           ; one-byte length
  jr nz,.nextFld
  ld a,e
  or a
  jr z,.nextFld
  ld a,(ImK)
  dec a
  jr nz,.nextFld
  ld hl,(SPos)
  ld de,(SEnd)
  sbc hl,de      ; OR above clears C
  jr nz,.nextFld
  ld a,5
  jr .kind

.rest:
  call sSkip

.line:

; Code 0, DB 1, DW 2, no bytes 1. Add 8
; when the source is not the bytes: a
; text, gap or expression.

  ld a,(ImK)
  or a
  jr z,.kind
  cp 3
  jr c,.data
  cp 8
  ld a,1
  jr nc,.kind
  jr .fixed

.data:
  ld b,a
  ld a,(ImText)
  or a
  ld a,b
  jr z,.kind

.fixed:
  or 8

.kind:
  ld (AsKind),a
  ld hl,(ImCnt)
  ld a,h
  or a
  jr z,.last
  ld a,9         ; Over 255 bytes: DB
  ld (AsKind),a  ; lines of 255, with

.long:
  ld de,256
  or a
  sbc hl,de
  add hl,de
  jr c,.last
  push hl
  ld a,255
  call imAdd
  xor a
  ld (AsRefN),a
  ld (AsDefK),a
  ld hl,NONE
  ld (EdDefId),hl
  pop hl
  ld de,255
  or a
  sbc hl,de
  jr .long

.last:
  ld a,l
