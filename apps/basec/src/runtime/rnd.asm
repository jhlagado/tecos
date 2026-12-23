; RND alone. The caller gives HL at an
; f32 argument slot. The result replaces
; it. Main registers change; IX, IY and
; the alternates survive. RT_CTX holds
; the shared random seed, so RANDOM and
; RANDOMIZE keep their usual meaning.
; The scripts use only copy, arithmetic
; and floor; no transcendental code is
; linked with this module.

VX        EQU   0
VY        EQU   1
VR        EQU   2
VA        EQU   3
VB        EQU   4
KONE      EQU   8
OADD      EQU   0
OSUB      EQU   1
OMUL      EQU   2
ODIV      EQU   3
OMOV      EQU   4
OFLR      EQU   5

; Copy the argument, run RND, then copy
; its exact f32 result back to the slot.

RN_FN:
  ld (MFDST),hl  ; the argument slot
  ld de,MVBASE   ; VX
  ld bc,4
  ldir
  call FRND
  ld hl,MVBASE+4*VR
  ld de,(MFDST)  ; the result slot
  ld bc,4
  ldir
  ret

; Shared arithmetic-script operations
; and classification, local to RND.

MFRUN:
  ld a,(hl)      ; the operation
  cp $FF         ; the end?
  ret z
  inc hl
  ld c,(hl)      ; destination cell
  inc hl
  ld b,(hl)      ; source cell
  inc hl
  push hl        ; the next step
  push af        ; keep the op
  ld a,b
  call MVADDR    ; HL = the source
  push hl
  ld a,c
  call MVADDR    ; HL = destination
  pop de         ; DE = the source
  pop af         ; the op again
  cp OMOV        ; a copy?
  jr z,MFRMOV
  cp OFLR        ; a floor?
  jr z,MFRFLR
  call F32BIN    ; HL = HL op DE
  jr MFRNXT

MFRMOV:
  ex de,hl       ; from source
  ld bc,4        ; to destination
  ldir
  jr MFRNXT

MFRFLR:
  call F32FLO    ; in place

MFRNXT:
  pop hl         ; the next step
  jr MFRUN

; HL = the address of cell A. DE
; changes.

MVADDR:
  ld l,a         ; cell number
  ld h,0
  add hl,hl
  add hl,hl      ; four bytes a cell
  ld de,MVBASE   ; first cell
  add hl,de      ; its address
  ret

; Classify cell A: return A = 0 for
; zero, 1 positive, FFh negative, with
; the flags of an OR. A zero exponent
; is zero, as the profile flushes
; subnormals. HL, BC and DE change.

MFTST:
  call MVADDR
  inc hl
  inc hl         ; byte 2
  ld a,(hl)
  and $80        ; exponent bit 0
  ld b,a
  inc hl         ; byte 3
  ld a,(hl)      ; sign and exponent
  ld c,a
  and $7F        ; exponent bits 7-1
  or b           ; zero exponent?
  ret z          ; A = 0
  ld a,c
  rlca           ; sign to carry
  sbc a,a        ; FFh if negative
  or 1           ; else 1
  ret

; RND: xorshift32 on the state at
; context word 24. A negative argument
; seeds from its magnitude's bits, zero
; mixes in the R register and a positive
; one just advances. A zero state, which
; a seed or RANDOM can leave, becomes 1
; first. The value is the top 24 state
; bits over 2^24. Above 1 the result is
; a whole number from 1 to INT(arg), as
; in Level II.

FRND:
  ld a,VX        ; the argument
  call MFTST
  or a           ; zero?
  jr z,MRNDR     ; zero mixes R
  inc a          ; negative?
  jr nz,MRNDNZ   ; positive goes on
  ld hl,MVBASE+3
  ld a,(hl)      ; keep its sign
  push af
  res 7,(hl)     ; its magnitude
  ld hl,MVBASE   ; |x| bits
  ld de,RT_CTX+24
  ld b,4         ; four bytes

MRNDS:
  ld a,(hl)      ; bits xor A5h
  xor $A5
  ld (de),a      ; the seed
  inc hl
  inc de
  djnz MRNDS

; x goes back to negative, so the test
; for above 1 fails.

  pop af
  ld (MVBASE+3),a
  jr MRNDNZ      ; check for zero

MRNDR:
  ld a,r         ; refresh counter
  ld hl,RT_CTX+27
  xor (hl)       ; into bits 24-31
  ld (hl),a

MRNDNZ:
  ld hl,(RT_CTX+24)
  ld a,h
  or l           ; low word zero?
  ld hl,(RT_CTX+26)
  or h
  or l           ; a zero state?
  jr nz,MRNDGO
  ld a,1         ; seed 1
  ld (RT_CTX+24),a

MRNDGO:
  ld b,13        ; s ^= s << 13
  call MRSHL
  ld b,17        ; s ^= s >> 17
  call MRSHR
  ld b,5         ; s ^= s << 5
  call MRSHL

; The value: state bits 31-8 over 2^24,
; normalised. It is exact.

  ld hl,(RT_CTX+25)
  ld a,(RT_CTX+27)
  ld c,a         ; C:HL = 24 bits
  ld b,126       ; exponent if bit 23
  ld a,c
  or h
  or l           ; all zero?
  jr z,MRZERO

MRNORM:
  bit 7,c        ; normalised?
  jr nz,MRPACK
  add hl,hl      ; shift left
  rl c           ; carry into C
  dec b          ; one less exponent
  jr MRNORM

MRZERO:
  ld b,0         ; a zero result
  ld c,b         ; all zero

MRPACK:
  ld (MVBASE+4*VR),hl
  ld a,c         ; byte 2
  and $7F        ; drop the hidden bit
  srl b          ; exponent bit 0
  jr nc,MRP2
  or $80         ; goes to bit 7

MRP2:
  ld (MVBASE+4*VR+2),a
  ld a,b         ; exponent bits 7-1
  ld (MVBASE+4*VR+3),a

; Above 1: INT(RND * INT(x)) + 1.

  ld hl,MRBIG
  call MFRUN     ; VB = x - 1
  ld a,VB
  call MFTST
  dec a          ; positive?
  ret nz         ; not above 1
  ld hl,MRINT
  jp MFRUN       ; whole result

; s ^= s << B, or s >> B for MRSHR. A,
; B, DE and HL change.

MRSHL:
  call MRCOPY    ; MT = s

MRSL1:
  ld hl,MT       ; the copy
  or a           ; a 0 comes in
  rl (hl)
  inc hl         ; byte 1
  rl (hl)
  inc hl         ; byte 2
  rl (hl)
  inc hl         ; byte 3
  rl (hl)
  djnz MRSL1
  jr MRXOR       ; xor it in

MRSHR:
  call MRCOPY    ; MT = s

MRSR1:
  ld hl,MT+3     ; the copy, top
  or a           ; a 0 comes in
  rr (hl)
  dec hl         ; byte 2
  rr (hl)
  dec hl         ; byte 1
  rr (hl)
  dec hl         ; byte 0
  rr (hl)
  djnz MRSR1

MRXOR:
  ld hl,MT       ; the copy
  ld de,RT_CTX+24
  ld b,4         ; four bytes

MRX1:
  ld a,(de)      ; s ^= MT
  xor (hl)
  ld (de),a      ; new state
  inc hl
  inc de         ; next byte
  djnz MRX1
  ret

MRCOPY:
  push bc        ; shift count
  ld hl,RT_CTX+24
  ld de,MT
  ld bc,4        ; the state
  ldir
  pop bc
  ret

MRBIG:    DB    OMOV,VB,VX
          DB    OSUB,VB,KONE
          DB    $FF
MRINT:    DB    OMOV,VA,VX
          DB    OFLR,VA,0
          DB    OMUL,VR,VA
          DB    OFLR,VR,0
          DB    OADD,VR,KONE
          DB    $FF

; Eight work cells and the sole constant
; needed by the Level II range form.

MVBASE:   DS    32
          DB    $00,$00,$80,$3F
MT:       DS    4
MFDST:    DW    0
