; The rounding half of F32DEC. The value
; is DNUM * 10^s, DNUM the digits as an
; integer. It becomes an exact ratio
; N/D of integers, scaled by a power of
; two into [2^23, 2^24), and one long
; division with its exact remainder
; rounds it to nearest, ties to even.
; No floating point arithmetic is used.

; Entered by a jump from the scanner,
; with DNUM, DSIGS, DFRACT, DPOWER and
; DSIGN set, DDEN = 1 and F32DEC's IX
; on the stack. Stores the f32 and
; returns through DFINISH, which
; restores IX. Too large a value jumps
; to TRAP_FOV with nothing written and
; DINPUT and DREM still after the
; number, and too small a one gives +0.
; AF, BC, DE and HL change.

DROUND:
  ld a,(DSIGS)
  or a           ; no nonzero digit is
  jp z,DZERO     ; 0, whatever the E

; A whole number of at most seven
; digits, with no E, is below 2^24 and
; so exact: its three bytes are shifted
; up to the hidden bit and packed, with
; no division.

  ld hl,(DPOWER)
  ld a,h
  or l           ; an E exponent?
  jr nz,DRLONG
  ld a,(DFRACT)
  or a           ; digits after a point?
  jr nz,DRLONG
  ld a,(DSIGS)
  cp 8           ; eight digits or more?
  jr nc,DRLONG
  ld hl,(DNUM)
  ld a,(DNUM+2)  ; A:HL = the value
  ld b,23        ; E with bit 23 set

DRWHOLE:
  bit 7,a        ; the hidden bit?
  jr nz,DRWDONE
  add hl,hl      ; up one bit
  rla
  dec b          ; and E one lower
  jr DRWHOLE

DRWDONE:
  ld (DQUOT),hl  ; the significand
  ld (DQUOT+2),a
  ld l,b
  ld h,0         ; HL = E
  jp DRBIAS      ; pack and store

; Bound the E exponent, in HL, first,
; so the 16-bit sums below cannot
; overflow. Past 1024 either way, even
; 255 digits leave the result 0 or
; OVERFLOW.

DRLONG:
  bit 7,h        ; a negative E?
  jr z,DRPOS
  ex de,hl
  ld hl,0
  or a
  sbc hl,de      ; its size
  ld de,1025
  or a
  sbc hl,de      ; -1025 or below
  jp nc,DZERO    ; is too small
  jr DRDEC

DRPOS:
  ld de,1025     ; the same bound
  or a
  sbc hl,de      ; 1025 or above
  jp nc,DFOV     ; is too large

; DPOWER becomes the scale s, the E
; exponent less the digits after the
; point. The decimal order of the first
; digit, s + DSIGS - 1, then settles at
; once an order of 40 or more, which
; overflows, and one of -40 or less,
; far below the smallest f32, which
; gives 0.

DRDEC:
  ld a,(DFRACT)
  ld e,a
  ld d,0         ; DE = DFRACT
  ld hl,(DPOWER)
  or a
  sbc hl,de      ; the scale
  ld (DPOWER),hl
  ld a,(DSIGS)   ; plus DSIGS - 1
  dec a
  ld e,a
  ld d,0
  add hl,de      ; the order
  bit 7,h        ; below 1?
  jr z,DRORDER
  ex de,hl
  ld hl,0
  or a
  sbc hl,de      ; its size
  ld de,40
  or a
  sbc hl,de      ; -40 or below
  jp nc,DZERO    ; gives 0
  jr DRSCALE

DRORDER:
  ld de,40
  or a
  sbc hl,de      ; 40 or above
  jp nc,DFOV     ; overflows

; Multiply N by 10^s, or D by 10^-s
; when s is negative. DOPT, done with
; the options, is 1 when D scales.

DRSCALE:
  xor a
  ld (DOPT),a    ; N scales
  ld hl,(DPOWER)
  bit 7,h        ; a negative scale?
  jr z,DRPOW
  ld a,1
  ld (DOPT),a    ; D scales
  ex de,hl
  ld hl,0
  or a
  sbc hl,de      ; its size
  ld (DPOWER),hl

DRPOW:
  ld hl,(DPOWER)
  ld a,h
  or l           ; all tens applied?
  jr z,DRBITS
  dec hl
  ld (DPOWER),hl
  ld a,(DOPT)    ; which side?
  or a
  ld hl,DNUM     ; N
  jr z,DRMUL
  ld hl,DDEN     ; or D

DRMUL:
  xor a
  call DM128     ; 10^293 fits
  jr DRPOW

; Find E = floor(log2(N/D)). The bit
; lengths' difference k is E or E + 1,
; and one exact comparison of N with D
; * 2^k settles which. DTMP holds the
; shifted copy, of D when k is positive
; and of N when it is negative. The
; order bound keeps k well inside B.

DRBITS:
  ld hl,DNUM
  call DB128     ; N's bit length
  ld (DPOWER),bc
  ld hl,DDEN
  call DB128     ; D's bit length
  ld hl,(DPOWER)
  or a
  sbc hl,bc      ; the difference, k
  ld (DPOWER),hl
  bit 7,h        ; negative?
  jr nz,DRNEG
  ld hl,DDEN     ; a copy of D
  ld de,DTMP
  call DC128
  ld hl,(DPOWER)
  ld b,l         ; k
  ld hl,DTMP     ; shifted up by k
  call DLSCALE
  ld hl,DNUM     ; compare N with it
  ld de,DTMP
  jr DRECOMP

DRNEG:
  ld hl,DNUM     ; a copy of N
  ld de,DTMP
  call DC128
  ld de,(DPOWER)
  ld hl,0        ; the shift, -k
  or a
  sbc hl,de
  ld b,l
  ld hl,DTMP
  call DLSCALE   ; DTMP = N * 2^-k
  ld hl,DTMP     ; compare it with D
  ld de,DDEN

DRECOMP:
  call DG128     ; less: E is k - 1
  jr nc,DREBOUND
  ld hl,(DPOWER)
  dec hl         ; E = k - 1
  ld (DPOWER),hl

; Now E is exact. A value below 2^-127
; flushes to 0, and one of 2^128 or
; more overflows. For E = -127 the
; quotient is taken as for E = -126, so
; it rounds at the subnormal step,
; 2^-149, and is kept only if it rounds
; up to the smallest normal value.

DREBOUND:
  ld hl,(DPOWER)
  bit 7,h        ; a negative E?
  jr z,DREHIGH
  ld a,h
  cp $FF         ; below -256?
  jp nz,DZERO
  ld a,l
  cp $81         ; below -127?
  jp c,DZERO
  jr nz,DRREADY
  inc hl         ; -127 rounds as -126
  ld (DPOWER),hl
  jr DRREADY

DREHIGH:
  ld a,h
  or a           ; 256 or more?
  jp nz,DFOV
  ld a,l
  cp 128         ; 128 or more?
  jp nc,DFOV

; Scale by 2^(23-E), shifting N up, or
; D up when that is negative, so N/D
; lies in [2^23, 2^24), or half that
; for E = -127.

DRREADY:
  ld de,(DPOWER)
  ld hl,23
  or a
  sbc hl,de      ; 23 - E
  bit 7,h
  jr nz,DRSHDEN  ; negative: shift D
  ld b,l         ; 23 - E
  ld hl,DNUM     ; N up by 23 - E
  call DLSCALE
  jr DRSHDONE

DRSHDEN:
  ex de,hl       ; negate 23 - E
  ld hl,0
  or a
  sbc hl,de
  ld b,l         ; E - 23
  ld hl,DDEN     ; D up by E - 23
  call DLSCALE

; The division works on the low DOPT
; bytes alone: enough for D * 2^24,
; (D's bits + 24) / 8 rounded up, which
; N is also below. That is 4 to 125
; bytes.

DRSHDONE:
  ld hl,DDEN
  call DB128     ; D's bit length
  ld hl,31       ; plus 24, plus 7 to
  add hl,bc      ; round up
  srl h          ; HL / 2
  rr l
  srl h          ; HL / 4
  rr l
  srl h          ; HL / 8
  rr l
  ld a,l         ; the span, 4 to 125
  ld (DOPT),a
  ld hl,DDEN     ; a copy of D,
  ld de,DTMP
  call DC128
  ld hl,DTMP
  ld b,24        ; shifted up 24, the
  call DLSCALE   ; divisor for bit 24
  ld hl,0
  ld (DQUOT),hl  ; the quotient, 0
  ld (DQUOT+2),hl
  ld a,25        ; bits 24 down to 0
  ld (DSTEP),a

; Long division, a bit at a time: the
; divisor halves each step, and N keeps
; the remainder.

DRDIV:
  ld hl,DNUM
  ld de,DTMP
  ld a,(DOPT)    ; over the span
  call DGSPAN    ; N below the divisor?
  jr c,DRBIT0
  ld hl,DNUM
  ld de,DTMP
  ld a,(DOPT)
  call DSSPAN    ; no: subtract it
  scf            ; and a 1 bit
  jr DRQBIT

DRBIT0:
  or a           ; a 0 bit

DRQBIT:
  ld hl,DQUOT
  ld b,4         ; its four bytes

DRQLOOP:
  rl (hl)        ; shift the bit into
  inc hl         ; the quotient
  djnz DRQLOOP
  ld hl,DTMP
  ld a,(DOPT)
  call DRSPAN    ; the divisor halves
  ld a,(DSTEP)
  dec a          ; bits left
  ld (DSTEP),a
  jr nz,DRDIV

; Round by the remainder R: 2R against
; D. Above rounds up, below down, and a
; tie goes to the even quotient.

  ld hl,DNUM     ; double R
  ld b,1
  call DLSCALE
  ld hl,DNUM     ; 2R
  ld de,DDEN
  ld a,(DOPT)    ; over the span
  call DGSPAN    ; 2R against D
  jr c,DRPACK    ; below: keep
  jr nz,DRUP     ; above: round up
  ld a,(DQUOT)   ; a tie: an odd
  and 1          ; quotient rounds up
  jr z,DRPACK

DRUP:
  ld hl,DQUOT
  ld b,4         ; its four bytes

DRINC:
  inc (hl)       ; add 1, with carry
  jr nz,DRPACK
  inc hl
  djnz DRINC

; Rounding up from 2^24 - 1 reaches
; 2^24: halve it and raise E.

DRPACK:
  ld a,(DQUOT+3)
  or a           ; 2^24 reached?
  jr z,DRHIDDEN
  ld hl,(DQUOT)
  ld de,(DQUOT+2)
  srl d          ; halved, to 2^23
  rr e
  rr h
  rr l
  ld (DQUOT),hl  ; the significand
  ld (DQUOT+2),de
  ld hl,(DPOWER)
  inc hl         ; and E one higher
  ld (DPOWER),hl

DRHIDDEN:
  ld a,(DQUOT+2)
  bit 7,a        ; the hidden bit?
  jr z,DZERO     ; no: subnormal, so 0
  ld hl,(DPOWER)
  ld a,h
  or a           ; a negative E is in
  jr nz,DRBIAS   ; range by now
  ld a,l
  cp 128         ; did rounding reach
  jr nc,DFOV     ; 2^128?

DRBIAS:
  ld de,127      ; the bias
  add hl,de      ; exponent 1 to 254
  ld a,l
  rrca
  and $80        ; its bit 0, for E7
  ld c,a
  ld a,(DQUOT+2)
  and $7F        ; drop the hidden bit
  or c
  ld e,a
  ld a,l
  srl a          ; exponent bits 7..1
  ld d,a
  ld a,(DSIGN)
  and $80        ; and the number's sign
  or d
  ld d,a
  ld hl,(DQUOT)  ; the low 16 bits
  jr DFINISH

DFOV:
  jp TRAP_FOV    ; nothing written

DZERO:
  ld hl,0        ; +0, never -0
  ld de,0

; Store DEHL at the result's address,
; restore F32DEC's IX and return HL
; after the number and B the bytes
; left. AF and C change.

DFINISH:
  ld bc,(DRESULT)
  ld a,l
  ld (bc),a      ; byte 0, the lowest
  inc bc
  ld a,h
  ld (bc),a      ; byte 1
  inc bc
  ld a,e
  ld (bc),a      ; byte 2
  inc bc
  ld a,d
  ld (bc),a      ; sign and exponent
  ld hl,(DINPUT)
  ld a,(DREM)
  ld b,a         ; the bytes left
  pop ix         ; F32DEC's IX
  ret

; Shift the number at HL left B bits,
; working on only the bytes the result
; needs: its bit length plus B, rounded
; up to bytes. The caller makes sure
; that is at most 1024 bits. The span
; always holds the result, so CF comes
; back clear. HL is kept. AF, BC and DE
; change. Six bytes of stack.

DLSCALE:
  ld a,b
  or a           ; no shift?
  ret z
  push bc        ; the shift count
  push hl
  call DB128     ; BC = the bit length
  pop hl
  pop de         ; D = the shift count
  push hl
  ld h,0
  ld l,d         ; HL = the shift
  add hl,bc      ; plus the bit length
  ld bc,7
  add hl,bc      ; rounded up to bytes
  srl h          ; HL / 2
  rr l
  srl h          ; HL / 4
  rr l
  srl h          ; HL / 8
  rr l
  ld a,l         ; the span in bytes
  ld b,d         ; the shift count
  pop hl
  jp DLSPAN      ; shift, and return
