; NOT, AND and OR. Each operand is
; floored to a signed 16-bit word, the
; bits are combined and the result is
; promoted back to an f32.

; Apply operation A to the f32 values at
; HL and DE, leaving the result at HL:
; 0 is NOT, which ignores DE, 1 is
; AND, 2 is OR and 3 is XOR. The last
; three convert the right value first,
; as the reference does. A floor
; outside -32768 to 32767, an exponent
; 255 value or an A above 3 jumps to
; TRAP_IQ, which does not return, with
; HL's bytes kept. The words go in
; LOGWORK, so calls must not overlap.
; IX, IY and the alternates are kept.
; See docs/numeric-logic-abi.md.

F32LOG:
  cp 4           ; an operation 0..3?
  jp nc,TRAP_IQ
  push hl        ; the destination
  push af        ; the operation
  or a           ; NOT?
  jr z,LNOT
  ex de,hl       ; HL = the right value
  push de        ; the left, for later
  ld de,LOGWORK+2
  call F32I16    ; the right's word
  pop hl
  ld de,LOGWORK
  call F32I16    ; the left's word
  pop af
  dec a          ; 1 is AND
  ld hl,(LOGWORK)
  ld de,(LOGWORK+2)
  jr z,LAND      ; Z is from the DEC
  dec a          ; 2 is OR
  jr z,LOR
  ld a,l         ; XOR the low bytes
  xor e
  ld l,a
  ld a,h         ; then the high bytes
  xor d
  ld h,a
  jr LSTORE

LOR:
  ld a,l         ; OR the low bytes
  or e
  ld l,a
  ld a,h         ; then the high bytes
  or d
  ld h,a
  jr LSTORE

LAND:
  ld a,l         ; AND the low bytes
  and e
  ld l,a
  ld a,h         ; then the high bytes
  and d
  ld h,a
  jr LSTORE

LNOT:
  ld de,LOGWORK
  call F32I16    ; its word
  pop af         ; drop the operation
  ld hl,(LOGWORK)
  ld a,l         ; NOT flips every bit
  cpl
  ld l,a
  ld a,h         ; the high byte's too
  cpl
  ld h,a

LSTORE:
  ld (LOGWORK),hl
  ld hl,LOGWORK  ; the word result
  pop de         ; the destination
  jp I16F32      ; promote, and return
LOGEND:
