; The scanning half of F32DEC, which
; turns decimal text into an f32 for
; source literals, DATA items, INPUT
; and VAL. It reads a sign, digits with
; at most one point, then an E with an
; optional sign and digits, keeping the
; digits exactly as an integer in DNUM.
; DROUND, in DECF32.ASM, then rounds
; once to an f32.

; Convert the B bytes of text at HL, B
; from 0 to 255, and store the f32 at
; DE. Spaces are skipped everywhere. C
; bit 0 reads the tokens AAh and ABh as
; + and -, and bit 1 skips TABs too.
; The longest number at the start is
; taken, and no number gives 0. Returns
; HL after it and B the bytes left. The
; text, DE's bytes and DWORK must not
; overlap. Overflow jumps to TRAP_FOV,
; which does not return, with nothing
; written. Not reentrant. IX, IY and
; the alternates are kept. Other
; registers and flags change.

F32DEC:
  push ix        ; DMCOUNT changes IX
  ld (DINPUT),hl
  ld (DRESULT),de
  ld a,b
  ld (DREM),a    ; the bytes left
  ld a,c
  and 3          ; the two option bits
  ld (DOPT),a    ; bit 2 marks a point
  xor a
  ld (DSIGN),a   ; positive, so far
  ld (DFRACT),a  ; digits after a point
  ld (DSIGS),a   ; significant digits
  ld hl,0        ; no E exponent yet
  ld (DPOWER),hl
  ld hl,DNUM     ; the digits so far, 0
  call DZ128
  ld hl,DDEN     ; the denominator, 1
  call DZ128
  ld a,1
  ld (DDEN),a
  call DPEEK     ; a leading sign?
  cp '-'
  jr nz,DPPLUS
  ld a,$80       ; negative
  ld (DSIGN),a
  call DADV
  jr DPMANT

DPPLUS:
  cp '+'         ; a plus is skipped
  call z,DADV

; The significand. Leading zeros are
; skipped, so DSIGS counts from the
; first nonzero digit and DNUM holds at
; most 255 digits, well inside 1024
; bits. Every digit after a point
; counts in DFRACT, zeros too.

DPMANT:
  call DPEEK
  cp '0'         ; a digit?
  jr c,DPNODIG
  cp '9'+1
  jr nc,DPNODIG
  sub '0'
  push af        ; the digit
  or a           ; a nonzero digit
  jr nz,DPMUL
  ld a,(DSIGS)   ; or a zero after one
  or a           ; joins DNUM
  jr z,DPMDONE
  xor a          ; the zero digit again

; DNUM = 10 DNUM + A, over only the
; bytes its digits can fill: one more
; than half their count, as each byte
; holds two digits and more.

DPMUL:
  ld c,a         ; the digit
  ld a,(DSIGS)
  srl a          ; half the digits
  inc a
  ld b,a         ; the span, 1 to 128
  ld a,c
  ld hl,DNUM
  call DMCOUNT   ; no carry leaves it

DPMDONE:
  pop af
  ld c,a         ; the digit
  ld a,(DSIGS)
  or a           ; counting already?
  jr nz,DPSIG
  ld a,c
  or a           ; a leading zero is
  jr z,DPFRAC    ; not significant
  xor a

DPSIG:
  inc a
  ld (DSIGS),a   ; one more significant

DPFRAC:
  ld a,(DOPT)
  bit 2,a        ; after the point?
  jr z,DPDIGEND
  ld a,(DFRACT)
  inc a          ; one more after it
  ld (DFRACT),a

DPDIGEND:
  call DADV      ; past the digit
  jr DPMANT

DPNODIG:
  cp '.'         ; a point?
  jr nz,DPEXPO
  ld a,(DOPT)
  bit 2,a        ; a second one ends
  jr nz,DPEND    ; the number
  set 2,a        ; the point is seen
  ld (DOPT),a
  call DADV
  jr DPMANT

; An E with no digits after it adds
; nothing, so VAL("1E+") is 1, as in
; the reference, but the E and its sign
; are still consumed. Only a capital E
; is taken.

DPEXPO:
  cp 'E'         ; an exponent?
  jr nz,DPEND
  call DADV      ; past the E
  call DPEEK     ; and a sign?
  cp '-'
  jr nz,DPEPLUS
  ld a,(DSIGN)
  set 0,a        ; a negative exponent
  ld (DSIGN),a
  call DADV
  jr DPEDIG

DPEPLUS:
  cp '+'
  call z,DADV    ; a plus is skipped

; The exponent's digits build up in
; DPOWER, which stops at 32767: an
; exponent that large already settles
; the result as 0 or OVERFLOW.

DPEDIG:
  call DPEEK
  cp '0'         ; a digit?
  jr c,DPEXEND
  cp '9'+1
  jr nc,DPEXEND
  sub '0'
  ld c,a         ; the digit
  ld hl,(DPOWER)
  ld a,h         ; 3277 or more would
  cp $0C         ; pass 32767 times 10
  jr c,DPEMUL
  jr nz,DPEMAX
  ld a,l
  cp $CD         ; 3277 is 0CCDh
  jr nc,DPEMAX

DPEMUL:
  add hl,hl
  ld e,l
  ld d,h         ; DE = 2 x
  add hl,hl
  add hl,hl      ; HL = 8 x
  add hl,de      ; HL = 10 x
  ld e,c
  ld d,0
  add hl,de      ; plus the digit
  bit 7,h        ; 32768 or 32769?
  jr z,DPESTORE

DPEMAX:
  ld hl,32767    ; enough to decide

DPESTORE:
  ld (DPOWER),hl
  call DADV      ; past the digit
  jr DPEDIG

DPEXEND:
  ld a,(DSIGN)
  bit 0,a        ; a negative exponent?
  jr z,DPEND
  ld de,(DPOWER)
  ld hl,0        ; negate it
  or a
  sbc hl,de
  ld (DPOWER),hl

DPEND:
  jr DROUND      ; round, in DECF32.ASM

; Return the next byte of the text in
; A, with HL at it, first consuming any
; spaces, and TABs too under option bit
; 1. Under option bit 0 the tokens AAh
; and ABh come back as + and -. At the
; end of the text A is 0 and Z is set.
; AF, C and HL change.

DPEEK:
  ld hl,(DINPUT)
  ld a,(DREM)
  or a           ; any bytes left?
  ret z          ; A = 0
  ld a,(hl)
  cp ' '         ; spaces join digits
  jr z,DPSPACE
  cp 9           ; a TAB?
  jr nz,DPMAP
  ld a,(DOPT)
  bit 1,a        ; skipped in source
  jr z,DPTAB

DPSPACE:
  call DADV
  jr DPEEK

DPTAB:
  ld a,9         ; else a TAB ends it
  ret

DPMAP:
  cp $AA         ; the + token?
  jr z,DPTOK
  cp $AB         ; the - token?
  ret nz

DPTOK:
  ld c,a
  ld a,(DOPT)
  bit 0,a        ; tokens as signs?
  ld a,c
  ret z          ; no: returned as is
  sub $AA        ; Z for the + token
  jr z,DPTPLUS
  ld a,'-'       ; ASCII minus
  ret

DPTPLUS:
  ld a,'+'       ; ASCII plus
  ret

; Consume one byte of the text, which
; the caller knows is there. AF and HL
; change.

DADV:
  ld hl,(DINPUT)
  inc hl         ; past the byte
  ld (DINPUT),hl
  ld a,(DREM)
  dec a          ; one fewer left
  ld (DREM),a
  ret
