; NAME.COM, or NAME.BIN: a new project
; NAME from that image and NAME.TBG,
; TAS's debug file for it. A line is
; made for each statement: a label or an
; equate, and a reference for each field
; that is a name alone. A private name,
; a name of hex digits alone and one the
; Editor cannot hold are renamed; other
; names keep their names. The image is
; loaded at its origin. HL is left the
; message to print.

F_SIZE    EQU   35  ; File size.

imMain:
  ld hl,FCBTYPE
  ld de,ImType
  ld bc,3
  ldir
  ld de,TbFcb    ; NAME.TBG: its last
  ld hl,TbgType  ; record, the header.
  call imOpen
  jr nc,.tbg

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
  ld a,(hl)      ; Header flags.
  and 1
  ld (HasNotes),a
  ld hl,(NmRec+6)   ; The origin.
  ld (ImOrg),hl
  ex de,hl
  ld hl,(NmRec+8)   ; The end.
  or a
  sbc hl,de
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

; Only the statement stream can run
; beyond 64 KiB. Save its high byte
; in the unused kind-zero entry.

  ld a,(ix+0)
  cp 4
  ld a,(ix+6)
  jr nz,.small
  ld (StHigh),a
  xor a

.small:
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

; The rounded stream must end before
; the header. R still names it.

  ld a,(StHigh)
  ld de,127
  add hl,de
  adc a,0
  jp c,.bad
  jp m,.bad
  add hl,hl
  rla            ; Divide by 128.
  ld l,h
  ld h,a
  ld de,(StFirst)
  add hl,de
  jp c,.bad
  ex de,hl
  ld hl,(TbFcb+FCB_R)
  or a
  sbc hl,de
  jp c,.bad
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
  ld de,(ImNames)   ; Room for them all,
  ld hl,8        ; seven eighths full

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
  bit 4,h        ; Past 2048 slots.
  jr z,.cap
  ld hl,TooMany
  ret

.capped:
  ld (ImCap),hl
  ld hl,(ImNames)   ; A word a name, at
  add hl,hl      ; the top: each one's
  ex de,hl       ; symbol.
  ld hl,WkBase
  or a
  sbc hl,de
  jr c,.room     ; Map below zero.
  ld (ImMap),hl
  ld hl,(ImLen)  ; The image, below,
  ld de,127      ; in whole records.
  add hl,de
  jr c,.room
  ld a,l
  and $80
  ld l,a

; Read once into the final location.
; Neither a DMA record nor the image
; can reach the map or the work area.

  ld de,(ImOrg)
  ld a,d
  or a
  jr z,.room
  ld (ImBuf),de
  add hl,de
  jr c,.room
  ld (ImTop),hl
  ex de,hl
  ld hl,(ImMap)
  or a
  sbc hl,de
  jr nc,.read

.room:
  ld hl,NoRoom
  ret

.read:
  ld de,ImFcb
  ld hl,ImType
  call imOpen

.noImg:
  ld hl,NoImage
  ret c
  ld hl,0
  ld bc,(ImBuf)

.rec:
  push hl
  ld h,b
  ld l,c
  ld de,(ImTop)
  or a
  sbc hl,de
  pop hl
  jr z,.sum
  push hl
  push bc
  ld de,ImFcb
  call recRead
  pop bc
  pop hl
  jr c,.noImg
  inc hl
  ld a,c
  add a,128
  ld c,a
  jr nc,.rec
  inc b
  jr .rec

.sum:

; A valid prefix can also be a
; stale image with extra records.

  push hl
  ld de,ImFcb
  ld c,F_SIZE
  call BDOS
  pop hl
  ld de,(ImFcb+FCB_R)
  or a
  sbc hl,de
  ld a,(ImFcb+FCB_R+2)
  or h
  or l
  ld hl,BadSum
  ret nz
  ld hl,(ImBuf)  ; The TBG's sum.
  ld (PjOrg),hl
  ld hl,(ImLen)
  ld (PjLen),hl
  call tSum
  ld hl,(ImSum)
  or a
  sbc hl,de
  ld hl,BadSum
  ret nz
  call imNew     ; The project, empty.
  ld hl,NoMake
  ret c
  call pjLoad
  ld hl,NoMake
  jr c,.fail
  call imBody
  jr c,.err
  call recon     ; The same image?
  jr c,.err
  ld hl,(PjFlt)
  ld a,h
  or l
  jr nz,.err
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
  push af
  ld hl,NoMake
  call puts
  pop af
  ld l,a
  ld h,0
  call putDec
  ld hl,Nothing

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
  call sBegin
  ld (ImPb),hl
  ld hl,TbFcb
  ld de,ImFcb
  ld bc,FCBLEN
  ldir
  xor a
  ld (DirOff),a

.stmt:
  call sLimit
  jr c,.row
  ld hl,(SecTab+10)
  ld a,h
  or l
  ret z
  scf
  ret

.row:
  ret nc
  call imStmt
  ret c
  jr .stmt

; Each label must agree with the next
; address and absolute name in section
; 2.

DirOff:   DB    0
DirBuf:   DS    128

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

; Global name HL: its symbol now, if the
; Editor can hold the name as it is.

imKeep:
  ld (AsSp),sp
  push hl
  ld de,(NmFirst)
  call ent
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

sBegin:
  ld hl,(StFirst)
  ld (SRec),hl
  xor a
  ld (SLeft),a
  ld (SPage),a
  ld hl,0
  ld (SPos),hl
  ret

; Carry while there are bytes left.

sLimit:
  ld a,(SPage)
  ld hl,StHigh
  cp (hl)
  ret nz
  ld hl,(SPos)
  ld de,(StLen)
  sbc hl,de
  ret

; One statement record: its lines. Carry
; and A an error.

imStmt:
  ld (AsSp),sp
  call sHeader
  jr imFields

sHeader:

; A record is at most 65535 bytes.
; SEnd can wrap, as sByte enforces
; equality before each record byte.

  ld hl,(SPos)
  push hl
  call sRaw
  ld l,a
  ld h,0
  or a
  jr nz,.short
  call sRaw
  ld l,a
  call sRaw
  ld h,a
  or a
  jr nz,.ready
  ld a,l
  cp 5
  jr .check

.short:
  cp 3

.check:
  ld a,7
  jp c,asErr

.ready:
  pop de
  add hl,de
  ld (SEnd),hl
  xor a
  ld (AsDefK),a
  ld (AsRefN),a
  ld (AsDefS),a
  ld hl,NONE
  ld (EdDefId),hl
  call sByte
  ld (ImKb),a
  and 31
  ld (ImK),a
  call sCount    ; Bytes placed.
  ld (ImCnt),hl
  ld a,(ImK)
  ret

imFields:
  cp 12
  jr c,.def
  ld a,h         ; Metadata emits
  or l           ; no image bytes.
  ld a,7
  jp nz,asErr
  jp sSkip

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
  jp z,.line
  call sByte
  ld (ImOff),a
  call sByte
  ld (ImFb),a
  and 15
  cp 8
  jr nc,.rest    ; Not known: the rest
  or a           ; is skipped.
  jr nz,.form
  call sByte     ; A number's style,
  ld a,(ImFb)    ; and in no field its
  and $70        ; value.
  call z,sWord
  jr .fields

.form:
  cp 5
  jr c,.ref
  push af        ; A string's length,
  call sCount    ; or a text's, then
  pop af         ; the text.
  cp 7
  jr z,.string
  call sSkipN
  jr .fields

.ref:
  call sRef
  push af
  ld a,(ImFb)
  and 15
  dec a
  jr z,.name
  pop af
  call sWord     ; The addend.
  jr .fields

.name:
  ld a,(ImK)
  cp 3
  jr c,.data
  pop af
  jr .fields

.data:
  pop af
  call imName
  call imRef

.nextFld:
  jr .fields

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
  ld a,(ImK)     ; Code 0, DW 2, the
  or a           ; rest 1.
  jr z,.kind
  cp 2
  jr z,.kind
  ld a,1

.kind:
  ld (AsKind),a
  ld hl,(ImCnt)
  ld a,h
  or a
  jr z,.last
  ld a,1         ; Over 255 bytes: DB
  ld (AsKind),a  ; lines of 255, with
  xor a          ; no references, the
  ld (AsRefN),a  ; first defining.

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

; A line of A bytes from the image, at
; the end.

imAdd:
  ld (AsLen),a
  ld hl,(PjLines)
  ld (EdFirst),hl
  jp replace

; A reference to symbol HL at ImOff.

imRef:
  ex de,hl
  ld a,(AsRefN)
  cp REFMAX
  ld a,3         ; More than 15.
  jp nc,asErr
  ld hl,AsRefs
  ld a,(AsRefN)
  inc a
  ld (AsRefN),a
  ld bc,REFSZ

.at:
  dec a
  jr z,.put
  add hl,bc
  jr .at

.put:
  ld a,(ImOff)
  ld (hl),a
  inc hl
  ld a,(ImK)     ; DW a word, DB a
  ld c,1         ; byte, code as the
  cp 2           ; field says.
  jr z,.field
  ld c,3
  dec a
  jr z,.field
  ld a,(ImFb)
  rrca
  rrca
  rrca
  rrca
  and 7
  ld c,a

.field:
  ld (hl),c
  inc hl
  ld (hl),0      ; Not fixed.
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; HL the symbol for name HL of NAME.TBG,
; a private one of the scope at ImPb if
; carry; made and renamed if new.

imName:
  ld de,(NmFirst)
  ld bc,0
  jr c,.priv
  push de
  ld de,(NmN)
  jr .bound

.priv:
  ld de,(ImPb)
  add hl,de
  ld a,7
  jp c,asErr
  ld de,(PvFirst)
  ld bc,(NmN)

.got:
  push de
  ld de,(PvN)

.bound:
  or a
  sbc hl,de
  ld a,7
  jp nc,asErr
  add hl,de
  pop de
  ld (ImX),hl    ; Its entry,
  ld (ImF),de    ; its section,
  add hl,bc      ; its word.
  push hl
  add hl,hl
  ld de,(ImMap)
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  and e
  inc a
  ex de,hl
  pop de
  ret nz
  push de
  ld hl,(ImX)
  ld de,(ImF)
  call ent
  call nmTake
  call imRen
  ex de,hl
  pop hl

; Word HL of the map to DE; HL left DE.

mapSet:
  add hl,hl
  ld bc,(ImMap)
  add hl,bc
  ld (hl),e
  inc hl
  ld (hl),d
  ex de,hl
  or a
  ret

; The name at AsDefN, renamed: a digit
; first gets _ before it, a name of hex
; digits alone gets _ after it, then a
; number from 1 is added until the name
; is one the Editor holds and no symbol
; has; cut to 8 characters before what
; is added. HL its symbol, made.

imRen:
  call nmHex     ; Hex alone?
  ld a,0
  jr nz,.hexed
  ld a,'_'

.hexed:
  ld (RnHex),a
  ld hl,RnBase
  ld b,10

.blank:
  ld (hl),' '
  inc hl
  djnz .blank
  ld hl,AsDefN
  ld de,RnBase
  ld a,(hl)
  sub '0'
  cp 10
  jr nc,.copy
  ld a,'_'
  ld (de),a
  inc de
  xor a          ; Not hex then.
  ld (RnHex),a

.copy:
  ld bc,8
  ldir
  xor a
  ld (RnI),a

.try:
  ld hl,AsDefN   ; The suffix, at
  ld b,8         ; RnSuf, C long.

.clear:
  ld (hl),' '
  inc hl
  djnz .clear
  ld hl,RnSuf
  ld c,0
  ld a,(RnHex)
  or a
  jr z,.number
  ld (hl),a
  inc hl
  inc c

.number:
  ld a,(RnI)
  or a
  jr z,.cut
  cp 10
  jr c,.unit
  ld b,'0'

.tens:
  inc b
  sub 10
  cp 10
  jr nc,.tens
  ld (hl),b
  inc hl
  inc c

.unit:
  add a,'0'
  ld (hl),a
  inc c

.cut:
  ld a,8         ; 8 less the suffix,
  sub c          ; from the base.
  ld b,a
  ld hl,RnBase
  ld de,AsDefN

.base:
  ld a,(hl)
  cp ' '
  jr z,.based
  ld (de),a
  inc hl
  inc de
  djnz .base

.based:
  ld hl,RnSuf
  ld b,0
  ld a,c
  or a
  jr z,.made
  ldir

.made:
  call nmOk
  jr nz,.again
  ld a,ED_FIND   ; Not a symbol yet?
  ld (VwEd),a
  ld de,AsDefN
  call intern
  ld a,0
  ld (VwEd),a
  jr nc,.again
  ld de,AsDefN
  jp intern

.again:
  ld hl,RnI
  inc (hl)
  ld a,(hl)
  cp 100
  jr c,.try
  ld a,1
  jp asErr

; Copy the 8-byte name at HL to AsDefN,
; zeros as blanks.

nmTake:
  ld de,AsDefN
  ld b,8

.char:
  ld a,(hl)
  or a
  jr nz,.put
  ld a,' '

.put:
  ld (de),a
  inc hl
  inc de
  djnz .char
  ret

; Z if the Editor holds the name at
; AsDefN as it is: a letter or _ first,
; then letters, digits and _; not hex
; digits alone, and not a register or a
; condition.

nmOk:
  ld hl,AsDefN
  ld a,(hl)
  call nmStart
  jr c,.no
  ld b,8

.char:
  ld a,(hl)
  cp ' '
  jr z,.end
  call nmChar
  jr c,.no
  inc hl
  djnz .char

.end:
  call nmHex
  jr z,.no
  ld a,(AsDefN+2)
  cp ' '
  jr nz,.yes     ; Longer than any.
  ld de,(AsDefN)
  ld hl,KwTab
  ld b,KWN

.kw:
  ld a,(hl)
  inc hl
  cp e
  jr nz,.kwNext
  ld a,(hl)
  cp d
  jr z,.no

.kwNext:
  inc hl
  djnz .kw

.yes:
  xor a
  ret

.no:
  or 1
  ret

KwTab:    DB    "A B C D E H L I R Z P"
          DB    " M "
          DB    "BCDEHLSPAFIXIYNZNCPOPE"
KWN       EQU   23

; HL the entry, in NmRec, of entry HL of
; the section at record DE: 8 a record.

ent:
  ld a,l
  and 7
  push af
  srl h
  rr l
  srl h
  rr l
  srl h
  rr l
  add hl,de
  ld de,(NmTag)
  or a
  sbc hl,de
  add hl,de
  jr z,.have
  ld (NmTag),hl
  ld de,TbFcb
  ld bc,NmRec
  call recRead
  ld a,7         ; Not read.
  jp c,asErr

.have:
  pop af
  add a,a
  add a,a
  add a,a
  add a,a
  ld l,a
  ld h,0
  ld de,NmRec
  add hl,de
  ret

; A reference in a record: HL its
; number, carry if private.

sRef:
  call sWord
  bit 6,h
  call nz,sByte  ; Its case.
  ld a,h
  rlca
  push af
  and $7E
  rrca
  ld h,a
  pop af
  ret

; A count: a byte, or 255 and a word.
; HL.

sCount:
  call sByte
  ld l,a
  ld h,0
  inc a
  ret nz

; A word of the statements. HL.

sWord:
  call sByte
  ld l,a
  call sByte
  ld h,a
  ret

; Skip to the record's end, SEnd.

sSkip:
  ld hl,(SEnd)
  ld de,(SPos)
  or a
  sbc hl,de
  ret z

; Skip HL bytes.

sSkipN:
  ld a,h
  or l
  ret z
  call sByte
  dec hl
  jr sSkipN

; A the next byte of the statements.
; Keeps BC, DE and HL.

sByte:
  push hl
  push de
  ld hl,(SPos)
  ld de,(SEnd)
  or a
  sbc hl,de
  pop de
  pop hl
  ld a,7
  jp z,asErr

; Only a length prefix can start at
; the end of the previous record.

sRaw:
  push bc
  push de
  push hl
  call sLimit
  ld a,7
  jp nc,asErr
  ld a,(SLeft)
  or a
  jr nz,.have
  ld hl,(SRec)
  push hl
  inc hl
  ld (SRec),hl
  pop hl
  ld de,TbFcb
  ld bc,OutBuf
  call recRead
  ld a,7
  jp c,asErr
  ld hl,OutBuf
  ld (SPtr),hl
  ld a,128

.have:
  dec a
  ld (SLeft),a
  ld hl,(SPos)
  inc hl
  ld (SPos),hl
  ld a,h
  or l
  jr nz,.same
  ld hl,SPage
  inc (hl)

.same:
  ld hl,(SPtr)
  ld a,(hl)
  inc hl
  ld (SPtr),hl
  pop hl
  pop de
  pop bc
  ret

NoTbgIn:  DB    "No version 4 NAME.TBG"
          DB    0
DestExt:  DB    "X01X02X03X04$$$ASM",0
Exists:   DB    "Source or work exists"
          DB    0
TooMany:  DB    "Too many names",0
NoRoom:   DB    "No room",0
NoImage:  DB    "Image not read",0
BadSum:   DB    "Image and TBG differ",0
NoMake:   DB    "Project not made ",0
Nothing:  DB    0
Made:     DB    "Project made",0

ImType:   DS    3   ; The image's type.
SecTab:   DS    4   ; By kind: first
StHigh    EQU   SecTab
SPage     EQU   SecTab+1
NmFirst:  DS    2   ; record, length.
NmLen:    DS    6
PvFirst:  DS    2
PvLen:    DS    2
StFirst:  DS    2
StLen:    DS    14
ImOrg:    DS    2
ImLen:    DS    2
ImSum:    DS    2
ImCap:    DS    2
ImMap:    DS    2   ; Symbols by name.
ImBuf:    DS    2   ; The image, read.
ImTop:    DS    2   ; DMA limit.
ImNames:  DS    2
NmN:      DS    2
PvN:      DS    2
NmTag:    DS    2   ; NmRec's record.
ImPb:     DS    2   ; The scope's base.
ImX:      DS    2
ImF:      DS    2
ImKb:     DS    1
ImK:      DS    1
ImCnt:    DS    2
ImOff:    DS    1
ImFb:     DS    1
SRec:     DS    2   ; The statements.
SLeft:    DS    1
SPtr:     DS    2
SPos:     DS    2
SEnd:     DS    2
RnHex:    DS    1
RnI:      DS    1
RnBase:   DS    10
RnSuf:    DS    3
TbFcb:    DS    FCBLEN
ImFcb:    DS    FCBLEN
NmRec:    DS    128
