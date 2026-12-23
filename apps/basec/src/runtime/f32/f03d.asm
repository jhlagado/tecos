; Part of the private f32 core, not a
; public interface.

; Divide DEHL by DE'HL', both finite
; normals or zeros, rounding to nearest
; with ties to even. Restoring division
; of the mantissas forms 27 quotient
; bits, enough for 24, one to
; normalise and a guard, and any
; remainder becomes a sticky bit for
; FP_PACK. A zero
; dividend gives a signed zero. Returns
; DEHL. DE'HL' is preserved. AF, BC,
; BC' and IY change and FP_VAR is
; written. A zero divisor jumps to
; TRAP_DIV and overflow to TRAP_FOV.

FDIV:
  call FP_UNPK   ; for exponents, signs
  ld a,(iy+9)    ; XB 0: the divisor is
  or a           ; zero or subnormal
  jp z,TRAP_DIV  ; does not return
  ld a,(iy+10)   ; SR = SA xor SB
  xor (iy+11)
  ld (iy+12),a

; XR = XA - XB + 131, the 8-bit
; difference sign extended to 16 bits.
; The quotient's 27 bits are 26 to 0,
; with M / N = 1 at bit 26. FP_PACK
; counts places from bit 31, four
; higher, so the bias carries 4 more.

  ld a,(iy+8)
  sub (iy+9)     ; XA - XB
  ld l,a
  sbc a,a        ; $FF on a borrow
  ld h,a
  ld de,131      ; the bias, and 4 for
  add hl,de      ; the shorter quotient
  ld (iy+13),l   ; XR
  ld (iy+14),h

; The remainder, M to begin with, is in
; HL (high word) and HL' (low), and the
; divisor N in DE and DE'. The caller's
; DE'HL' is saved for the return.

  ld l,(iy+2)    ; M high word
  ld h,(iy+3)
  ld e,(iy+6)    ; N high word
  ld d,(iy+7)
  exx
  push de        ; the caller's DE'HL'
  push hl
  ld l,(iy+0)    ; M low word
  ld h,(iy+1)
  ld e,(iy+4)    ; N low word
  ld d,(iy+5)
  exx
  ld a,27        ; quotient bits 26..0
  or a           ; no borrow in

; Each step subtracts the divisor, and
; adds it back if that borrowed. The
; quotient bit is 1 when it did not.
; The bit enters the quotient at BC'
; bit 0, then the remainder doubles.

L3D00:
  exx            ; low words first
  sbc hl,de
  exx
  sbc hl,de      ; CF: a borrow
  jr nc,L3D01
  exx            ; restore, which
  add hl,de      ; carries out, so CF
  exx            ; stays set
  adc hl,de

L3D01:
  ccf            ; the quotient bit
  exx
  rl c           ; into the quotient
  rl b           ; B C B' C', which is
  exx            ; not cleared first
  rl c
  rl b
  exx
  add hl,hl      ; remainder * 2, below
  exx            ; 2^32 as it is below
  adc hl,hl      ; N, so CF ends clear
  dec a
  jr nz,L3D00

; A nonzero remainder is ORed into
; quotient bit 0 as the sticky bit.

  ld a,h
  or l
  exx            ; the low words
  or h
  or l           ; ZF: an exact quotient
  jr z,L3D02
  set 0,c        ; the sticky bit

L3D02:
  ld (iy+0),c    ; M = the quotient
  ld (iy+1),b
  pop hl         ; the caller's DE'HL'
  pop de
  exx
  ld (iy+2),c

; The quotient is bits 26 to 0. Bits
; 31 to 27 are what B held before the
; 27 shifts, so they are dropped.

  ld a,b
  and $07        ; drop the stale bits
  ld (iy+3),a
  call FP_PACK   ; CF on overflow
  ret nc
  jp TRAP_FOV    ; does not return
