; Isolated entry points over BASE's
; existing context and expression code.
; The harness supplies the bindings.

  ORG $0100
  DS $0200-$     ; clear of RT_CTX
%include "BOUND.INC"

; HL at the zero after the last token.
; With formatting in front, fall through
; to the next header. Otherwise find it
; by length from the current header.

tailEnd:
  ld hl,(CurLine)
  ld e,(hl)
  ld d,0
  ld a,e
  inc a          ; FF escapes a word
  jr nz,tailAdd
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  dec hl
tailAdd:
  add hl,de
  jp tailRow
tailRow:
  ld (CurLine),hl
  ld a,(hl)
  inc hl
  inc a
  jr z,tailLong
  dec a
  jp z,RT_EXIT
tailLab:
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld (RT_CTX),de
  ld a,(BrCount)
  dec a
  ld (BrCount),a
  call z,brCheck
  inc hl
tailStop:
  nop
tailLong:
  inc hl         ; past length word
  inc hl
  jr tailLab

; A separate exception list leaves
; the ordinary length and no tail.
listEnd:
  inc hl
  jp tailRow

frontEnd:
  inc hl
  jp frontRow
frontRow:
  ld (CurLine),hl
  ld a,(hl)
  inc hl
  inc a
  jr z,frontExt
  dec a
  jp z,RT_EXIT
frontLab:
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld (RT_CTX),de
  ld a,(BrCount)
  dec a
  ld (BrCount),a
  call z,brCheck
  inc hl
frontOut:
  nop
frontExt:
  inc hl         ; past length word
  inc hl
  ld e,(hl)      ; formatting length
  inc hl
  ld d,(hl)
  inc hl
  add hl,de      ; skip formatting
  jr frontLab

; HL at the operand, target in HL.
; Linking must succeed before entry.

marked:
  inc hl         ; explicit tag
direct:
  inc hl         ; permanent label
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret

; Same contract as iOpnd. HL advances,
; DE holds the word, carry on failure.
; Share the scalar and array bodies.

operand:
  ld a,(hl)
  cp 2
  jp z,iopVar
  cp 8
  jp z,wideInt
  cp 11
  jp z,byteInt
  cp 5
  scf
  ret nz
  call arrBody
  ret c
  ex de,hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl
  ret
wideInt:
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ret            ; CP cleared carry
byteInt:
  inc hl
  ld e,(hl)
  inc hl
  ld d,0
  ret

; Keep the scalar test local. Subtract
; the byte tag to get D and clear carry
; in the common small-literal case.

localInt:
  ld a,(hl)
  cp 2
  jr z,scalar
  cp 8
  jp z,wideInt
  sub 11
  jr nz,other
  inc hl
  ld e,(hl)
  inc hl
  ld d,a
  ret

other:
  cp 250         ; tag 5 minus 11
  scf
  ret nz
  inc hl
  ld c,(hl)      ; array slot
  inc hl
  ld a,(hl)
  cp '('
  scf
  ret nz
  inc hl
  push bc
  call iSum      ; one subscript
  pop bc
  ret c
  ld a,(hl)
  cp ')'
  scf
  ret nz
  inc hl
  push hl        ; token cursor
  ld a,c
  rst $18        ; array cell
  call AR_ONE    ; element pointer
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl
  or a           ; success
  ret

scalar:
%include "SCALAR.INC"
probeEnd:
