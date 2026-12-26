; Store A. Preserve ordinary registers.

stPut:
  push hl
  push bc
  push af
  bit 2,a        ; negative equate
  jr z,.bank
  ld a,2

.bank:
  call stAt
  ld c,$FC
  jr .test

.shift:
  rlca
  rlca
  rlc c
  rlc c

.test:
  djnz .shift
  ld b,a
  ld a,(hl)
  and c
  or b
  ld (hl),a
  pop af
  pop bc
  pop hl
  ret

; Input checked slot in HL.
; Carry for a label, else consult
; the ordinary kind and value.

isLabel:
  ld a,l
  and 7
  inc a
  ld b,a
  srl h
  rr l
  srl h
  rr l
  srl h
  rr l
  ld de,LineBuf
  bit 7,l
  jr z,.byte
  ld de,OutBuf-128

.byte:
  add hl,de
  ld a,(hl)

.bit:
  rrca
  djnz .bit
  ret

; Carry if a seeded slot has no
; definition after the single walk.

xSeen:
  ld bc,(PjCap)

.slot:
  dec bc
  ld h,b
  ld l,c
  call stGet
  rra
  jr c,.next     ; defined
  call vtGet     ; keeps BC
  ld a,d
  and e
  inc a
  scf
  ret nz         ; seed never bound

.next:
  ld a,b
  or c
  jr nz,.slot
  ret

bindSym:

setValue:
  call stPut
  call vtAt
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; Tick on each 128th line. HL stays
; the line number for cpLines.

spinLine:
  ld a,l
  and 127
  ret nz
  push hl
  ld bc,$E716    ; LCMD row 3 col 19
  call TEC_SVC
  pop hl
  ret c
  push hl
  add hl,hl
  ld a,h
  and 3
  ld e,a
  ld d,0
  ld hl,Spokes
  add hl,de
  ld b,(hl)
  ld c,24        ; TN_LBYTE
  call TEC_SVC
  pop hl
  ret
Spokes:   DB    "|/-/"

; The symbol after HL: carry while one
; is left. DE PjCap.

symNext:
  inc hl
  ld de,(PjCap)
  or a
  sbc hl,de
  add hl,de
  ret

; HL to symbol HL's kind, in its slot.
; Keeps BC.

symKd:
  call symAt
  ld de,8
  add hl,de
  ret

ckReset:
  ld hl,0
  ld (Cks),hl
  ld (Cks+2),hl
  ld (Cks+4),hl
  call walkZero
  inc hl
  ld (CkN),hl
  ret

; Validate kind and reference span
; before a row can use any fields.

ckRow:
  ld a,(LnFlags)
  and $7F        ; fixed data too
  cp $50
  jr z,.valid
  cp $30
  jp nc,xBad

.valid:
  and 15
  ld e,a
  ld d,0
  ld hl,(WkRef)
  add hl,de
  jp c,xBad
  ld de,(PjRefs)
  ex de,hl
  or a
  sbc hl,de
  jp c,xBad
  ret

ckEnd:
  ld hl,(WkRef)
  ld de,(PjRefs)
  or a
  sbc hl,de
  jr nz,.bad
  ld hl,(WkOff)
  ld de,(PjLen)
  sbc hl,de
  ret z

.bad:
  scf
  ret

; Clear both cursors and line index.
; HL = 0 on entry and return.

walkZero:
  ld (WkLine),hl
  ld (WkOff),hl
  ld (WkRef),hl
  ret

; Reconcile: every reference's field
; from its target's value, or zeros and
; a fault. PjFlt the faults. Reuse the
; encoder workspace during
; reconciliation. X04 tail after 1536
; slots holds the ordinal map, then the
; captured calculation stream.

XOut:     DW    0
XCursor:  DW    0
ExtBase:  DW    0
XLimit:   DW    0
XPass:    DB    0
XR:       DS    8

; First collect labels, equates and
; reserves. The second walk patches
; the fields with the final values.

NmN:      DW    0

; Each walk begins at row zero.
; On a failed read, abandon the copy
; and retry through normal disk I/O.

walkDir:
  ld (rowSp),sp
  xor a
  ld (dirLive),a
  ld (rowCount),a
  ld hl,65535
  ld (rowIndex),hl
  ld hl,128
  ld de,Fcbs+72
  call rowSeek
  ld de,insTable
  ld b,216
  call dirCopy
  ld a,1
  ld (dirLive),a
  or a
  ret

recon:
  ld a,(RcOk)
  or a
  ret nz
  ld (AsSp),sp
  ld hl,insN     ; One attempt per
  ld a,(hl)      ; mark, kept on the
  ld (hl),0      ; stack until the
  push af        ; header is checked.
  ld hl,(PjLen)
  ld de,EDITEND
  dec d
  or a
  sbc hl,de
  jr c,.fits
  jp nz,xBad

.fits:
  ld hl,(PjCap)
  ld a,l
  or a
  jp nz,xBad
  ld a,h         ; 1, 2, 4 or 6
  cp 6
  jr z,.sized
  jp nc,xBad
  dec a
  jp m,xBad
  and h
  jp nz,xBad

.sized:
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl      ; past the slots
  ld (ExtBase),hl
  ld de,$B00
  add hl,de
  call fsymAt
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld (XLimit),hl
  ld (NmN),bc
  ld hl,1344
  or a
  sbc hl,bc
  jp c,xBad
  ld h,b
  ld l,c
  sbc hl,de
  jp c,xBad

; One test bounds the end both ways.

  ld hl,(XLimit)
  ld de,(ExtBase)
  sbc hl,de
  ld de,$E00
  or a
  sbc hl,de
  ld de,2305
  or a
  sbc hl,de
  jp nc,xBad
  pop bc         ; B: the mark
  ld hl,(PjRefs)
  ld a,h
  or l
  jr z,.two

; One insertion since a save also
; walks once.

  dec b
  jr z,.ins
  ld a,(PjPend)
  cp $80
  jr nz,.two

.ins:
  ld a,(Pick)
  dec a
  jr nz,.two
  ld hl,.retry
  push hl
  ld (AsSp),sp
  ld a,$FF       ; XPass FFh: one walk
  jr .walk

.retry:
  ld (AsSp),sp

.two:
  xor a
  ld h,a         ; no unchanged labels
  ld l,a

.walk:
  ld (XPass),a
  call seedKind  ; reset every seed
  xor a
  ld hl,States
  ld de,States+1
  ld (hl),a
  ld bc,STSIZE-1
  ldir
  call xWalk
  jr c,xBad
  ld a,(XPass)
  inc a
  jr nz,.pair
  call xSeen
  jr c,xBad
  call ckEnd     ; all rows and fields
  jr c,xBad
  pop hl         ; drop .retry
  ret

.pair:
  call ckEnd
  jr c,xBad

.same:
  ld a,1
  ld (XPass),a

xWalk:
  ld hl,(ExtBase)
  ld de,$E00
  add hl,de
  ld (XCursor),hl
  xor a
  ld (RcOk),a

.retryDir:
  call walkDir
  jr nc,.loaded
  call ioAsk
  jr .retryDir

.loaded:
  xor a
  call xRecon
  ld hl,dirLive
  ld (hl),0
  ret c
  ld hl,(XLimit)
  ld de,(XCursor)
  or a
  sbc hl,de
  jr nz,xBad
  ret

xBad:
  xor a
  ld (dirLive),a
  ld sp,(AsSp)
  xor a
  ld (RcOk),a
  ld a,9
  scf
  ret

; HL below DE, or the walk fails.

cpBad:
  or a
  sbc hl,de
  jr nc,xBad
  add hl,de
  ret

; The value of $ to DE, A 0: the row, or
; the item of a row of data.

xHere:
  ld de,(RcSite)
  ld a,(LnFlags)
  and $F0
  jr nz,.item
  ld de,(WkOff)
  inc d

.item:
  xor a
  ret

; Slot HL's sign to A, value to DE.
; Only an operand in the single walk
; may use a seed before its binding.

xSym:
  ld a,h
  inc a
  jr z,xHere
  ld de,(PjCap)
  or a
  sbc hl,de
  jr nc,xBad
  add hl,de
  call stGet
  bit 0,a
  jr nz,.def
  ld a,(XR+1)    ; carry: directive
  cp 1
  ld a,(XPass)
  adc a,1        ; zero: FFh, operand
  jr nz,.undef
  call vtGet
  ld a,d
  and e
  inc a
  jr z,xBad      ; no seed
  xor a
  ret

.def:
  and ST_NEG
  neg
  sbc a,a
  jp vtGet

; Pass 1 of an edited draft keeps an
; unbound operand as a fault. Sign 1
; returns past xVal to xField.

.undef:
  ld hl,(XR+2)
  ld a,(PjPend)
  rla            ; read-only entry
  jr nc,.pass
  bit 1,l        ; saved name fault
  jr z,xBad

.pass:
  ld a,h
  cp 6
  jr nz,.name
  pop hl         ; leave xEval

.name:
  pop hl         ; skip xVal's tail
  ld a,1
  ret

; The single walk after an edit takes
; its kinds from the bound tables.

seedKind:
  ld a,(PjPend)
  rla            ; read-only entry
  ld a,(XPass)
  adc a,1        ; zero: FFh, edited
  jr z,tblKind

; Seed nonnegative labels and literal
; equates from SYM. LIN binds them.
; Pack label kinds in physical
; order. The two record buffers
; straddle the live stack. No
; clipboard or header I/O here.

readKind:
  ld de,LineBuf
  ld hl,0

.record:
  push hl
  push de
  call spinLine
  push hl
  call vtAt
  ex (sp),hl
  call symKd     ; eight slots
  pop de
  ld bc,$0800

.slot:
  ld a,(hl)
  dec a
  cp 1           ; carry for a label
  rr c
  push hl
  dec a
  jr z,.seed     ; equate
  inc a
  jr nz,.miss
  ld a,(XPass)
  inc a          ; labels only on FFh
  jr nz,.miss

.seed:
  inc hl
  or (hl)
  jr nz,.miss
  inc hl
  ld a,(hl)
  ld (de),a
  inc de
  inc hl
  ld a,(hl)
  jr .high

.miss:
  ld a,$FF
  ld (de),a
  inc de

.high:
  ld (de),a
  inc de
  pop hl
  push de
  ld de,16
  add hl,de
  pop de
  djnz .slot
  pop de
  ld a,c
  ld (de),a
  inc de
  pop hl
  ld c,8
  add hl,bc
  ld a,l
  or a
  jr nz,.record
  ld a,(PjCap+1)
  cp h
  ret z
  ld a,h
  cp 4           ; 1024 slots
  jr nz,.record
  ld de,OutBuf
  jr .record

; Pack label kinds from States in the
; same order. Labels keep their bound
; values, those above the inserted
; byte one more. Unseed other slots.

tblKind:
  ld hl,0
  ld de,LineBuf

.byte:
  ld b,8

.slot:
  push hl
  push de
  call stGet
  cp ST_DEF+ST_LABEL
  push af
  call vtGet     ; HL at the high byte
  pop af
  jr z,.label
  ld (hl),$FF
  dec hl
  ld (hl),$FF
  or a           ; not a label
  jr .bit

.label:
  scf

.bit:
  pop de
  rr c
  pop hl
  inc hl
  djnz .slot
  ld a,c
  ld (de),a
  inc de
  ld a,l
  or a
  jr nz,.byte
  ld a,h
  cp 6           ; 1536 slots
  ret z
  cp 4           ; 1024 slots
  jr nz,.byte
  ld de,OutBuf
  jr .byte

xBind:
  ld hl,(WkOff)
  ld a,(LnLen)
  ld d,0
  ld e,a
  add hl,de
  jp c,xBad
  ld de,(PjLen)
  or a
  sbc hl,de
  jr c,.fits
  jp nz,xBad

.fits:
  ld a,(XPass)
  dec a
  ret z
  call symOf
  ret z
  ld de,(PjCap)
  call cpBad
  push hl
  call isLabel
  jr c,.label
  pop hl
  push hl
  call vtGet
  ld a,d
  and e
  inc a
  jr z,.slow
  pop hl
  ld a,(LnFlags)
  and 15
  ret nz         ; wait for expression
  ld a,ST_DEF
  jr xPut

.slow:
  pop hl
  push hl
  call symKd
  ld a,(hl)
  dec a
  jr nz,.equ

.label:
  ld hl,(WkOff)
  inc h
  ex de,hl
  pop hl
  ld a,ST_DEF+ST_LABEL
  jr xPut

.equ:
  dec a
  jp nz,xBad
  ld a,(LnFlags)
  and 15
  jr z,.lit
  pop hl         ; Wait for field.
  ret

.lit:
  inc hl
  ld a,(hl)
  neg
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl

xDefine:
  and ST_NEG
  or ST_DEF

; Define slot HL as DE in state A.
; In the single walk a slot takes one
; definition, and a seeded slot only
; its nonnegative SYM value.

xPut:
  ld c,a
  ld a,(XPass)
  inc a
  ld a,c
  jp nz,setValue
  call stGet
  rra
  jp c,xBad      ; defined twice
  push hl
  call vtAt
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  and h
  inc a
  jr z,.fresh    ; no seed
  bit 2,c        ; ST_NEG
  jp nz,xBad
  sbc hl,de      ; carry clear
  jp nz,xBad     ; stale seed

.fresh:
  pop hl
  ld a,c
  jp setValue

; Read calculation bytes in order.
; Cache activity can displace REF.

xByte:
  ld hl,(XCursor)
  ld de,(XLimit)
  call cpBad
  inc hl
  ld (XCursor),hl
  dec hl
  ld a,FSYM
  push iy
  call tbAt
  pop iy
  ld a,(hl)
  ret

; Load the postfix at the end of the
; encoder workspace, IY its start.

xLoad:
  call xByte
  or a
  jp z,xBad
  ld (XLeft),a
  ld b,a
  neg
  ld e,a
  ld d,$FF
  ld iy,AsMnem
  add iy,de
  push iy

.loop:
  call xByte
  ld (iy+0),a
  inc iy
  djnz .loop
  pop iy
  ret

; HL points at field kind, XR is
; stable through all later lookups.
; Carry set skips this field.

xField:
  dec hl
  ld de,XR
  ld bc,8
  ldir
  call xCheck
  ld a,(XR+3)
  cp 6
  call z,xLoad
  ld a,(XR+1)
  or a
  jr z,.dir
  ld a,(XPass)
  or a
  scf
  ret z
  call xVal
  push af
  ld hl,(XR+1)
  ld b,l
  ld c,h
  xor a
  ld (RcFlt),a
  pop af
  or a
  ret

.dir:
  ld a,(XPass)
  dec a
  scf
  ret z
  call xVal
  ld c,a
  inc a          ; Sign 0 or FFh.
  cp 2
  jr nc,.fault
  ld a,(XR+2)
  cp 10
  jr nz,.loc

.equ:
  call symOf
  jp z,xBad
  ld a,c
  call xDefine
  scf
  ret

.loc:
  ld hl,(XR+4)   ; Packed rows keep
  cp 6           ; their length.
  jr z,.same
  cp 8
  jp nz,xBad
  ld hl,(RcSite)    ; An ORG names the
                    ; end
  ld a,(LnLen)   ; of its gap.
  call plusA

.same:
  ld a,c
  ld c,2         ; Out of range.
  or a
  jr nz,.fault
  sbc hl,de
  scf
  ret z

.fault:          ; C is 1, undefined, or
                 ; 2.
  ld a,(PjPend)
  rla            ; Read-only entry.
  jp c,xBad
  ld a,(XPass)
  inc a
  jp z,xBad      ; Try the two walks.
  ld a,c
  call xFault
  ld c,0
  ld d,c
  ld e,c
  ld a,(XR+2)
  cp 10
  jr z,.equ      ; Nothing for a name.
  scf
  ret

; Count fault A of the row. PjSum and
; LoadEnd hold the first faulty line and
; cause. Both stay valid with PjFlt
; while RcOk is set.

xFault:
  ld (RcFlt),a
  ld hl,(PjFlt)
  ld a,h
  or l
  jr nz,.count
  ld a,(RcFlt)
  ld (LoadEnd),a
  ld de,(WkLine)
  ld (PjSum),de

.count:
  inc hl
  ld (PjFlt),hl
  ret

; Return A sign, DE low word.

xVal:
  ld a,(XR+3)
  cp 6
  jr nz,.direct
  call xHere
  ld (XLoc),de
  call xEval
  ex de,hl
  ret

.direct:
  ld hl,(XR+4)
  call xSym
  ld hl,(XR+6)
  ld b,0
  bit 7,h
  jr z,.add
  dec b

.add:
  add hl,de
  adc a,b
  ex de,hl
  ld b,a
  ld a,(XR+3)
  cp 4
  jr nz,.low
  ld e,d

.low:
  cp 3
  jr c,.signed
  ld d,0
  xor a
  ret

.signed:
  ld a,b
  or a
  ret z
  cp $FF
  jp nz,xBad
  ret

; Keep the original field bounds.
; A directive never writes a byte.

xCheck:
  ld a,(XR+1)
  or a
  jr nz,.patch
  ld a,(XR)
  or a
  ret z
  jp xBad

.patch:
  cp 5
  jp nc,xBad
  ld b,a
  ld a,(XR)
  ld c,a
  or a
  jr nz,.offset
  ld a,(LnFlags)
  and $30
  jp z,xBad

.offset:
  ld a,(LnLen)
  sub c
  jp c,xBad
  jp z,xBad
  dec b
  ret nz
  dec a
  jp z,xBad
  ret

; IY the postfix in place, XLeft its
; length, XLoc the value of $. Return
; sign A and low word HL.
; A value has 24 signed bits, as in TAS.
; The stack starts where the postfix
; buffer starts. The postfix ends the
; buffer, so the stack stays behind it
; for any expression a line can hold.

XLoc:     DW    0
XLeft:    DB    0
XDepth:   DB    0
XStk:     DW    0
XVALS     EQU   48  ; Most in a line.

xEval:
  ld (XStk),sp
  ld ix,AsRefs
  xor a
  ld (XDepth),a

.next:
  ld a,(XLeft)
  or a
  jr z,.done
  call xRead
  or a
  jr nz,.operand
  ld hl,(XLoc)
  jr .put

.operand:
  cp 3
  jr nc,.op
  ld b,a
  call xRead
  ld l,a
  call xRead
  ld h,a
  dec b
  jr nz,.name
  xor a
  jr .put

.name:
  ld de,(NmN)
  call cpBad
  add hl,hl
  ld de,(ExtBase)
  add hl,de
  ld a,FSYM
  push ix
  push iy
  call tbAt
  pop iy
  pop ix
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  call xSym
  ex de,hl

.put:
  ld b,a
  ld a,(XDepth)
  cp XVALS
  jp nc,xBad
  inc a
  ld (XDepth),a
  ld (ix+0),l
  ld (ix+1),h
  ld (ix+2),b
  ld de,3
  add ix,de
  jr .next

.done:
  ld a,(XDepth)
  dec a
  jp nz,xBad
  call xPop
  ld a,c         ; -32768 to 65535.
  or a
  ret z
  inc a
  jp nz,xRng
  bit 7,h
  ld a,c
  ret nz
  jp xRng

.op:
  cp 16
  jp nc,xBad
  ld b,a
  call xPop
  cp 12
  jr z,.plus
  sub 10
  cp 2
  jr nc,.binary
  call xNeg

.plus:
  ld a,c
  jr .put

; C:HL and the right value, (IX+5):DE.

.binary:
  ex de,hl
  call xPop
  sub 3
  jr nz,.sub
  add hl,de
  ld a,c
  adc a,(ix+5)
  jr .over

.sub:
  dec a
  jr nz,.and
  sbc hl,de
  ld a,c
  sbc a,(ix+5)

.over:
  jp pe,xRng
  jr .put

.and:
  cp 4
  jr nz,.or
  ld a,l
  and e
  ld l,a
  ld a,h
  and d
  ld h,a
  ld a,c
  and (ix+5)
  jr .put

.or:
  cp 5
  jr nz,.xor
  ld a,l
  or e
  ld l,a
  ld a,h
  or d
  ld h,a
  ld a,c
  or (ix+5)
  jp .put

.xor:
  cp 11
  jr nz,.shift
  ld a,l
  xor e
  ld l,a
  ld a,h
  xor d
  ld h,a
  ld a,c
  xor (ix+5)
  jp .put

; Up to 23 places. A left shift keeps
; the sign.

.shift:
  bit 1,b        ; >> 7 and << 14, not
  jr z,.mul      ; * 5 or % 13.
  cp 2
  jr z,.mul      ; / 6.
  ld a,(ix+5)
  or d
  jr nz,xRng
  ld a,e
  cp 24
  jr nc,xRng
  inc e
  jr .count

.step:
  bit 3,b
  jr nz,.left
  sra c
  rr h
  rr l
  jr .count

.left:
  add hl,hl
  ld a,c
  adc a,a
  jp pe,xRng
  ld c,a

.count:
  dec e
  jr nz,.step
  jr .plus

.mul:
  call xMul
  jp .plus

xRead:
  ld a,(XLeft)
  or a
  jp z,xBad
  dec a
  ld (XLeft),a
  ld a,(iy+0)
  inc iy
  ret

; A value TAS refuses is a range fault
; of its row, sign 2.

xRng:
  ld sp,(XStk)
  ld hl,0
  ld a,2
  ret

; B opcode. Preserve DE and B.

xPop:
  ld a,(XDepth)
  or a
  jp z,xBad
  dec a
  ld (XDepth),a
  dec ix
  dec ix
  dec ix
  ld l,(ix+0)
  ld h,(ix+1)
  ld c,(ix+2)
  ld a,b
  ret

; B 10 complements C:HL, any other
; opcode negates it. Keeps B and DE.

xNeg:
  ld a,h
  cpl
  ld h,a
  ld a,l
  cpl
  ld l,a
  ld a,c
  cpl
  ld c,a
  ld a,b
  cp 10
  ret z
  inc hl
  ld a,h
  or l
  ret nz
  inc c
  ret

; C:HL by (IX+5):DE, magnitudes with the
; sign put back. Opcode 5 in B
; multiplies, 6 divides toward zero and
; 13 gives the remainder, signed as the
; left value. A product past 24 bits is
; refused, as is a zero divisor.

xMul:
  ld a,c
  bit 3,b
  jr nz,.sign
  xor (ix+5)

.sign:
  push af
  bit 7,c
  call nz,xNeg
  ld (ix+0),l
  ld (ix+1),h
  ld (ix+2),c
  ex de,hl
  ld c,(ix+5)
  bit 7,c
  call nz,xNeg
  ld (ix+5),c
  ex de,hl
  ld a,b
  push af
  ld hl,0        ; Work in C:HL.
  ld b,24
  cp 5
  ld a,c
  ld c,h
  jr z,.times
  or d
  or e
  jr z,xRng

.bit:
  call .shl
  adc hl,hl
  rl c
  sbc hl,de      ; C is clear.
  ld a,c
  sbc a,(ix+5)
  jr c,.less
  ld c,a
  inc (ix+0)     ; A quotient bit.
  jr .round

.less:
  add hl,de

.round:
  djnz .bit
  pop af
  cp 6
  jr nz,.signed
  ld l,(ix+0)
  ld h,(ix+1)
  ld c,(ix+2)
  jr .signed

.times:
  add hl,hl
  rl c
  jp c,xRng
  call .shl
  jr nc,.none
  add hl,de
  ld a,c
  adc a,(ix+5)
  jp c,xRng
  ld c,a

.none:
  djnz .times
  pop af

.signed:
  pop af
  rla
  ret nc
  ld b,0         ; Negate.
  jp xNeg

; The left value a bit left, to carry.

.shl:
  sla (ix+0)
  rl (ix+1)
  rl (ix+2)
  ret

xRecon:          ; xWalk already cleared
                 ; A and RcOk.
  ld h,a         ; A is zero after RcOk
  ld l,a
  ld a,(XPass)
  dec a
  jr z,.kept
  ld (PjFlt),hl

.kept:
  call walkZero
  ld a,(XPass)
  dec a
  ld b,a         ; zero on pass 1
  ld (CkVals),a
  jr z,.quick
  call ckReset
  jr .line

.quick:
  ld hl,(PjRefs)
  ld a,h
  or l
  or b
  jp z,.done     ; pass 1, no fields

.line:
  ld hl,(WkLine)
  call spinLine
  call cpLines
  jp nc,.done
  add hl,de      ; WkLine again.
  call lnGet
  jp c,xBad
  ld a,(CkVals)
  or a
  call nz,ckRow
  call xBind
  ld a,(LnFlags)
  and 15
  ld (RcN),a

.ref:
  ld hl,RcN      ; One reference fewer
  ld a,(hl)      ; to do.
  or a
  jp z,.next
  dec (hl)
  ld hl,(WkRef)
  ld de,(PjRefs)
  call cpBad
  push hl
  inc hl
  ld (WkRef),hl
  pop hl
  ld a,(LnFlags)
  and 15
  ld hl,RcN
  sub (hl)
  dec a          ; field within row
  add a,a
  add a,a
  add a,a
  ld e,a
  ld d,0
  ld hl,rowData+4
  add hl,de
  ld e,(hl)      ; The site.
  inc hl
  ld d,0
  push hl
  ld hl,(WkOff)
  add hl,de
  inc h          ; COM origin
  ld (RcSite),hl
  pop hl
  call xField
  jr c,.ref

.value:
  ld h,a         ; H not 0: negative.
  ld a,b
  cp 2
  jr nz,.range
  ld a,h         ; Relative: a target
  or a           ; 0 to 65535, then the
  jr nz,.rng     ; distance.
  ld hl,(RcSite)
  inc hl
  ex de,hl
  or a
  sbc hl,de
  ex de,hl
  ld a,d
  rla
  sbc a,a
  ld h,a

.range:
  ld a,b         ; DE and H against
  dec a          ; the field's range.
  jr nz,.small
  or h
  jr z,.put
  bit 7,d
  jr nz,.put
  jr .rng

.small:
  ld a,h
  or a
  jr z,.pos
  ld a,b
  cp 3
  jr nz,.near
  ld a,(LnFlags)
  and $F0
  jr z,.rng

.near:
  ld a,d
  inc a
  jr nz,.rng
  bit 7,e
  jr nz,.put
  jr .rng

.pos:
  or d
  jr nz,.rng
  ld a,b
  cp 3
  jr z,.put      ; A byte: to 255.
  bit 7,e
  jr z,.put

.rng:
  ld a,2
  dec h          ; sign 1 from xSym
  jr nz,.fault

.undef:
  dec a          ; undefined name

.fault:
  call xFault
  ld de,0

.put:
  ld a,c
  and 1
  ld h,a
  ld a,(RcFlt)
  add a,a
  or h
  cp c
  ld c,a         ; Proposed fault byte.
  push af
  ld a,(PjPend)
  bit 7,a
  jr z,.write
  bit 0,a        ; Allow pending fields.
  jr z,.check
  pop af
  jp .ref

.check:
  pop af
  jr nz,.bad
  ld hl,(RcSite)
  ld a,(hl)
  cp e
  jr nz,.bad
  dec b
  jp nz,.ref
  inc hl
  ld a,(hl)
  cp d
  jp z,.ref

.bad:
  scf
  ret

.write:
  pop af
  ld hl,(RcSite)
  ld (hl),e
  dec b
  jp nz,.ref
  inc hl
  ld (hl),d
  jp .ref

.next:
  xor a          ; The references are
  ld (LnFlags),a    ; counted already.
  ld hl,WkLine   ; WkLine and WkOff.
  call lnStep
  ld a,(CkVals)
  or a
  call nz,ckMark
  jp .line

.done:
  ld a,(CkVals)
  or a
  call nz,ckEnd
  jp c,xBad
  ld hl,PjPend
  bit 7,(hl)
  jr nz,.checked
  ld (hl),0      ; clear pending on
                 ; apply

.checked:
  inc hl         ; RcOk follows PjPend
  ld (hl),1      ; carry already clear
  ret
