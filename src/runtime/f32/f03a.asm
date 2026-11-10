; Part of the private f32 core, not a
; public interface.

; Add DE'HL' to DEHL, both finite
; normals or zeros, rounding to nearest
; with ties to even. The larger
; magnitude unpacks as M, the smaller
; as N is aligned to it, and the two
; are added, or subtracted when the
; signs differ. The sum takes the
; larger's sign, but an exact
; cancellation gives +0. Returns DEHL.
; DE'HL' is preserved. AF, BC, BC' and
; IY change and FP_VAR is written.
; Overflow jumps to TRAP_FOV.

FADD:

; Compare the magnitudes as integers,
; sign bits masked off: finite f32 bit
; patterns order as their magnitudes
; do. C and C' take the masked top
; bytes.

  ld a,d         ; left top byte
  and $7F        ; without its sign
  ld c,a
  exx
  ld a,d         ; right top byte
  and $7F        ; without its sign
  ld c,a
  exx
  ld a,l         ; left - right, from
  exx            ; the low byte up
  sub l
  exx
  ld a,h
  exx
  sbc a,h        ; byte 1
  exx
  ld a,e
  exx
  sbc a,e        ; byte 2
  exx
  ld a,c         ; the masked top bytes,
  exx            ; ending in the right's
  sbc a,c        ; set, CF: left smaller
  jr nc,L3A00

; The right operand is the larger and
; is in the main set, so it unpacks as
; M.

  call FP_UNPK   ; M = right, N = left
  exx            ; left back in DEHL
  jr L3A01

L3A00:
  exx            ; left back in DEHL
  call FP_UNPK   ; M = left, N = right

L3A01:

; C = XA, the larger exponent, and
; B = XB. An operand 26 or more binades
; below the other is under a quarter of
; its last place, and under half the
; last place below a power of two, so
; it cannot move the rounded result.

  ld bc,(FP_VAR+8)
  ld a,c
  sub b          ; the alignment shift
  cp 26          ; too small to count?
  jr nc,L3A02
  ld l,c         ; XR = XA as a 16-bit
  ld h,0         ; exponent
  ld (FP_VAR+13),hl
  or a           ; ZF: equal exponents

; Unless the exponents are equal, align
; N to M, keeping lost bits as sticky.
; Then C = SA, the larger's sign, which
; the result takes as SR, and B = SB.

  call nz,FP_SHR
  ld bc,(FP_VAR+10)
  ld a,c         ; SR = SA
  ld (FP_VAR+12),a
  xor b          ; S: unlike signs

; HL and DE take the low words of M and
; N. M and N are below 2^31, so their
; sum fits in 32 bits.

  ld hl,(FP_VAR)
  ld de,(FP_VAR+4)
  jp m,L3A03     ; unlike: subtract
  add hl,de      ; M + N, low words
  ld (FP_VAR),hl
  ld hl,(FP_VAR+2)
  ld de,(FP_VAR+6)
  adc hl,de      ; then the high words
  jr L3A04

; M is not below N, so the difference is
; never negative.

L3A03:
  sbc hl,de      ; M - N, CF 0 from xor
  ld (FP_VAR),hl
  ld b,h         ; BC keeps the low
  ld c,l         ; word for a 0 test
  ld hl,(FP_VAR+2)
  ld de,(FP_VAR+6)
  sbc hl,de      ; the high words
  jr nz,L3A04
  ld a,b
  or c           ; all 32 bits zero?
  jr nz,L3A04

; An exact cancellation is +0 whatever
; the signs. A is 0 here.

  ld (FP_VAR+12),a

L3A04:

; Store the high word, then round and
; pack.

  ld (FP_VAR+2),hl
  call FP_PACK   ; CF on overflow
  ret nc
  jp TRAP_FOV    ; does not return

; The smaller is negligible: return the
; larger as it stands. The left is the
; larger when its exponent is XA.

L3A02:
  ld a,e         ; the left's exponent,
  rla            ; formed as FP_UNPK
  ld a,d         ; does
  rla
  cp c           ; is it XA?
  ret z          ; the left, in DEHL
  exx            ; the right, from the
  push de        ; alternate set by the
  push hl        ; stack
  exx
  pop hl
  pop de
  ret            ; the right, in DEHL
