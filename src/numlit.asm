; The compiler's numeric literal bridge.
; NLPARSE runs the exact decimal kernel
; that VAL uses in a program, and NLFOV
; turns the kernel's overflow trap back
; into a status. The host supplies
; DWORK, the kernel's 400 bytes of work,
; and binds TRAP_FOV to NLFOV and
; TRAP_IQ to its own fault, as
; numbody.asm does in the compiler.

; Convert the literal at HL, B bytes
; long, if it starts with a digit or a
; point: a sign belongs to the
; expression. Spaces and TAB may join
; digits, and an exponent's sign may be
; a token. A 0, NC: NLVALUE is its f32.
; A 1, C: too large, NLVALUE unchanged.
; Both leave HL and B after it. A 2, C:
; not a literal, HL, B and NLVALUE
; unchanged. IX, IY and the alternates
; survive. Not reentrant. The source,
; NLSP to NLVALUE and DWORK must not
; overlap each other, code or the stack,
; or wrap.

NLPARSE:
  ld a,b         ; no bytes: none read
  or a
  jr z,NLNO
  ld a,(hl)
  cp '.'         ; a point may start it
  jr z,NLSTART
  cp '0'         ; digit required
  jr c,NLNO
  cp '9'+1
  jr nc,NLNO

; An overflow leaves the kernel's frame
; on the stack. NLFOV returns from here
; with this SP and IX.

NLSTART:
  ld (NLSP),sp   ; the caller's return
  ld (NLIX),ix   ; and its IX
  ld de,NLVALUE  ; the result's place
  ld c,3         ; token signs, TAB
  call F32DEC
  xor a          ; a value, NC
  ret

NLNO:
  ld a,2         ; not a literal
  scf
  ret

; The kernel's overflow trap, reached by
; a JP from TRAP_FOV with its frames
; still on the stack. Restore the SP
; and IX saved by NLPARSE, or by DATA's
; DTNUM, and return A 1 with carry to
; that caller, with HL and B after the
; literal: the scan ends before the
; rounding that overflows. NLVALUE is
; not written. No other trap may come
; here.

NLFOV:
  ld sp,(NLSP)   ; the caller's frame
  ld ix,(NLIX)
  ld hl,(DINPUT)
  ld a,(DREM)    ; its byte count
  ld b,a
  ld a,1         ; too large
  scf
  ret

NLSP:
  DW 0           ; the caller's SP
NLIX:
  DW 0           ; and IX
NLVALUE:
  DS 4           ; the f32 result
NLEND:
