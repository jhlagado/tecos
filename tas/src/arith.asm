; Binary operations, 24 bits and signed,
; on the left value VL and the right VR.
; The result replaces VR and its kind
; KR. A value out of range is refused,
; at the ranges docs/language.md
; gives.

; arith applies operator OPX. A forward
; value on either side goes to fwdOp; if
; either kind is non-absolute, kindOp
; sets the result kind. Changes all
; registers.

arith:
  ld a,(KL)
  ld c,a
  ld a,(KR)
  or c           ; Bit 7 of the kinds: a
                 ; forward value.
  jp m,fwdOp

; Any kind but absolute has its
; own rule.

  call nz,kindOp
  ld a,(OPX)

; arith2 runs the routine for operator
; number A from .tab.

arith2:
  add a,a
  ld e,a         ; The table holds
                 ; words.
  ld d,0
  ld hl,.tab
  add hl,de
  ld e,(hl)
  inc hl         ; Fetch the routine's
                 ; address.
  ld d,(hl)
  ex de,hl
  jp (hl)        ; The routine returns
                 ; to arith's caller.

; 0, or: numbered as OPTAB numbers them.

.tab:     DW    opOr
  DW opXor       ; 1, exclusive or.
  DW opAnd       ; 2, and.
  DW opShl       ; 3, left shift.
  DW opShr       ; 4, right shift.
  DW opAdd       ; 5, add.
  DW opSub       ; 6, subtract.
  DW opMul       ; 7, multiply.
  DW opDiv       ; 8, divide.
  DW opRem       ; 9, remainder.

; kindOp sets KR from the relocation
; rules. Only addition and subtraction
; can preserve a value kind corrected
; by a page offset. Other operations
; produce VK_ERR.

kindOp:
  ld a,(KL)
  add a,a        ; Index the pair of
                 ; kinds as
                 ; left*4+right.
  add a,a
  ld c,a
  ld a,(KR)      ; The right kind fills
                 ; the low two bits.
  or c
  ld c,a
  ld a,(OPX)     ; Which table depends
                 ; on the operator.
  ld hl,KTABP    ; Each table lists the
                 ; pairs allowed.
  cp 5
  jr z,.scan     ; Add has its own list
                 ; of pairs.
  ld hl,KTABM
  cp 6
  jr z,.scan     ; And so has subtract.

.bad:
  ld a,VK_ERR    ; Not listed, or not +
                 ; or -.
  jr .set

.scan:
  ld a,(hl)      ; Each entry: the pair,
                 ; then the resulting
                 ; kind.
  inc hl
  inc a          ; FFh ends the list.
  jr z,.bad
  dec a
  cp c
  ld a,(hl)      ; Keep the result
                 ; ready; LD spares the
                 ; flags.
  inc hl
  jr nz,.scan

.set:
  ld (KR),a      ; This is the kind of
                 ; the whole operation.
  ret

; A pair of kinds, then the kind of
; the sum.

KTABP:    DB    1,VK_REL
  DB 4,VK_REL
  DB 2,VK_HIGH
  DB 8,VK_HIGH
  DB $FF

; The same, for a difference.

KTABM:    DB    4,VK_REL
  DB 8,VK_HIGH
  DB 5,VK_ABS
  DB 10,VK_ABS
  DB $FF

; fwdOp combines a forward value with a
; known one. Only symbol+constant,
; symbol-constant and constant+symbol
; can be held in a pending entry, and
; not once LOW or HIGH has been applied.

fwdOp:
  ld a,(OPX)     ; B holds the operator
                 ; for all three paths.
  ld b,a
  ld a,(KL)
  or a           ; Bit 7 of the left
                 ; kind: the symbol's
                 ; there.
  jp p,.right

; LOW(F)+1 needs a tree.

  and VK_LOW+VK_HI
  jp nz,erFwd
  ld a,b         ; Left forward: + and -
                 ; can keep one symbol.
  cp 5
  jr z,.left
  cp 6
  jp nz,erFwd

.left:
  ld a,(KR)      ; The constant's kind,
                 ; to go in the low
                 ; bits.
  jr .do

.right:
  ld a,b         ; Constant minus symbol
                 ; needs a negative.
  cp 5           ; Only plus has a
                 ; symbol on the right.
  jp nz,erFwd
  ld a,(KR)      ; Its transform would
                 ; be lost in a sum.
  and VK_LOW+VK_HI
  jp nz,erFwd
  ld a,(KL)

.do:
  and 3          ; Keep the constant's
                 ; kind for a driver's
                 ; check.
  or VK_FWD
  push af        ; arith2's routines
                 ; change every
                 ; register.
  ld a,b
  call arith2    ; The addend is
                 ; ordinary arithmetic.
  pop af
  ld (KR),a      ; The result stays
                 ; forward, kind in low
                 ; bits.
  ret

; opOr, opXor and opAnd each pass byteOp
; their opcode.

opOr:
  ld a,$B6       ; OR A,(HL) over each
                 ; byte.
  jr byteOp

; opXor passes byteOp the opcode of
; XOR A,(HL).

opXor:
  ld a,$AE       ; XOR A,(HL) over each
                 ; byte.
  jr byteOp

; opAnd passes byteOp the opcode of
; AND A,(HL).

opAnd:
  ld a,$A6       ; AND A,(HL) over each
                 ; byte.

; byteOp sets VR to VL op VR over all
; three bytes. A is the opcode of an
; instruction op A,(HL), written into
; the loop. Keeps C.

byteOp:
  ld (.op),a     ; The one instruction
                 ; that varies.
  ld hl,VR       ; HL walks the right
                 ; value, the result
                 ; too.
  ld de,VL
  ld b,3
  or a           ; ADC and SBC start
                 ; with no carry.

.loop:
  ld a,(de)      ; Left byte first:
                 ; subtraction needs
                 ; that order.

.op:
  adc a,(hl)
  ld (hl),a
  inc hl         ; INC and DJNZ keep the
                 ; carry for ADC and
                 ; SBC.
  inc de
  djnz .loop
  ret

; opAdd and opSub add and subtract,
; refusing the result if it overflows 24
; signed bits. C gets the sign of the
; value that adds, opposite
; for subtraction.

opAdd:
  ld a,(VR+2)
  ld c,a         ; C holds the right
                 ; operand's top byte
                 ; for the sign check.
  ld a,$8E       ; Opcode of ADC A,(HL).
  jr addSub

; opSub is opAdd with the right sign
; turned over.

opSub:
  ld a,(VR+2)
  cpl            ; Subtracting adds the
                 ; opposite sign.
  ld c,a
  ld a,$9E       ; Opcode of SBC A,(HL).

; addSub runs opcode A and checks the
; sign: only two values of one sign can
; overflow, and they do if the result's
; sign differs.

addSub:
  call byteOp
  ld a,(VL+2)    ; Left sign against the
                 ; other sign.
  xor c          ; Different signs
                 ; cannot overflow.
  ret m
  ld a,(VL+2)    ; Same input signs:
                 ; compare with the
                 ; result.
  ld hl,VR+2
  xor (hl)       ; Same sign kept: no
                 ; overflow.
  ret p
  jp erRng

; shCnt requires the right value to be a
; shift count, 0 to 23.
; Returns it in B, with Z if it is 0.

shCnt:
  ld hl,(VR+1)   ; Bits 8 to 23 of the
                 ; count must be zero.
  ld a,h
  or l
  jp nz,erRng
  ld a,(VR)      ; Then the low byte
                 ; must be below 24.
  cp 24
  jp nc,erRng
  ld b,a         ; The caller loops on
                 ; B.
  or a
  ret

; opShl shifts left, refusing any step
; that changes the sign.

opShl:
  call shCnt     ; Zero count: the value
                 ; is unchanged.
  jr z,copyV

.loop:
  ld a,(VL+2)    ; Keep the sign to
                 ; compare after
                 ; shifting.
  ld c,a
  ld hl,VL
  call shl3      ; One bit of the left
                 ; value, in place.
  ld a,(VL+2)
  xor c
  jp m,erRng     ; A shift that changes
                 ; the sign is
                 ; refused.
  djnz .loop

; copyV sets VR to VL.

copyV:
  ld hl,VL       ; Then the shared copy
                 ; to the result.

; copyR sets VR to the three bytes
; at HL.

copyR:
  ld de,VR
  ld bc,3
  ldir
  ret

; opShr shifts right arithmetically: the
; sign copies down.

opShr:
  call shCnt     ; Zero count: the value
                 ; is unchanged.
  jr z,copyV

.loop:
  ld hl,VL+2
  sra (hl)       ; Bit 23 stays, and
                 ; carry runs on down.
  dec hl
  rr (hl)        ; Each byte takes the
                 ; bit from the one
                 ; above.
  dec hl
  rr (hl)
  djnz .loop     ; One bit per loop.
  jr copyV

; shl3 shifts the three bytes at HL
; left, with carry the bit out.

shl3:
  or a

; rl3 rotates them left through
; carry instead.

rl3:
  rl (hl)
  inc hl
  rl (hl)        ; Middle and top bytes
                 ; in turn.
  inc hl
  rl (hl)
  ret

; neg3 negates the three bytes at HL.

neg3:
  ld b,3
  or a

.loop:
  ld a,0         ; LD keeps the borrow
                 ; across the bytes.
  sbc a,(hl)     ; Subtract each byte
                 ; from 0, with borrow.
  ld (hl),a
  inc hl         ; On to the next byte
                 ; up.
  djnz .loop
  ret

; absV turns VL and VR to magnitudes for
; multiply and divide. LSIGN keeps the
; left sign, XSIGN the two signs'
; exclusive or. Clears VA and VQ.

absV:
  ld a,(VL+2)
  ld (LSIGN),a   ; Kept because VL is
                 ; about to be negated.
  ld hl,VR+2
  xor (hl)
  ld (XSIGN),a   ; Bit 7 of this byte is
                 ; the sign of a
                 ; product.
  ld a,(LSIGN)
  or a           ; Negate the left if it
                 ; was negative.
  ld hl,VL
  call m,neg3
  ld a,(VR+2)
  or a           ; And the right
                 ; likewise.
  ld hl,VR
  call m,neg3
  ld hl,0        ; VA and VQ are next to
                 ; each other.
  ld (VA),hl     ; VA and VQ start at
                 ; zero together.
  ld (VA+2),hl
  ld (VA+4),hl
  ret

; opMul multiplies magnitudes by shift
; and add: a carry out of
; the sum, or a multiplicand that cannot
; double while bits remain, is refused.

opMul:
  call absV

.loop:
  ld a,(VR)      ; Bit 0 of the
                 ; multiplier controls
                 ; the addition.
  rra            ; RRA moves bit 0 into
                 ; carry.
  jr nc,.skip
  ld hl,VA
  ld de,VL       ; VL has been doubled
                 ; once per bit so far.
  ld b,3         ; Add VL into the sum,
                 ; all three bytes.
  or a

.add:
  ld a,(de)      ; Carry-free start for
                 ; a 24-bit add.
  adc a,(hl)
  ld (hl),a
  inc hl
  inc de
  djnz .add      ; All three bytes,
                 ; carrying.
  jp c,erRng     ; Carry past bit 23 of
                 ; the sum.

.skip:
  ld hl,VR+2     ; Shift the multiplier
                 ; right.
  srl (hl)
  dec hl         ; Bit 16 to 8 through
                 ; carry.
  rr (hl)
  dec hl         ; Bit 8 to 0 through
                 ; carry.
  rr (hl)
  ld a,(hl)      ; Anything left of the
                 ; multiplier?
  inc hl         ; Test all three bytes
                 ; of the multiplier.
  or (hl)
  inc hl
  or (hl)
  jr z,.done     ; Zero: every set bit
                 ; has been added.
  ld a,(VL+2)    ; The multiplicand's
                 ; top byte.
  rlca           ; Its top bit must be
                 ; clear to double it.
  jp c,erRng
  ld hl,VL       ; One place left for
                 ; the next multiplier
                 ; bit.
  call shl3
  jr .loop

.done:
  ld hl,VA       ; The sum, signed by
                 ; the operands' signs.
  call copyR
  ld a,(XSIGN)   ; The product is
                 ; negative if signs
                 ; differed.

; signV negates VR if A is negative.

signV:
  or a
  ret p
  ld hl,VR       ; Negate the result in
                 ; place.
  jp neg3

; opDiv gives the quotient, signed by
; both operands.

opDiv:
  call divide
  ld hl,VQ       ; Quotient magnitude to
                 ; the result.
  call copyR
  ld a,(XSIGN)   ; Signed as the two
                 ; operands' signs give.
  jr signV

; opRem gives the remainder, signed by
; the dividend.

opRem:
  call divide
  ld hl,VA       ; Remainder magnitude
                 ; to the result.
  call copyR
  ld a,(LSIGN)   ; Signed as the
                 ; dividend was.
  jr signV

; divide divides magnitudes by 24 rounds
; of restoring division: VQ the
; quotient, VA the remainder. Division
; by zero is refused.

divide:
  ld hl,(VR)
  ld a,h         ; Is the divisor zero,
                 ; in all three bytes?
  or l
  ld hl,VR+2
  or (hl)
  jp z,erDiv0
  call absV      ; Divide magnitudes;
                 ; signs come
                 ; afterwards.
  ld b,24        ; One round for each
                 ; bit of the dividend.

.loop:
  push bc        ; The count survives
                 ; the calls below.
  ld hl,VL       ; VL shifts: its top
                 ; bit goes to carry.
  call shl3
  ld hl,VA       ; That bit enters the
                 ; bottom of VA.
  call rl3
  ld hl,VQ       ; VQ makes room for the
                 ; new quotient bit.
  call shl3
  ld hl,VA       ; Trial subtraction
                 ; into VT.
  ld de,VR
  ld b,3
  ld iy,VT       ; IY walks the trial
                 ; bytes.
  or a

.sub:
  ld a,(hl)
  ex de,hl       ; The divisor is at DE;
                 ; swap to subtract it.
  sbc a,(hl)
  ex de,hl
  ld (iy+0),a
  inc hl         ; Each pointer moves to
                 ; the next byte up.
  inc de
  inc iy
  djnz .sub      ; All three bytes,
                 ; borrowing.
  jr c,.next     ; Borrow: VA is still
                 ; less than the
                 ; divisor.
  ld hl,VT       ; Subtraction fits.
                 ; VT holds the new
                 ; remainder.
  ld de,VA
  ld bc,3        ; VA takes the trial's
                 ; three bytes.
  ldir
  ld hl,VQ       ; And the new quotient
                 ; bit is 1.
  set 0,(hl)

.next:
  pop bc         ; On to the next
                 ; dividend bit.
  djnz .loop
  ret
