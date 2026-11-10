; Part of the private f32 core, not a
; public interface.

; Convert the f32 DEHL to a signed
; 32-bit DEHL, truncating toward zero,
; so it is not BASIC's floor. The range
; is -2^31 to 2^31 - 1, and anything
; outside it jumps to TRAP_NAR, which
; does not return. AF and BC change. No
; scratch is used.

F2I:
  ld c,d         ; the sign, kept
  call FP_MAG    ; the magnitude, CF
  jr c,L4100     ; at 2^32 or more
  bit 7,c
  jr z,L4101     ; positive

; Negative: the magnitude may reach
; 2^31, which negates to itself. Any
; other result with bit 31 clear is out
; of range unless it is zero.

  call NEG32
  bit 7,d        ; -1 down to -2^31
  ret nz
  ld a,d
  or e
  or h
  or l           ; -0 and -0.5 give 0
  ret z
  jr L4100       ; below -2^31

L4101:
  bit 7,d        ; 2^31 or more is out
  ret z          ; of range

L4100:
  jp TRAP_NAR    ; does not return
