; The numeric comparison entry. Both
; values are loaded and checked even
; when the mask settles the answer.

; Compare the f32 at HL with the one at
; DE and leave -1 at HL if the relation
; is in mask A, else +0. The mask bits
; are 1 for greater, 2 for equal and 4
; for less, so <> is 5, >= is 3 and <=
; is 6. A mask of 0 or above 7, or an
; exponent 255 value, jumps to TRAP_IQ,
; which does not return, with HL's
; bytes unchanged. The values may
; overlap. No workspace. IX, IY and the
; alternates are kept. Other registers
; and flags change.

F32CMP:
  dec a          ; 0 wraps to 255,
  cp 7           ; so this admits 1..7
  jp nc,TRAP_IQ
  inc a
  exx            ; the caller's
  push bc        ; alternates
  push de
  push hl
  exx
  push hl        ; the destination
  push af        ; the mask
  push de        ; the right value
  call F32LOAD   ; DEHL = the left
  exx            ; parked in the alts
  pop hl
  call F32LOAD   ; DEHL = the right
  exx            ; left DEHL, right alts
  ld a,d         ; the two signs
  exx
  xor d          ; differ?
  exx
  and $80
  jr nz,CMPSIGN

; Of one sign, values with zero made +0
; order as their raw bytes do, so the
; first byte from the top that differs
; decides.

  ld a,d         ; the top byte
  exx
  cp d
  exx
  jr nz,CMPDIFF
  ld a,e         ; the next
  exx
  cp e
  exx
  jr nz,CMPDIFF
  ld a,h         ; and the next
  exx
  cp h
  exx
  jr nz,CMPDIFF
  ld a,l         ; the low byte
  exx
  cp l
  exx
  jr nz,CMPDIFF
  ld a,2         ; equal
  jr CMPTEST

CMPDIFF:
  ld a,1         ; left raw greater
  jr nc,CMPMAG
  ld a,4         ; left raw less

CMPMAG:
  bit 7,d        ; both negative: a
  jr z,CMPTEST   ; larger raw value
  xor 5          ; is less, 1 and 4 swap
  jr CMPTEST

CMPSIGN:
  ld a,1         ; left positive: >
  bit 7,d
  jr z,CMPTEST
  ld a,4         ; left negative: <

CMPTEST:
  ld b,a         ; the relation
  pop af         ; the mask
  and b          ; in the mask?
  ld de,0
  ld hl,0        ; false: +0
  jr z,CMPSTORE
  ld de,$BF80    ; true: -1

CMPSTORE:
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
  exx            ; the caller's
  pop hl         ; alternates back
  pop de
  pop bc
  exx
  ret
CMPEND:
