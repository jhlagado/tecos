; Floor and conversion to a 16-bit word,
; for % variables, Boolean operands,
; subscripts and addresses, and the
; exact promotion of a word back to an
; f32. No static work and no call to
; the arithmetic core.

%include "FLOORENT.ASM"

; As F32I16 below, for an address: the
; floor may be -32768 to 65535, and a
; negative one is taken modulo 65536,
; so -1 is FFFFh, as PEEK and POKE
; allow in Level II.

F32ADR:
  scf            ; an address
  jr FIKIND

; Floor the f32 at HL and store it at
; DE as a signed word, low byte first.
; A floor outside -32768 to 32767, or
; an exponent 255 value, jumps to
; TRAP_IQ, which does not return, with
; DE's bytes unchanged. HL's value is
; read in full first, so the two may
; overlap. Neither may wrap or overlap
; code or the live stack. IX, IY and
; the alternates are kept. Other
; registers and flags change.

F32I16:
  or a           ; signed

FIKIND:
  push af        ; CF set for an address
  push de        ; the destination

; Only a negative value needs its floor
; worked out. A positive one's floor is
; its whole part, which the shift below
; leaves. -1, the value every true
; relation gives, is stored at once.

  push hl        ; the value's address
  ld c,(hl)      ; the low word
  inc hl
  ld b,(hl)
  inc hl
  ld e,(hl)      ; the high word
  inc hl
  ld d,(hl)      ; sign and exponent
  ld h,b
  ld l,c         ; DEHL = the value
  bit 7,d        ; negative?
  jr z,FIPOS
  ld a,d
  cp $BF         ; -1 is BF800000h
  jr nz,FIFLOOR
  ld a,e
  xor $80
  or h
  or l           ; the other bytes?
  jr nz,FIFLOOR
  pop hl         ; drop the address
  ld hl,$FFFF    ; -1
  jr FIWRITE

FIFLOOR:
  pop hl         ; the value again
  call FLCALC    ; DEHL = the floor
  jr FIHAVE

FIPOS:
  pop af         ; drop the address

FIHAVE:
  ld a,d
  and $80        ; the sign
  ld b,a
  ld a,d
  and $7F
  add a,a        ; exponent bits 7..1
  bit 7,e        ; exponent bit 0
  jr z,FIEXP
  inc a

FIEXP:
  or a           ; a floor of 0?
  jr z,FIZERO
  cp 142         ; 2^15 or more?
  jr c,FIMAG
  jp nz,TRAP_IQ  ; 65536 or more
  bit 7,b        ; negative: only -32768
  jr nz,FIMIN

; 32768 to 65535 suits an address
; alone. The kind is under the
; destination on the stack. D is not
; needed again.

  ld c,e         ; the value's E
  pop de
  pop af         ; the kind
  push af
  push de
  ld e,c
  jp nc,TRAP_IQ  ; signed ends at 32767
  ld a,142       ; addresses go on
  jr FIMAG

FIMIN:
  ld a,e         ; any fraction bit
  or h           ; means below -32768
  or l
  jp nz,TRAP_IQ
  ld hl,$8000    ; -32768
  jr FIWRITE

; Shift the 24-bit significand down to
; leave the integer in HL. A shift of
; 24 or more, a positive value below 1,
; leaves nothing. Whole bytes move
; first, so at most seven single shifts
; follow.

FIMAG:
  ld c,a
  ld a,150
  sub c          ; 150 - the exponent
  cp 24          ; nothing left?
  jr nc,FIZERO
  set 7,e        ; the hidden bit
  cp 16          ; two bytes or more?
  jr c,FIBYTE
  ld l,e         ; down 16 bits
  ld h,0
  ld e,h
  sub 16

FIBYTE:
  cp 8           ; a byte or more?
  jr c,FIBITS
  ld l,h         ; down 8 bits
  ld h,e
  ld e,0
  sub 8

FIBITS:
  or a           ; no bits left?
  jr z,FISIGN
  ld c,a

FISHIFT:
  srl e
  rr h
  rr l           ; the integer in HL
  dec c
  jr nz,FISHIFT

FISIGN:
  bit 7,b        ; negative?
  jr z,FIWRITE
  xor a          ; negate HL: 0 - L,
  sub l
  ld l,a
  sbc a,a        ; then -borrow - H
  sub h
  ld h,a
  jr FIWRITE

FIZERO:
  ld hl,0        ; a floor of 0

FIWRITE:
  pop de         ; the destination
  pop af         ; drop the kind
  ld a,l
  ld (de),a      ; low byte
  inc de
  ld a,h
  ld (de),a      ; high byte
  ret

; Promote the signed word at HL to an
; f32 at DE, exactly. The word is read
; first, so the two may overlap.
; Neither may wrap or overlap code or
; the live stack. 0 gives +0. There is
; no error. IX, IY and the alternates
; are kept. Other registers and flags
; change.

I16F32:
  push de        ; the destination
  ld c,(hl)      ; read the word
  inc hl
  ld h,(hl)
  ld l,c
  ld a,h
  and $80        ; the sign
  ld b,a
  jr z,IPMAG
  xor a          ; the size, -HL, and
  sub l          ; -32768 gives 8000h
  ld l,a
  sbc a,a
  sub h
  ld h,a

; The size M, shifted up until bit 23
; is set, is the significand. Each
; shift lowers the exponent from 150,
; where an f32 is worth M itself.

IPMAG:
  ld de,0        ; E, the top byte
  ld a,h
  or l           ; zero?
  jr z,IPOUT     ; DEHL is +0

; The word moves up a byte, or two when
; its high byte is zero, so at most
; seven single shifts follow.

  ld a,h
  or a           ; a high byte?
  ld a,142       ; the exponent, M << 8
  jr nz,IPBYTE
  ld h,l         ; up eight more
  ld l,e
  ld a,134       ; for M << 16

IPBYTE:
  ld e,h         ; EHL = M shifted
  ld h,l
  ld l,0

IPNORM:
  bit 7,e        ; bit 23 reached?
  jr nz,IPPACK
  add hl,hl
  rl e
  dec a          ; the exponent for 2M
  jr IPNORM

IPPACK:
  res 7,e        ; drop the hidden bit
  bit 0,a        ; exponent bit 0
  jr z,IPEXP
  set 7,e        ; goes to E bit 7

IPEXP:
  srl a          ; exponent bits 7..1
  or b           ; and the sign
  ld d,a
  jr IPOUT

IPOUT:
  pop bc         ; the destination
  jp FLSTORE     ; store, and return

; HL = HL * DE, signed words. A product
; outside -32768 to 32767 jumps to
; TRAP_IQ, as storing it in an integer
; would. The sizes are multiplied, a
; multiplier that fits a byte taking
; eight steps and any other sixteen,
; and the product takes the signs'
; XOR. AF, BC and DE change.

I16MUL:
  ld a,h
  xor d          ; the product's sign
  push af
  call IMABS     ; HL = its size
  ex de,hl
  call IMABS     ; and the other's
  ld a,h
  or a           ; does this one fit a
  jr z,IMSHORT   ; byte? Then it is
  ex de,hl       ; the multiplier
  ld a,h
  or a           ; or does the other?
  jr z,IMSHORT

; Neither fits a byte, so the product
; is 65536 or more.

IMBIG:
  jp TRAP_IQ     ; does not return

; DE = the multiplicand and L the
; multiplier, a byte.

IMSHORT:
  ld a,l         ; the multiplier
  ld hl,0        ; the product so far
  ld b,8         ; one step a bit

IMSTEP:
  add hl,hl      ; the product doubles
  jr c,IMBIG
  add a,a        ; the next bit down
  jr nc,IMNEXT
  add hl,de      ; add the multiplicand
  jr c,IMBIG

IMNEXT:
  djnz IMSTEP

; A negative product may be 32768 in
; size, a positive one 32767 at most.

  pop af         ; the sign, in bit 7
  jp p,IMPLUS
  call IMNEG     ; the product itself
  ld a,h
  or l
  ret z          ; zero has no sign
  bit 7,h        ; negative, as it must
  ret nz         ; be
  jr IMBIG       ; past -32768

IMPLUS:
  bit 7,h        ; past 32767?
  jr nz,IMBIG
  ret

; HL = the size of the signed word HL.
; -32768 gives 8000h. AF changes.

IMABS:
  bit 7,h        ; negative?
  ret z

; HL = -HL. AF changes.

IMNEG:
  xor a
  sub l          ; 0 - L
  ld l,a
  sbc a,a        ; then -borrow - H
  sub h
  ld h,a
  ret

; Divide the signed word HL by DE,
; which is not zero. Returns HL the
; quotient's size and DE the
; remainder's, with bit 7 of B set when
; the quotient is negative and bit 7 of
; C when the dividend is. AF changes.

IDCORE:
  ld a,h
  ld c,a         ; the dividend's sign
  xor d
  ld b,a         ; the quotient's sign
  push bc
  call IMABS     ; the dividend's size
  ex de,hl
  call IMABS     ; the divisor's
  ex de,hl       ; HL / DE, both sizes
  ld a,h
  ld c,l         ; AC = the dividend
  ld hl,0        ; the remainder
  ld b,16        ; one step a bit

IDSTEP:
  sla c          ; the next bit of the
  rla            ; dividend comes up
  adc hl,hl      ; into the remainder
  sbc hl,de      ; does the divisor go?
  jr nc,IDGOES
  add hl,de      ; no: put it back
  jr IDNEXT

IDGOES:
  inc c          ; a 1 in the quotient

IDNEXT:
  djnz IDSTEP
  ld d,a
  ld e,c         ; DE = the quotient
  ex de,hl       ; HL = it, DE remainder
  pop bc         ; the two signs
  ret

; HL = HL / DE, signed words, rounded
; down as storing an f32 quotient in an
; integer rounds it. DE is not zero:
; the caller's code tests that. A
; quotient of 32768, from -32768 / -1,
; jumps to TRAP_IQ. A negative quotient
; with a remainder goes one further
; down. AF, BC and DE change.

I16DIV:
  call IDCORE
  bit 7,b        ; a positive quotient?
  jr z,IMPLUS    ; 32768 is too large
  call IMNEG     ; a negative one
  ld a,d
  or e           ; with a remainder
  ret z
  dec hl         ; rounds down
  ret

; HL = HL \ DE: the quotient with its
; fraction dropped, so -7 \ 2 is -3. DE
; is not zero. 32768 jumps to TRAP_IQ.
; AF, BC and DE change.

I16IDV:
  call IDCORE
  bit 7,b        ; a positive quotient?
  jr z,IMPLUS
  jr IMNEG       ; a negative one

; HL = HL MOD DE: the remainder of that
; division, with the dividend's sign,
; so -7 MOD 2 is -1. DE is not zero.
; AF, BC and DE change.

I16MOD:
  call IDCORE
  ex de,hl       ; HL = the remainder
  bit 7,c        ; a negative dividend?
  ret z
  jr IMNEG

; The f32 values at HL and DE, each
; rounded down to a word, are divided,
; and the quotient, when A is 0, or the
; remainder, when A is 1, replaces the
; value at HL. Returns carry clear, or
; carry set with nothing stored when
; the divisor is zero. A value outside
; -32768 to 32767 jumps to TRAP_IQ. The
; words go in IDWORK, so calls must not
; overlap. Main registers change.

F32IDM:
  push af        ; which result
  push hl        ; the destination
  ex de,hl
  ld de,IDWORK
  call F32I16    ; the divisor's word
  pop hl
  push hl
  ld de,IDWORK+2
  call F32I16    ; the dividend's word
  ld hl,(IDWORK+2)
  ld de,(IDWORK)
  ld a,d
  or e           ; a zero divisor?
  jr z,IDZERO
  pop bc         ; the destination
  pop af
  push bc
  or a           ; the quotient?
  jr nz,IDREM
  call I16IDV    ; the quotient
  jr IDSTORE

IDREM:
  call I16MOD    ; the remainder

IDSTORE:
  ld (IDWORK),hl
  ld hl,IDWORK   ; the word result
  pop de         ; the destination
  call I16F32    ; promoted to an f32
  or a           ; carry clear
  ret

IDZERO:
  pop hl         ; drop both
  pop af
  scf
  ret

; Make the hex digits of the f32 at HL,
; rounded down to a word as an address
; is, so -32768 to 65535 or it is
; TRAP_IQ's error. Returns HL at the
; digits, with no leading zeros, and B
; their count, 1 to 4. They are in
; IDWORK. AF, C and DE change.

F32HEX:
  ld de,IDWORK
  call F32ADR    ; the word
  ld hl,(IDWORK)
  ld de,IDWORK   ; the digits go here
  ld b,4         ; four of them

HXDIGIT:
  xor a
  add hl,hl      ; the top four bits
  rla            ; come out into A
  add hl,hl
  rla            ; the second
  add hl,hl
  rla            ; the third
  add hl,hl
  rla            ; and the fourth
  add a,'0'      ; 0 to 9
  cp '9'+1
  jr c,HXPUT
  add a,7        ; A to F

HXPUT:
  ld (de),a      ; the digit
  inc de
  djnz HXDIGIT
  ld hl,IDWORK   ; from the first
  ld b,4

; Step past leading zeros, but keep the
; last digit.

HXLEAD:
  ld a,b
  dec a          ; one digit left?
  ret z
  ld a,(hl)
  cp '0'         ; a leading zero?
  ret nz
  inc hl
  dec b
  jr HXLEAD

IDWORK:   DW    0,0

%include "FLOOROPS.ASM"
INTEND:
