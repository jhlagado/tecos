; Compiler-private numeric literal
; bridge. Uses the same exact decimal
; kernel as generated runtime callers.

; HL=counted source, B=bytes0..255.
; Accept only initial digit or dot;
; unary signs belong to expressions.
; A0/CF0: NLVALUE holds f32, HL/B tail.
; A1/CF1: deferred overflow, HL/B tail,
; NLVALUE unchanged. A2/CF1: not a
; literal, cursor/count/value unchanged.
; Nonreentrant. TAB/token exponent uses
; decimal mode3. Preserve ix/iy/alts;
; main registers/flags scratch. Owned
; source, bridge8state and DWORK400
; exclude code/live stack/each other.
; Spans nonwrap, below memory ceiling.

NLPARSE:
  ld a,b         ; empty span never read
  or a
  jr z,NLNO
  ld a,(hl)      ; expression entry test
  cp '.'
  jr z,NLSTART
  cp '0'         ; digit required
  jr c,NLNO
  cp '9'+1
  jr nc,NLNO

NLSTART:

; checkpoint before decimal CALL

  ld (NLSP),sp

; decimal may leave its ix frame live

  ld (NLIX),ix
  ld de,NLVALUE  ; compiler-owned result
  ld c,3         ; token signs/TAB
  call F32DEC    ; shared exact kernel
  xor a          ; literal success0/CF0
  ret

NLNO:
  ld a,2         ; no literal consumed
  scf
  ret

; Compiler-only nonreturning F32DEC
; overflow hook. Lexing is complete;
; DINPUT/DREM still hold its exact tail.
; Discard only frames below saved SP,
; restore ix and return status1 to the
; original NLPARSE caller. No numeric
; result writes or diagnostic here.
; Other core traps must not use this.

NLFOV:
  ld sp,(NLSP)   ; original caller frame
  ld ix,(NLIX)   ; public index contract

; first unconsumed byte

  ld hl,(DINPUT)
  ld a,(DREM)    ; remaining count
  ld b,a
  ld a,1         ; defer overflow thunk
                 ; required if executed
  scf
  ret

NLSP:
  DW 0
NLIX:
  DW 0
NLVALUE:
  DS 4
NLEND:
