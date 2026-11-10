; The unary entry: negation, ABS and
; SGN, done in place on an f32 in
; memory. The value is loaded and
; checked before anything is written.

; Apply operation A to the f32 at HL in
; place: 0 negates, 1 gives ABS and 2
; gives SGN, 1, 0 or -1. Zero stays +0
; under all three. An A above 2 or an
; exponent 255 value jumps to TRAP_IQ,
; which does not return, before
; anything is written. The four bytes
; must not wrap, and must be clear of
; code and the live stack. IX, IY and
; the alternates are kept. Other
; registers and flags change.

F32UNA:
  cp 3           ; an operation 0..2?
  jp nc,TRAP_IQ
  push hl        ; the destination
  push af        ; the operation
  call F32LOAD   ; DEHL, checked
  pop af
  or a           ; 0 negates
  jr z,FUNEG
  dec a          ; 1 is ABS
  jr z,FUABS
  ld a,d         ; SGN: 0 gives 0
  or e
  or h
  or l
  jr z,FUSTORE
  ld b,d         ; the sign
  ld de,$3F80    ; +1
  ld hl,0
  bit 7,b
  jr z,FUSTORE
  set 7,d        ; -1
  jr FUSTORE

FUNEG:
  ld a,d         ; 0 stays +0
  or e
  or h
  or l
  jr z,FUSTORE
  ld a,d         ; else flip the
  xor $80        ; sign bit
  ld d,a
  jr FUSTORE

FUABS:
  res 7,d        ; clear the sign

FUSTORE:
  pop bc         ; the destination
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
  ret

UNAEND:
