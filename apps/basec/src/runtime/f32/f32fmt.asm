; The number formatter for PRINT and
; STR$: seven significant digits,
; rounded to nearest, ties to even,
; from the exact value. The value
; becomes an exact ratio N/D of
; integers, brought into [1, 10) with a
; decimal exponent, and one division of
; N * 10^6 by D, with its exact
; remainder, gives the seven digits.
; Decimal exponents -2 to 6 are written
; out in full, the others in E form.

; Format the f32 at HL. Returns HL =
; FTEXT and B its length, 2 to 13, with
; a NUL after the text that B leaves
; out. The text starts with a space, or
; a - for a negative value, and lasts
; until FWORK is next used. Exponent 0
; values, -0 and subnormals among them,
; give " 0". An exponent 255 value
; jumps to TRAP_IQ, which does not
; return, with FTEXT unchanged. Not
; reentrant. IX, IY and the alternates
; are kept. Other registers and flags
; change.

F32FMT:
  push ix        ; DMCOUNT changes IX
  ld (FINPUT),hl
  ld hl,FWORK    ; N, D and FTMP = 0
  ld b,96        ; not state or text
  xor a

FZINIT:
  ld (hl),a
  inc hl
  djnz FZINIT
  ld a,1         ; D = 1
  ld (FDEN),a
  ld hl,(FINPUT)
  ld c,(hl)      ; the low word
  inc hl
  ld b,(hl)
  inc hl
  ld e,(hl)      ; the high word
  inc hl
  ld d,(hl)      ; sign and exponent
  ld h,b
  ld l,c         ; DEHL = the value
  ld a,d
  and $80
  ld (FSIGN),a   ; the sign alone
  ld a,d
  and $7F
  add a,a        ; exponent bits 7..1
  bit 7,e        ; exponent bit 0
  jr z,FBEXP
  inc a

FBEXP:
  or a           ; zero or subnormal:
  jp z,FZEROV    ; " 0"
  cp $FF         ; infinity or NaN?
  jp z,TRAP_IQ
  ld b,a         ; the exponent e
  set 7,e        ; the hidden bit
  ld d,0         ; N = M, 24 bits
  ld (FNUM),hl
  ld (FNUM+2),de

; The value is M * 2^(e-150), M the
; 24-bit significand: N = M and D = 1,
; then N or D shifted by the power.

  ld a,b
  cp 150         ; 2^23 or more?
  jr c,FDSHIFT
  sub 150
  ld b,a
  ld hl,FNUM     ; N = M * 2^(e-150)
  ld a,32        ; all 32 bytes
  call DLSPAN
  jp c,TRAP_IQ
  jr FNORM

FDSHIFT:
  ld a,150       ; 150 - e
  sub b
  ld b,a
  ld hl,FDEN     ; D = 2^(150-e)
  ld a,32        ; all 32 bytes
  call DLSPAN
  jp c,TRAP_IQ

; Multiply N or D by 10 until N/D is
; in [1, 10), counting the decimal
; exponent in FDEC.

FNORM:
  xor a
  ld (FDEC),a    ; exponent 0
  ld hl,FNUM
  ld de,FDEN
  ld a,32        ; all 32 bytes
  call DGSPAN    ; N/D below 1?
  jr c,FDOWN

FUP:
  ld hl,FDEN     ; FTMP = 10 D
  ld de,FTMP
  ld bc,32
  ldir           ; a copy of D
  ld hl,FTMP
  ld b,32        ; all 32 bytes
  xor a
  call DMCOUNT   ; times 10
  jp c,TRAP_IQ
  ld hl,FNUM
  ld de,FTMP
  ld a,32        ; all 32 bytes
  call DGSPAN    ; N/D below 10?
  jr c,FPRECI    ; yes: in [1, 10)
  ld hl,FTMP
  ld de,FDEN
  ld bc,32
  ldir           ; else D = 10 D
  ld a,(FDEC)
  inc a          ; a decade up
  ld (FDEC),a
  jr FUP

FDOWN:
  ld hl,FNUM     ; N = 10 N
  ld b,32        ; all 32 bytes
  xor a          ; plus no digit
  call DMCOUNT
  jp c,TRAP_IQ
  ld a,(FDEC)
  dec a          ; a decade down
  ld (FDEC),a
  ld hl,FNUM
  ld de,FDEN
  ld a,32        ; all 32 bytes
  call DGSPAN    ; still below 1?
  jr c,FDOWN

; N * 10^6 / D then runs from 10^6 to
; just under 10^7: the seven digits.

FPRECI:
  ld a,6         ; N = N * 10^6
  ld (FCOUNT),a

FMULT:
  ld hl,FNUM
  ld b,32        ; all 32 bytes
  xor a
  call DMCOUNT   ; times 10
  jp c,TRAP_IQ
  ld a,(FCOUNT)
  dec a
  ld (FCOUNT),a
  jr nz,FMULT    ; six times

; Long division, a bit at a time: the
; trial divisor starts at D * 2^24 and
; halves each step, for 25 quotient
; bits, and N keeps the remainder.

  ld hl,FDEN
  ld de,FTMP
  ld bc,32
  ldir           ; FTMP = D
  ld hl,FTMP
  ld a,32        ; all 32 bytes
  ld b,24
  call DLSPAN    ; FTMP = D * 2^24
  jp c,TRAP_IQ
  ld hl,0
  ld (FQUOT),hl  ; the quotient, 0
  ld (FQUOT+2),hl
  ld a,25        ; bits 24 down to 0
  ld (FCOUNT),a

FQDIV:
  ld hl,FNUM
  ld de,FTMP
  ld a,32        ; all 32 bytes
  call DGSPAN    ; N below the divisor?
  jr c,FBIT0
  ld hl,FNUM
  ld de,FTMP
  ld a,32        ; all 32 bytes
  call DSSPAN    ; no: subtract it
  scf            ; and a 1 bit
  jr FQBIT

FBIT0:
  or a           ; a 0 bit

FQBIT:
  ld hl,FQUOT
  ld b,4         ; its four bytes

FQLOOP:
  rl (hl)        ; shift the bit into
  inc hl         ; the quotient
  djnz FQLOOP
  ld hl,FTMP
  ld a,32        ; all 32 bytes
  call DRSPAN    ; the divisor halves
  ld a,(FCOUNT)
  dec a          ; bits left
  ld (FCOUNT),a
  jr nz,FQDIV

; Round by the remainder R: 2R against
; D. Above rounds up, below down, and a
; tie goes to the even quotient.

  ld hl,FNUM     ; double R
  ld a,32        ; all 32 bytes
  ld b,1
  call DLSPAN
  jp c,TRAP_IQ
  ld hl,FNUM     ; 2R
  ld de,FDEN
  ld a,32        ; all 32 bytes
  call DGSPAN    ; against D
  jr c,FDCARRY   ; below: keep
  jr nz,FINCR    ; above: round up
  ld a,(FQUOT)   ; a tie: an odd
  and 1          ; quotient rounds up
  jr z,FDCARRY

FINCR:
  ld hl,FQUOT
  ld b,4         ; its four bytes

FQINC:
  inc (hl)       ; add 1, with carry
  jr nz,FDCARRY
  inc hl
  djnz FQINC

; Rounding up from 9999999 gives 10^7,
; eight digits: make it 10^6 and raise
; the exponent, before the form is
; chosen.

FDCARRY:
  ld hl,(FQUOT)  ; 10^7?
  ld de,$9680    ; 10^7 is 989680h
  or a
  sbc hl,de
  jr nz,FDIGITS
  ld a,(FQUOT+2)
  cp $98         ; its high byte
  jr nz,FDIGITS
  ld hl,$4240    ; 10^6 is 0F4240h
  ld (FQUOT),hl
  ld hl,$000F
  ld (FQUOT+2),hl
  ld a,(FDEC)
  inc a          ; a decade up
  ld (FDEC),a

; Seven digits by repeated subtraction
; of the powers 10^6 down to 1 in
; FTABLE, written as ASCII over N, no
; longer needed. FINPUT is the cursor.

FDIGITS:
  ld hl,FTABLE   ; 10^6 first
  ld (FPTR),hl
  ld hl,FNUM     ; the digits go here
  ld (FINPUT),hl
  ld a,7
  ld (FCOUNT),a  ; seven digits

FDLOOP:
  ld hl,(FPTR)
  ld de,FTMP
  ld bc,3
  ldir           ; FTMP = the power
  ld (FPTR),hl   ; the next one
  xor a
  ld (FTEMP),a   ; the digit, 0 so far

FDSUB:
  ld hl,FQUOT
  ld de,FTMP
  ld a,3         ; a power's 3 bytes
  call DGSPAN    ; below the power?
  jr c,FDONE
  ld hl,FQUOT
  ld de,FTMP
  ld a,3         ; a power's 3 bytes
  call DSSPAN    ; no: subtract it
  ld a,(FTEMP)
  inc a          ; and count it
  ld (FTEMP),a
  jr FDSUB

FDONE:
  ld a,(FTEMP)
  add a,'0'      ; as ASCII
  ld hl,(FINPUT)
  ld (hl),a      ; the next digit
  inc hl
  ld (FINPUT),hl
  ld a,(FCOUNT)
  dec a          ; digits left
  ld (FCOUNT),a
  jr nz,FDLOOP
  ld hl,FNUM+6   ; the last digit
  ld b,7

FTRIM:
  ld a,(hl)
  cp '0'         ; a trailing zero?
  jr nz,FTRIMEND
  dec hl
  djnz FTRIM

FTRIMEND:
  ld a,b         ; digits to show, 1..7
  ld (FDIGLEN),a
  jr FFORM

FZEROV:
  xor a
  ld (FSIGN),a   ; +, even for -0
  ld (FDEC),a    ; exponent 0
  ld a,'0'
  ld (FNUM),a    ; the one digit, 0
  ld a,1         ; one digit
  ld (FDIGLEN),a

; Write the text at FTEXT through FPUT,
; IX the cursor: the sign, then the
; digits in one of three forms.

FFORM:
  ld ix,FTEXT
  xor a
  ld (FLEN),a    ; no text yet
  ld a,(FSIGN)
  or a           ; negative?
  ld a,' '       ; a space, unless
  jr z,FSIGNOUT
  ld a,'-'       ; negative

FSIGNOUT:
  call FPUT      ; the sign
  ld a,(FDEC)
  bit 7,a        ; below 1?
  jr nz,FNEG
  cp 7           ; 10^7 or more takes
  jr nc,FSCI     ; the E form
  inc a
  ld c,a         ; the integer digits
  ld a,(FDIGLEN)
  ld b,a         ; the digits to show
  ld hl,FNUM

; At or above 1, written out: C integer
; digits, with zeros when fewer digits
; are shown, then a point and the rest,
; if there are any.

FPOS:
  ld a,b
  or a           ; digits used up?
  ld a,'0'       ; then a zero
  jr z,FPOSPUT
  ld a,(hl)      ; else the next digit
  inc hl
  dec b

FPOSPUT:
  call FPUT
  dec c          ; integer digits left
  jr nz,FPOS
  ld a,b
  or a           ; no more digits?
  jp z,FFINISH
  ld a,'.'
  call FPUT      ; the point
  jr FPRDIG

FNEG:
  cp $FE         ; below -2 takes
  jr c,FSCI      ; the E form
  ld a,'.'       ; no 0 before it
  call FPUT      ; the point
  ld a,(FDEC)
  cp $FE
  jr nz,FNDIG
  ld a,'0'       ; .0 for -2
  call FPUT

FNDIG:
  ld a,(FDIGLEN)
  ld b,a         ; the digits to show
  ld hl,FNUM

FPRDIG:
  ld a,(hl)      ; the digits
  call FPUT
  inc hl         ; the next
  djnz FPRDIG
  jp FFINISH

; The E form: one digit, a point and
; the rest if there are more, then E,
; the sign and two exponent digits.

FSCI:
  ld hl,FNUM     ; the first digit
  ld a,(hl)
  call FPUT
  inc hl
  ld a,(FDIGLEN)
  dec a          ; more to show?
  ld b,a
  jr z,FEXP
  ld a,'.'
  call FPUT      ; the point

FSCIDIG:
  ld a,(hl)      ; the other digits
  call FPUT
  inc hl
  djnz FSCIDIG

FEXP:
  ld a,'E'
  call FPUT      ; the E
  ld a,(FDEC)
  bit 7,a        ; a negative exponent?
  jr z,FEXPPLUS
  neg            ; its size
  ld c,a
  ld a,'-'       ; the minus
  call FPUT
  jr FEXPTENS

FEXPPLUS:
  ld c,a
  ld a,'+'       ; or a plus
  call FPUT

FEXPTENS:
  ld a,c
  ld b,'0'       ; the tens digit

FEXPDIV:
  cp 10          ; tens left?
  jr c,FEXPDONE
  sub 10         ; one ten more
  inc b
  jr FEXPDIV

FEXPDONE:
  ld c,a         ; the units
  ld a,b
  call FPUT      ; the tens digit
  ld a,c
  add a,'0'
  call FPUT      ; the units digit

FFINISH:
  xor a          ; the NUL, outside B
  ld (ix+0),a
  ld a,(FLEN)
  ld b,a         ; the length
  ld hl,FTEXT
  pop ix         ; the caller's IX
  ret

; Append A to the text at IX, advancing
; IX and FLEN. No form passes 13 bytes,
; so FTEXT's 14 hold the text and its
; NUL. AF and IX change.

FPUT:
  ld (ix+0),a    ; the byte
  inc ix
  ld a,(FLEN)
  inc a          ; the length grows
  ld (FLEN),a
  ret

; The powers of ten 10^6 down to 1 for
; the digits, as three-byte integers,
; low byte first.

FTABLE:
  DB $40,$42,$0F
  DB $A0,$86,$01
  DB $10,$27,$00
  DB $E8,$03,$00
  DB $64,$00,$00
  DB $0A,$00,$00
  DB $01,$00,$00
FMTEND:
