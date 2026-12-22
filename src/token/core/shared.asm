; Return HL at next header.
rowAfter:
  ld e,(hl)
  ld d,0
  ld a,e
  or a
  jr nz,rowAdd
  inc hl
  ld d,(hl)
  inc hl
  ld e,(hl)
rowAdd:
  add hl,de
  ret

; Step HL past the token there, with its
; operands. Only AF and HL change.

tokSkip:
  ld a,(hl)
  inc hl         ; past the token
  cp 32
  jr nc,tsHigh
  cp 10
  jr z,tsLen
  cp 18
  jr z,tsLen
  cp 8
  jr z,tsTwo
  cp 12
  jr c,tsOne
  cp 13
  jr z,tsRef
  cp 16
  jr nc,tsRef
  call tsLen
tsRef:
  inc hl
  jr tsThree
tsLen:
  push de
  ld e,(hl)      ; the length
  ld d,0
  inc hl
  add hl,de      ; past the bytes
  pop de
  ret

tsHigh:
  cp $83         ; DATA
  jr z,tsLen
  cp $8F
  jr nz,tsCheck
tsRem:
  ld a,(hl)
  inc hl
  or a
  jr nz,tsRem
  dec hl
  ret
tsCheck:
  cp $96         ; DEF keeps 18
  ret nz
tsDef:
  push de
  ld de,18       ; past the eighteen
  add hl,de
  pop de
  ret

tsThree:
  inc hl
tsTwo:
  inc hl         ; two bytes

tsOne:
  inc hl         ; one byte
  ret

mulDigit:
  push hl
  ld h,d
  ld l,e         ; HL = the number
  add hl,hl      ; times 2
  add hl,hl      ; times 4
  add hl,de      ; times 5
  add hl,hl      ; times 10
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ex de,hl       ; DE = the number
  pop hl
  ret

; Zero, or fill with A, the B bytes at
; HL.
edZero:
  xor a
edClear:
  ld (hl),a
  inc hl
  djnz edClear
  ret

; The key waiting, or 0.
rawPoll:
  ld e,$FF
  ld c,6
  push ix
  push iy
  call 5
  pop iy
  pop ix
  ret

; E and D hold the name. B selects
; the CALL prefix or the full REG list.
; Return Z and the register code in A.

regFind:
  ld hl,CRegT
regLoop:
  ld a,(hl)
  inc hl
  cp e
  jr nz,regNext
  ld a,(hl)
  cp d
  jr z,regMatch
regNext:
  inc hl
  inc hl
  djnz regLoop
  ret
regMatch:
  inc hl
  ld a,(hl)
  ret

; Low bits index CtA. Add one modulo
; eight for Craf. Bit 7 selects a pair.
; Bit 6 selects carry from F.

CRegT:    DB    "A",0,0,"B",0,2
          DB    "C",0,1,"D",0,4
          DB    "E",0,3,"H",0,6
          DB    "L",0,5,"BC",129
          DB    "DE",131,"HL",133
          DB    "F",0,7,"AF",135
          DB    "CY",71

%include "UPPER.ASM"
