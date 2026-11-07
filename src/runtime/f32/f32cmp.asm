; All seven masks require valid inputs.

; A=mask1..7 with >1, =2 and <4.
; HL=left/result, DE=right (f32).
; Result: f32 -1 or canonical zero.
; TRAP_IQ leaves the result unchanged.
; IX/IY/alts preserved. Main regs/flags
; are scratch. No workspace is used.
; ABI: docs/numeric-logic-abi.md

F32CMP:
  dec a          ; mask0 becomes255
  cp 7           ; admit only1..7
  jp nc,TRAP_IQ
  inc a          ; restore valid mask
  exx            ; protect caller alts
  push bc
  push de
  push hl
  exx            ; original operands
  push hl        ; atomic destination
  push af        ; selected relation
  push de        ; right input pointer
  call F32LOAD   ; canonical left raw
  exx            ; retain left in alts
  pop hl         ; right source pointer
  call F32LOAD   ; canonical right raw
  exx            ; left main,right alts
  ld a,d         ; differing signs first
  exx
  xor d
  exx
  and $80        ; isolate the sign bit
  jr nz,CMPSIGN
  ld a,d         ; compare high to low
  exx
  cp d
  exx
  jr nz,CMPDIFF  ; first differing byte
  ld a,e         ; next magnitude byte
  exx
  cp e
  exx
  jr nz,CMPDIFF  ; first differing byte
  ld a,h         ; next magnitude byte
  exx
  cp h
  exx
  jr nz,CMPDIFF  ; first differing byte
  ld a,l         ; final magnitude byte
  exx
  cp l
  exx
  jr nz,CMPDIFF  ; first differing byte
  ld a,2         ; all raw bytes equal
  jr CMPTEST

CMPDIFF:
  ld a,1         ; raw left greater
  jr nc,CMPMAG
  ld a,4         ; raw left smaller

CMPMAG:
  bit 7,d        ; negatives reverse raw
  jr z,CMPTEST
  xor 5          ; swap >1 and <4
  jr CMPTEST

CMPSIGN:
  ld a,1         ; nonnegative is >
  bit 7,d
  jr z,CMPTEST
  ld a,4         ; negative left smaller

CMPTEST:
  ld b,a         ; actual relation bit
  pop af         ; requested mask
  and b          ; union of comparisons
  ld de,0
  ld hl,0        ; false canonical +zero
  jr z,CMPSTORE
  ld de,$BF80    ; true exact minus1

CMPSTORE:
  pop bc         ; checks all complete
  ld a,l
  ld (bc),a      ; result low byte
  inc bc
  ld a,h
  ld (bc),a      ; result second byte
  inc bc
  ld a,e
  ld (bc),a      ; result third byte
  inc bc
  ld a,d
  ld (bc),a      ; result sign/exponent
  exx            ; restore caller alts
  pop hl
  pop de
  pop bc
  exx            ; caller banks restored
  ret
CMPEND:
