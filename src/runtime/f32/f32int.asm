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

%include "FLOOROPS.ASM"
INTEND:
