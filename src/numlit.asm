; The compiler's numeric literal bridge.
; nlParse runs the exact decimal kernel
; that VAL uses in a program, and nlFov
; turns the kernel's overflow trap back
; into a status. The host supplies
; DWORK, the kernel's 400 bytes of work,
; and binds trap_Fov to nlFov and
; trap_Iq to its own fault, as
; numbody.asm does in the compiler.

; Convert the literal at HL, B bytes
; long, if it starts with a digit or a
; point: a sign belongs to the
; expression. Spaces and TAB may join
; digits, and an exponent's sign may be
; a token. A 0, NC: NlValue is its f32.
; A 1, C: too large, NlValue unchanged.
; Both leave HL and B after it. A 2, C:
; not a literal, HL, B and NlValue
; unchanged. IX, IY and the alternates
; survive. Not reentrant. The source,
; NlSp to NlValue and DWORK must not
; overlap each other, code or the stack,
; or wrap.

nlParse:
  ld a,b         ; no bytes: none read
  or a
  jr z,nlNo
  ld a,(hl)
  cp '.'         ; a point may start it
  jr z,nlStart
  cp '0'         ; digit required
  jr c,nlNo
  cp '9'+1
  jr nc,nlNo

; An overflow leaves the kernel's frame
; on the stack. nlFov returns from here
; with this SP and IX.

nlStart:
  ld (NlSp),sp   ; the caller's return
  ld (NlIx),ix   ; and its IX
  ld de,NlValue  ; the result's place
  ld c,3         ; token signs, TAB
  call F32DEC
  xor a          ; a value, NC
  ret

nlNo:
  ld a,2         ; not a literal
  scf
  ret

; The kernel's overflow trap, reached by
; a JP from trap_Fov with its frames
; still on the stack. Restore the SP
; and IX saved by nlParse, or by DATA's
; dtNum, and return A 1 with carry to
; that caller, with HL and B after the
; literal: the scan ends before the
; rounding that overflows. NlValue is
; not written. No other trap may come
; here.

nlFov:
  ld sp,(NlSp)   ; the caller's frame
  ld ix,(NlIx)
  ld hl,(DINPUT)
  ld a,(DREM)    ; its byte count
  ld b,a
  ld a,1         ; too large
  scf
  ret

NlSp:
  DW 0           ; the caller's SP
NlIx:
  DW 0           ; and IX
NlValue:
  DS 4           ; the f32 result
NlEnd:
