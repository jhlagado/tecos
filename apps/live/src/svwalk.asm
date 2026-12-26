; LIVESAV's reader for the private
; working files. Lines and references
; are read in order through the cache.
; Symbol slots supply kinds, signs and
; values. Anything the general TBG
; cannot carry exactly is refused.

SYMMAX    EQU   1536
LINEMAXN  EQU   9216
NONE      EQU   $FFFF
ST_DEF    EQU   1
ST_LABEL  EQU   2
ST_NEG    EQU   4
E_ROOM    EQU   6
E_FAULT   EQU   9
F_SIZE    EQU   35

; Refuse through the exporter's stack.

exBad:
  ld a,E_FAULT
  jp exFail

; Open the FCB at DE for TgtName and
; the type at HL. Carry if absent.

imOpen:
  call mkFcb
  ld c,F_OPEN
  call BDOS
  inc a
  scf
  ret z
  or a
  ret

; HL to symbol HL's slot. Keeps BC, DE.

symAt:
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld a,FSYM
  jp tbAt

; The symbol after HL: carry while one
; is left. DE PjCap.

symNext:
  inc hl
  ld de,(PjCap)
  or a
  sbc hl,de
  add hl,de
  ret

; Z if the line read defines nothing.

symOf:
  ld hl,(LnSym)
  ld a,h
  and l
  inc a
  ret

; A state from the kind at HL: 0 free,
; 1 label, 2 equate with sign in the
; next byte. HL left at the value.

slState:
  ld a,(hl)
  inc hl
  cp 3
  jr nc,exBad
  or a
  jr z,.skip     ; named, undefined
  cp 1
  ld a,ST_DEF+ST_LABEL
  jr z,.skip
  ld a,(hl)
  and 1          ; negative equate
  add a,a
  add a,a
  or ST_DEF

.skip:
  inc hl
  ret

; Slot HL's state to A. Keeps BC, DE,
; HL.

stGet:
  push hl
  push de
  push bc
  call symAt
  ld de,8
  add hl,de
  call slState
  pop bc
  pop de
  pop hl
  ret

; DE slot HL's value. Keeps A, BC.

vtGet:
  push af
  call symAt
  ld de,10
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop af
  ret

; A label line must sit at the value
; its slot holds.

exLbl:
  ld hl,(LnSym)
  call vtGet
  ld hl,(LnAddr)
  or a
  sbc hl,de
  ret z
  jr exBad

; Start at line 0, offset 0, reference
; 0.

PKORIGIN  EQU   1

; Validated project, both files open.
; Read the header once on entry.

rowInit:
  ld (rowSp),sp
  xor a
  ld (rowCount),a
  ld hl,65535

  ld hl,0
  ld de,Fcbs+72
  call rowSeek
  ld de,rowHead
  ld b,10
  call dirCopy

; Match the open project before using
; its directory.

  ld hl,(rowHead)
  ld de,(rowWant)
  or a
  sbc hl,de
  jp nz,rowBad
  ld hl,(rowHead+2)
  ld de,(rowWant+2)
  or a
  sbc hl,de
  jp nz,rowBad

; Both readers reject the other
; directory layout before seeking.

  ld a,(rowHead+9)
  cp PKORIGIN
  jp nz,rowBad

; Original rows precede appends.

  ld hl,(rowHead)
  ld de,9217
  sbc hl,de      ; CP cleared carry
  jp nc,rowBad
  ld hl,(rowHead)
  ld de,(rowHead+7)
  or a
  sbc hl,de
  jp c,rowBad
  ret

; HL = requested zero-based line.
; A successful call leaves its line
; and fields in rowData. A failure
; drops the cursor and returns carry.

rowAt:
  ld (rowSp),sp
  ld de,(rowHead)
  or a
  sbc hl,de
  jp nc,rowBad
  add hl,de
  ld a,(rowCount)
  or a
  jr z,.seek
  ld de,(rowIndex)
  or a
  sbc hl,de
  jp z,rowNext   ; consecutive line
  add hl,de

.seek:
  ld a,l
  and 127
  ld (rowSkip),a
  ld a,l
  and 128
  ld l,a
  ld (rowIndex),hl
  ex de,hl
  ld hl,(rowHead)
  or a
  sbc hl,de      ; rows from start
  ld a,h
  or a
  jr nz,.full
  ld a,l
  cp 129
  jr c,.count

.full:
  ld a,128

.count:
  ld (rowCount),a
  push hl
  ld a,e
  add a,a
  ld l,d
  ld h,0
  adc hl,hl      ; block number
  ld d,h
  ld e,l
  add hl,hl
  add hl,de      ; directory offset
  ld de,128
  add hl,de
  xor a
  ld de,Fcbs+72
  call rowSeek
  ld de,rowStart
  ld b,3
  call dirCopy
  pop hl
  ld de,129
  or a
  sbc hl,de
  ld hl,hotEnd
  jr c,.end      ; last block
  ld de,rowStart+6
  ld b,3
  call dirCopy

; Next start must precede stream end.

  ld hl,(rowStart+6)
  ld de,(hotEnd)
  or a
  sbc hl,de
  ld a,(rowStart+8)
  ld hl,hotEnd+2
  sbc a,(hl)
  jp nc,rowBad
  ld hl,rowStart+6

.end:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)
  ex de,hl
  ld de,(rowStart)
  or a
  sbc hl,de
  ld (rowLeft),hl
  ld hl,rowStart+2
  sbc a,(hl)     ; must fit 16 bits
  jp nz,rowBad
  ld a,(hl)
  ex de,hl
  ld de,Fcbs+36
  call rowSeek
  jr rowNext

dirCopy:
  call rowByte
  ld (de),a
  inc de
  djnz dirCopy
  ret

rowNext:
  ld de,rowData
  call rowGet

; Only the source writer distinguishes
; an inserted byte from an old one.

  cp 7
  jr nz,.normal
  ld hl,1
  ld (rowData),hl
  ld hl,65535
  ld (rowData+2),hl
  jr rowReady

.normal:
  cp 255
  jr z,.long
  ld c,a
  and 7
  cp 7
  jp z,rowBad
  ld (de),a
  inc de
  ld a,c
  and $B0        ; a replaced row too
  bit 3,c
  jr z,.flags
  inc a

.flags:
  ld (de),a
  inc de
  bit 6,c
  jr z,.none
  jr .slot

.long:
  ld b,2
  call rowCopy
  call rowGet
  cp 2
  jr nc,rowBad
  or a
  jr z,.none

.slot:
  ld b,2
  call rowCopy
  jr .refs

.none:

; The writer advances WKey for every
; original row, including labels.

  ld hl,$DB00
  ld a,l
  ld (de),a
  inc de
  ld a,h
  ld (de),a
  inc de

.refs:
  ld a,(rowData+1)
  and 15
  jr z,rowReady
  ld b,a

.field:
  push bc
  call rowGet
  cp 255
  jr z,.literal
  cp $F0
  jr nc,rowBad
  ld c,a
  and 15
  ld (de),a
  inc de
  ld a,c
  rrca
  rrca
  rrca
  rrca
  and 15
  ld (de),a
  inc de
  xor a
  ld (de),a
  inc de
  inc a
  ld (de),a
  inc de
  ld b,2
  call rowCopy
  xor a
  ld (de),a
  inc de
  ld (de),a
  inc de
  jr .more

.literal:
  ld b,8
  call rowCopy

.more:
  pop bc
  djnz .field

rowReady:
  ld hl,(rowIndex)
  inc hl
  ld (rowIndex),hl
  ld hl,rowCount
  dec (hl)
  jr nz,.more
  ld hl,(rowLeft)
  ld a,h
  or l
  jr nz,rowBad

.more:
  ld hl,rowSkip
  ld a,(hl)
  or a
  ret z
  dec (hl)
  jp rowNext

rowBad:
  xor a
  ld (rowCount),a
  ld sp,(rowSp)
  scf
  ret

rowCopy:
  call rowGet
  ld (de),a
  inc de
  djnz rowCopy
  ret

; A:HL byte offset, DE opened FCB.
; Rotate the low offset bit of each
; higher byte into the record number.

rowSeek:
  ld (rowFile),de
  ld c,a
  ld a,l
  and 127
  ld (rowPos),a
  ld a,l
  add a,a
  ld l,h
  ld h,c
  adc hl,hl
  ld a,0
  adc a,0
  ex de,hl
  ld bc,33
  add hl,bc
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),a
  xor a
  ld (rowAvail),a
  ret

rowGet:
  ld hl,(rowLeft)
  ld a,h
  or l
  jr z,rowBad
  dec hl
  ld (rowLeft),hl

; Keep BC, DE and HL across refills.

rowByte:
  push hl
  ld a,(rowAvail)
  or a
  jr nz,.take
  push bc
  push de
  ld de,rowBuf
  ld c,26
  call 5
  ld de,(rowFile)
  ld c,33
  call 5
  or a
  jr nz,rowBad
  ld hl,(rowFile)
  ld de,33
  add hl,de
  inc (hl)
  jr nz,.filled
  inc hl
  inc (hl)
  jr nz,.filled
  inc hl
  inc (hl)

.filled:
  pop de
  pop bc
  ld a,(rowPos)
  ld hl,rowBuf
  add a,l
  ld l,a
  jr nc,.ptr
  inc h

.ptr:
  ld (rowPtr),hl
  ld a,(rowPos)
  neg
  add a,128
  ld (rowAvail),a
  xor a
  ld (rowPos),a

.take:
  ld hl,rowAvail
  dec (hl)
  ld hl,(rowPtr)
  ld a,(hl)
  inc hl
  ld (rowPtr),hl
  pop hl
  ret

rowHead:  DS    10
hotEnd    EQU   rowHead+4
rowWant:  DS    4
rowStart: DS    9
rowIndex: DW    0
rowSkip:  DB    0
rowLeft:  DW    0
rowSp:    DW    0
rowFile:  DW    0
rowPtr:   DW    0
rowCount: DB    0
rowPos:   DB    0
rowAvail: DB    0
rowBuf:   DS    128
rowData:  DS    124

lsTop:
  ld hl,(PjLines)
  ld (rowWant),hl
  ld hl,(PjRefs)
  ld (rowWant+2),hl
  call rowInit
  jp c,exBad
  ld hl,LsLine
  ld b,6
  jp zeroB

; LsLine less PjLines: carry while a
; line is left.

lsLeft:
  ld hl,(LsLine)
  ld de,(PjLines)
  or a
  sbc hl,de
  ret

; The walk must end on the header's
; byte and reference totals.

lsEnd:
  ld hl,(LsOff)
  ld de,(PjLen)
  or a
  sbc hl,de
  jp nz,exBad
  ld hl,(LsRef)
  ld de,(PjRefs)
  sbc hl,de
  jp nz,exBad
  ret

; Line HL's record to LnLen, LnFlags
; and LnSym. A row key of DB00h or
; above defines nothing.

lnGet:
  call rowAt
  jp c,exBad
  ld hl,rowData
  ld de,LnLen
  ld bc,4
  ldir
  ld hl,(LnSym)
  ld a,h
  cp $DB
  jr c,.slot
  ld hl,NONE
  ld (LnSym),hl
  ret

.slot:
  ld de,(PjCap)
  or a
  sbc hl,de
  ret c
  jp exBad

; Line LsLine, its checked references
; in RefBuf and its address, LnAddr.

lnLoad:
  ld hl,(LsLine)
  call lnGet

; Check room before reading operands.

  ld hl,(PjLen)
  ld de,(LsOff)
  or a
  sbc hl,de
  jp c,exBad
  ld a,(LnLen)
  ld e,a
  ld d,0
  sbc hl,de
  jp c,exBad
  ld a,(LnFlags)
  and $7F        ; fixed data too
  cp $50         ; quoted DB
  jr z,.refs
  bit 6,a
  jp nz,exBad
  and $30
  cp $30         ; reserved kind
  jp z,exBad
  cp $20         ; DW advances by two
  jr nz,.refs
  ld a,(LnLen)
  rra
  jp c,exBad

.refs:
  ld a,(LnFlags)
  and 15
  ld (RefN),a
  ld b,a
  inc b
  ld hl,rowData+4
  ld de,RefBuf
  jr .next

.ref:
  push bc
  ld bc,8
  ldir
  push hl
  call refOk
  pop hl
  pop bc

.next:
  djnz .ref
  ld hl,(LsOff)
  ld de,(PjOrg)
  add hl,de
  ld (LnAddr),hl
  ret

; The record ending at DE: a field
; inside the line, kind 1 to 4, no
; fault, addend or extra bits, and a
; symbol below the capacity.

refOk:
  push de
  ex de,hl
  ld de,-8
  add hl,de
  ld a,(LnLen)
  cp (hl)
  jr c,.bad
  jr z,.bad
  inc hl
  ld a,(hl)
  dec a
  cp 4
  jr nc,.bad
  inc hl
  ld c,(hl)      ; bit 0 fixed
  ld a,c
  and $FE
  inc hl
  jr nz,.bad
  ld a,(hl)      ; 0 plain, 1 name
  or a
  jr z,.form
  cp 3
  jr nc,.bad     ; and a constant
  bit 0,c        ; a name is not fixed
  jr nz,.bad

.form:
  inc hl
  inc hl
  inc hl
  cp 2
  jr z,.added
  ld a,(hl)      ; addend
  inc hl
  or (hl)
  jr nz,.bad
  dec hl

.added:
  inc hl
  bit 0,c
  jr nz,.done
  dec hl
  dec hl
  ld d,(hl)
  dec hl
  ld e,(hl)
  ld a,d
  inc a
  jr z,.here
  ld hl,(PjCap)
  scf
  sbc hl,de
  jr c,.bad
  ex de,hl
  call vtGet     ; DE symbol value

.value:
  pop hl         ; just past field
  push hl
  dec hl
  ld b,(hl)
  dec hl
  ld c,(hl)
  ex de,hl
  add hl,bc
  ex de,hl
  inc hl
  inc hl
  ld bc,-8
  add hl,bc
  call chkSite

.done:
  pop de
  ret

.bad:
  jp exBad

.here:
  ld de,-4
  add hl,de
  ld e,(hl)
  ld a,(LnFlags)
  and $30
  jr nz,.item
  ld e,a

.item:
  ld d,0
  ld hl,(LsOff)
  add hl,de
  ld de,(PjOrg)
  add hl,de
  ex de,hl
  jr .value

; HL field, DE symbol value. Check
; the actual operand before export.

chkSite:
  ld c,(hl)
  inc hl
  ld b,(hl)
  ld a,(LnLen)
  sub c
  cp 2
  jr nc,.fits
  ld a,b
  dec a
  jp z,exBad

.fits:
  ld hl,(LsOff)
  ld a,b
  ld b,0
  add hl,bc
  ld bc,(PjOrg)
  add hl,bc
  ld c,(hl)
  inc hl
  dec a
  jr nz,.single
  ld b,(hl)
  jr .match

.single:
  ld b,0
  dec a
  jr z,.rel
  dec a
  jr nz,.signed
  ld a,d         ; signed DB allowed
  or a
  jr z,.match

.signed:
  bit 7,c
  jr z,.match
  dec b
  jr .match

.rel:
  bit 7,c
  jr z,.target
  dec b

.target:
  add hl,bc
  jr .compare

.match:
  ld h,b
  ld l,c

.compare:
  or a
  sbc hl,de
  ret z
  jp exBad

; Step past the line just read.

lnNext:
  ld hl,(LsLine)
  inc hl
  ld (LsLine),hl
  ld a,(LnLen)
  ld e,a
  ld d,0
  ld hl,(LsOff)
  add hl,de
  ld (LsOff),hl
  ld a,(RefN)
  ld e,a
  ld hl,(LsRef)
  add hl,de
  ld (LsRef),hl
  ret
