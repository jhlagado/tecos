; Binary operations, 24 bits and signed,
; on the left value VL and the right VR.
; The result replaces VR and its kind
; KR. A value out of range is refused
; where Atom refuses it, so the two
; agree on what fits.

; ARITH applies operator OPX. A forward
; value on either side goes to FWDOP; if
; either kind is non-absolute, KINDOP
; sets the result kind. Changes all
; registers.

ARITH:
  ld a,(KL)
  ld c,a
  ld a,(KR)
  or c           ; Bit 7 of the kinds: a
                 ; forward value.
  jp m,FWDOP

; Any kind but absolute has its
; own rule.

  call nz,KINDOP
  ld a,(OPX)

; ARITH2 runs the routine for operator
; number A from .tab.

ARITH2:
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
                 ; to ARITH's caller.

; 0, or: numbered as OPTAB numbers them.

.tab:     DW    OPOR
  DW OPXOR       ; 1, exclusive or.
  DW OPAND       ; 2, and.
  DW OPSHL       ; 3, left shift.
  DW OPSHR       ; 4, right shift.
  DW OPADD       ; 5, add.
  DW OPSUB       ; 6, subtract.
  DW OPMUL       ; 7, multiply.
  DW OPDIV       ; 8, divide.
  DW OPREM       ; 9, remainder.

; KINDOP sets KR from the relocation
; rules. Only addition and subtraction
; can preserve a value kind corrected
; by a page offset. Other operations
; produce VK_ERR.

KINDOP:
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

; FWDOP combines a forward value with a
; known one. Only symbol+constant,
; symbol-constant and constant+symbol
; can be held in a pending entry, and
; not once LOW or HIGH has been applied.

FWDOP:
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
  jp nz,ERFWD
  ld a,b         ; Left forward: + and -
                 ; can keep one symbol.
  cp 5
  jr z,.left
  cp 6
  jp nz,ERFWD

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
  jp nz,ERFWD
  ld a,(KR)      ; Its transform would
                 ; be lost in a sum.
  and VK_LOW+VK_HI
  jp nz,ERFWD
  ld a,(KL)

.do:
  and 3          ; Keep the constant's
                 ; kind for a driver's
                 ; check.
  or VK_FWD
  push af        ; ARITH2's routines
                 ; change every
                 ; register.
  ld a,b
  call ARITH2    ; The addend is
                 ; ordinary arithmetic.
  pop af
  ld (KR),a      ; The result stays
                 ; forward, kind in low
                 ; bits.
  ret

; OPOR, OPXOR and OPAND each pass BYTEOP
; their opcode.

OPOR:
  ld a,$B6       ; OR A,(HL) over each
                 ; byte.
  jr BYTEOP

; OPXOR passes BYTEOP the opcode of
; XOR A,(HL).

OPXOR:
  ld a,$AE       ; XOR A,(HL) over each
                 ; byte.
  jr BYTEOP

; OPAND passes BYTEOP the opcode of
; AND A,(HL).

OPAND:
  ld a,$A6       ; AND A,(HL) over each
                 ; byte.

; BYTEOP sets VR to VL op VR over all
; three bytes. A is the opcode of an
; instruction op A,(HL), written into
; the loop. Keeps C.

BYTEOP:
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

; OPADD and OPSUB add and subtract,
; refusing the result if it overflows 24
; signed bits. C gets the sign of the
; value that adds, opposite
; for subtraction.

OPADD:
  ld a,(VR+2)
  ld c,a         ; C holds the right
                 ; operand's top byte
                 ; for the sign check.
  ld a,$8E       ; Opcode of ADC A,(HL).
  jr ADDSUB

; OPSUB is OPADD with the right sign
; turned over.

OPSUB:
  ld a,(VR+2)
  cpl            ; Subtracting adds the
                 ; opposite sign.
  ld c,a
  ld a,$9E       ; Opcode of SBC A,(HL).

; ADDSUB runs opcode A and checks the
; sign: only two values of one sign can
; overflow, and they do if the result's
; sign differs.

ADDSUB:
  call BYTEOP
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
  jp ERRNG

; SHCNT requires the right value to be a
; shift count, 0 to 23, as Atom does.
; Returns it in B, with Z if it is 0.

SHCNT:
  ld hl,(VR+1)   ; Bits 8 to 23 of the
                 ; count must be zero.
  ld a,h
  or l
  jp nz,ERRNG
  ld a,(VR)      ; Then the low byte
                 ; must be below 24.
  cp 24
  jp nc,ERRNG
  ld b,a         ; The caller loops on
                 ; B.
  or a
  ret

; OPSHL shifts left, refusing any step
; that changes the sign.

OPSHL:
  call SHCNT     ; Zero count: the value
                 ; is unchanged.
  jr z,COPYV

.loop:
  ld a,(VL+2)    ; Keep the sign to
                 ; compare after
                 ; shifting.
  ld c,a
  ld hl,VL
  call SHL3      ; One bit of the left
                 ; value, in place.
  ld a,(VL+2)
  xor c
  jp m,ERRNG     ; Atom refuses any
                 ; change of sign in a
                 ; shift.
  djnz .loop

; COPYV sets VR to VL.

COPYV:
  ld hl,VL       ; Then the shared copy
                 ; to the result.

; COPYR sets VR to the three bytes
; at HL.

COPYR:
  ld de,VR
  ld bc,3
  ldir
  ret

; OPSHR shifts right arithmetically: the
; sign copies down.

OPSHR:
  call SHCNT     ; Zero count: the value
                 ; is unchanged.
  jr z,COPYV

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
  jr COPYV

; SHL3 shifts the three bytes at HL
; left, with carry the bit out.

SHL3:
  or a

; RL3 rotates them left through
; carry instead.

RL3:
  rl (hl)
  inc hl
  rl (hl)        ; Middle and top bytes
                 ; in turn.
  inc hl
  rl (hl)
  ret

; NEG3 negates the three bytes at HL.

NEG3:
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

; ABSV turns VL and VR to magnitudes for
; multiply and divide. LSIGN keeps the
; left sign, XSIGN the two signs'
; exclusive or. Clears VA and VQ.

ABSV:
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
  call m,NEG3
  ld a,(VR+2)
  or a           ; And the right
                 ; likewise.
  ld hl,VR
  call m,NEG3
  ld hl,0        ; VA and VQ are next to
                 ; each other.
  ld (VA),hl     ; VA and VQ start at
                 ; zero together.
  ld (VA+2),hl
  ld (VA+4),hl
  ret

; OPMUL multiplies magnitudes by shift
; and add, as Atom does: a carry out of
; the sum, or a multiplicand that cannot
; double while bits remain, is refused.

OPMUL:
  call ABSV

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
  jp c,ERRNG     ; Carry past bit 23 of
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
  jp c,ERRNG
  ld hl,VL       ; One place left for
                 ; the next multiplier
                 ; bit.
  call SHL3
  jr .loop

.done:
  ld hl,VA       ; The sum, signed by
                 ; the operands' signs.
  call COPYR
  ld a,(XSIGN)   ; The product is
                 ; negative if signs
                 ; differed.

; SIGNV negates VR if A is negative.

SIGNV:
  or a
  ret p
  ld hl,VR       ; Negate the result in
                 ; place.
  jp NEG3

; OPDIV gives the quotient, signed by
; both operands.

OPDIV:
  call DIVIDE
  ld hl,VQ       ; Quotient magnitude to
                 ; the result.
  call COPYR
  ld a,(XSIGN)   ; Signed as the two
                 ; operands' signs give.
  jr SIGNV

; OPREM gives the remainder, signed by
; the dividend.

OPREM:
  call DIVIDE
  ld hl,VA       ; Remainder magnitude
                 ; to the result.
  call COPYR
  ld a,(LSIGN)   ; Signed as the
                 ; dividend was.
  jr SIGNV

; DIVIDE divides magnitudes by 24 rounds
; of restoring division: VQ the
; quotient, VA the remainder. Division
; by zero is refused.

DIVIDE:
  ld hl,(VR)
  ld a,h         ; Is the divisor zero,
                 ; in all three bytes?
  or l
  ld hl,VR+2
  or (hl)
  jp z,ERDIV0
  call ABSV      ; Divide magnitudes;
                 ; signs come
                 ; afterwards.
  ld b,24        ; One round for each
                 ; bit of the dividend.

.loop:
  push bc        ; The count survives
                 ; the calls below.
  ld hl,VL       ; VL shifts: its top
                 ; bit goes to carry.
  call SHL3
  ld hl,VA       ; That bit enters the
                 ; bottom of VA.
  call RL3
  ld hl,VQ       ; VQ makes room for the
                 ; new quotient bit.
  call SHL3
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
