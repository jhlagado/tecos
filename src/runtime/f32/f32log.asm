; BASIC logic uses signed 16-bit values.
; Conversion errors leave inputs intact.

; A=0 NOT, 1 AND or 2 OR.
; HL=left/result, DE=right (f32).
; NOT ignores DE. Result is f32.
; LOGWORK is four private bytes.
; IX/IY/alts preserved, main regs/flags
; scratch. Calls must not overlap.
; ABI: docs/numeric-logic-abi.md

F32LOG:
  cp 3           ; admit only0..2
  jp nc,TRAP_IQ
  push hl        ; public destination
  push af        ; selected operation
  or a
  jr z,LNOT
  ex de,hl       ; right source first
  push de        ; retain left pointer
  ld de,LOGWORK+2
  call F32I16    ; right floor and range
  pop hl         ; original left source
  ld de,LOGWORK
  call F32I16    ; left floor and range
  pop af         ; both values admitted
  dec a          ; AND is operation1
  ld hl,(LOGWORK)
  ld de,(LOGWORK+2)
  jr z,LAND      ; Z is from DEC
  ld a,l         ; OR low/high words
  or e
  ld l,a
  ld a,h         ; include the sign bit
  or d
  ld h,a
  jr LSTORE

LAND:
  ld a,l         ; AND low/high words
  and e
  ld l,a
  ld a,h         ; include the sign bit
  and d
  ld h,a
  jr LSTORE

LNOT:
  ld de,LOGWORK
  call F32I16    ; convert sole operand
  pop af         ; discard operation0
  ld hl,(LOGWORK)
  ld a,l         ; invert both int bytes
  cpl
  ld l,a
  ld a,h         ; invert the sign too
  cpl
  ld h,a

LSTORE:
  ld (LOGWORK),hl
  ld hl,LOGWORK  ; owned int16 result
  pop de         ; public destination
  jp I16F32      ; exact promotion/RET
LOGEND:
