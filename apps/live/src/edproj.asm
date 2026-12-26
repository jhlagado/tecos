; The open project: the value table and
; the checkpoints in memory, and the
; edits, reconciliation and save on the
; files. The target is held at its
; origin, PjOrg: 0100h for a COM, 4000h
; for a MON-3 program, a BIN.

; The most symbols.

SYMMAX    EQU   1536

; Its most lines.

LINEMAXN  EQU   9216

; 0 plus 128 double-record steps
; and 15 slots for gap repairs.

CKMAX     EQU   80
CKSZ      EQU   6   ; Line, offset,
                    ; first reference.
NONE      EQU   $FFFF

; Value table states.

ST_DEF    EQU   1
ST_LABEL  EQU   2
ST_NEG    EQU   4

ED_LINE   EQU   1   ; VwEd: a line, or a
                    ; new one;
ED_NEW    EQU   2
ED_AUTO   EQU   3   ; Fresh
                    ; continuation.
ED_FIND   EQU   4

; Edit errors, after asLine's 1 to 3.

E_DUP     EQU   4   ; Defined twice.
E_FULL    EQU   5   ; No symbol slot.
E_ROOM    EQU   6   ; No room.
E_LINE    EQU   7   ; No such line.

; The state of symbol HL to A. Keeps BC,
; DE, HL.
; Four 256-slot banks in the same
; bytes. Pair 0 holds slots 0..255.
; State 0 absent, 1 nonnegative,
; 2 negative, 3 label.

stGet:
  push hl
  push bc
  call stAt
  ld a,(hl)
  jr .test

.shift:
  rrca
  rrca

.test:
  djnz .shift
  and 3
  pop bc
  pop hl
  cp 2
  ret nz
  ld a,ST_DEF+ST_NEG
  ret

; HL slot to byte, B bank plus one.

stAt:
  ld b,h         ; 3 banks of 512
  srl b
  inc b
  res 1,h
  res 2,h
  push de
  ld de,States
  add hl,de
  pop de
  ret

; DE symbol HL's value, HL at its high
; byte. Keeps BC.

vtGet:
  call vtAt
  ld e,(hl)
  inc hl
  ld d,(hl)
  ret

; HL to symbol HL's value. Keeps BC, DE.

vtAt:
  add hl,hl
  push de
  ld de,Vals
  add hl,de
  pop de
  ret

; Write directly to the Editor panel.
; No pending message on the next key.

working:
  ld hl,WorkNote
  jp toShowNo
WorkNote: DB    "Compiling...        "

runCheck:
  ld a,(RcOk)
  or a
  jp nz,prepNote
  jr working

PKORIGIN  EQU   1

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

  ld hl,rowHead
  ld de,PjLines  ; and PjRefs
  ld b,4
  call cmpBytes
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
  ld de,(rowIndex)
  call cpHD
  ld a,0
  jr nz,.reset
  ld a,(dirLive)

.reset:
  ld (dirNext),a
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
  ld a,(dirLive)
  or a
  jr z,.disk
  ld de,insTable
  add hl,de
  ld (dirPtr),hl
  jr .copy

.disk:
  ld de,128
  add hl,de
  xor a
  ld de,Fcbs+72
  call rowSeek

.copy:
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
  ld a,(dirNext)
  or a
  jr nz,rowNext
  ld a,(hl)
  ex de,hl
  ld de,Fcbs+36
  call rowSeek
  jr rowNext

dirLive:  DB    0
dirNext:  DB    0
dirPtr:   DW    0

dirCopy:
  ld a,(dirLive)
  or a
  jr z,.read
  ld hl,(dirPtr)
  ld c,b
  ld b,0
  ldir
  ld (dirPtr),hl
  ret

.read:
  call rowByte
  ld (de),a
  inc de
  djnz .read
  ret

rowNext:
  ld de,rowData
  call rowGet

; Only the source writer distinguishes
; an inserted byte from an old one.

  cp 7
  jr nz,.normal
  ld a,1

.normal:
  cp 255
  jr z,.long
  and $7F
  ld c,a
  and 7
  cp 7
  jp z,rowBad
  ld (de),a
  inc de
  ld a,c
  and $30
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
  ld a,255       ; normalised NONE
  ld (de),a
  inc de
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
  ld (pkTag),a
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
  ld (dirLive),a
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

pkTag:    DB    0
rowHead:  DS    10
hotEnd    EQU   rowHead+4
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
rowBuf    EQU   ixWrite
rowData   EQU   ixWrite+128

lnAt:
  push bc
  push de

.retry:
  push hl
  call rowAt
  jr nc,.ok
  call ioAsk
  pop hl
  jr .retry

.ok:
  pop hl
  pop de
  pop bc
  ld hl,rowData
  ret

; Line HL's record to LnLen, LnFlags and
; LnSym. Keeps HL.

lnGet:
  push hl
  call lnAt
  ld de,LnLen
  ld bc,4
  ldir
  pop hl
  push af
  ld a,(LnSym+1)
  cp $DB
  jr c,.done
  ld de,NONE
  ld (LnSym),de

.done:
  pop af
  ret

; HL to symbol HL's slot. Keeps BC, DE.

symAt:
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl

fsymAt:
  ld a,FSYM
  jp tbAt

; A to checkpoint HL. Keep A, BC, DE.

ckByte:
  ld l,a
  ld h,0

; HL to checkpoint HL. Keeps BC, DE.

ckAt:
  push de
  ld d,h
  ld e,l
  add hl,hl
  add hl,de
  add hl,hl
  ld de,Cks
  add hl,de
  pop de
  ret

; Where line HL starts: LcOff in the
; target and LcRef, its first reference.

locate:
  ld (LcLine),hl

; C is a known predecessor, B the
; exclusive bound. Halve the width
; before adding C so even index 207
; needs only an eight-bit search.

  ld a,(CkN)
  ld b,a
  ld c,0

.search:
  ld a,b
  sub c
  srl a
  jr z,.found
  add a,c
  call ckByte
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(LcLine)
  or a
  sbc hl,de
  jr c,.lower
  ld c,a
  jr .search

.lower:
  ld b,a
  jr .search

.found:
  ld a,c
  call ckByte
  ld de,LcCur
  ld bc,CKSZ
  ldir

.walk:
  ld hl,(LcCur)
  ld de,(LcLine)
  or a
  sbc hl,de
  ret nc
  add hl,de      ; LcCur again.
  call lnGet
  ld hl,LcCur    ; LcCur, LcOff, LcRef.
  call lnStep
  jr .walk

; Step the line, offset and reference
; words at HL past the line read: by
; one, LnLen and LnFlags' count. Keeps
; BC, DE.

lnStep:
  inc (hl)
  jr nz,.off
  inc hl
  inc (hl)
  dec hl

.off:
  inc hl
  inc hl
  ld a,(LnLen)
  add a,(hl)
  ld (hl),a
  inc hl
  jr nc,.ref
  inc (hl)

.ref:
  inc hl

lnRefs:          ; HL to reference
                 ; count.
  ld a,(LnFlags)
  and 15
  add a,(hl)
  ld (hl),a
  ret nc
  inc hl
  inc (hl)
  ret

; Line HL's offset and first reference
; to the two words at DE.

lcTo:
  push de
  call locate
  pop de
  ld hl,LcOff
  ld bc,4
  ldir
  ret

; From the files after pjLoad: the value
; table and the checkpoints.

pjInit:
  ld hl,(PjLines)
  ld de,LINEMAXN+1
  or a
  sbc hl,de
  ccf
  ret c
  ld a,(PjRefs+1)
  cp 32
  ccf
  ret

ckMark:
  ld a,(WkLine)
  and 127
  ret nz
  ld hl,CkN
  ld a,(hl)
  inc (hl)
  call ckByte
  ex de,hl
  ld hl,WkLine
  ld bc,CKSZ
  ldir
  ret

; Intern the name at DE: HL its symbol,
; added if new. E_FULL if no room.

intern:
  ld (InName),de
  ld hl,0
  ld b,8

.hash:
  push bc
  ld b,h
  ld c,l
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,bc      ; Times 33.
  ld a,(de)
  inc de
  add a,l
  ld l,a
  jr nc,.nc
  inc h

.nc:
  pop bc
  djnz .hash
  ld de,(PjCap)  ; At most every slot.
  ld (InTries),de
  jr .mask

.next:           ; The next slot.
  ld hl,(InTries)
  dec hl
  ld (InTries),hl
  ld a,h
  or l
  jr z,.full
  ld hl,(InSlot)
  inc hl

.mask:           ; Wrapped in the table.
  ld de,(PjCap)
  ld a,d
  cp 6
  jr nz,.binary

; Reduce the hash and wrap every
; subsequent probe at six pages.

  ld a,h

.mod:
  sub 6
  jr nc,.mod
  add a,6
  ld h,a
  jr .slot

.binary:
  dec de
  ld a,l
  and e
  ld l,a
  ld a,h
  and d
  ld h,a

.slot:
  ld (InSlot),hl
  call symAt
  ld a,(hl)
  or a
  jr z,.new
  ld de,(InName)
  ld b,8
  call cmpBytes
  jr nz,.next
  ld hl,(InSlot)
  ret

.full:

.new:
  scf
  ret
