; Integer helpers: the conversions'
; selection, \ and MOD on the slot path,
; and the readers of numeric literals
; and whole numbers.

; The ILLEGAL QUANTITY hook and the
; integer routines come with the
; conversions, which are selected with
; the floor and the slots as every
; program has them. A, B and C change.

intHooks:
  ld a,64+8+4
  jp xpSelect

; \ and MOD: LD HL,left, LD DE,right
; and LD A,n, n 0 for \ and 1 for MOD,
; then CALL F32IDM and JP C to the
; DIVISION BY ZERO hook, which an
; integer division brings in.

xpRidm:
  ld a,64+8+4    ; conversions, floor
  call xpSelect
  ld a,1         ; and the hooks
  ld (MODIDIV),a
  ld hl,(NOUTI16)
  ld de,I6_IDM
  add hl,de      ; F32IDM, relocated
  ld (XPHELP),hl
  ld a,(XPGOP)
  cp $DD         ; MOD?
  ld a,0         ; \ is 0
  jr nz,xpRidmOp
  inc a          ; MOD is 1

xpRidmOp:
  ld (XPHSEL),a  ; its selector
  call xpPair    ; left and right
  call xpRCall   ; LD A,n: CALL it
  ld a,$DA       ; JP C,hook
  ld de,(NOUTDIV)
  call emitW
  jp xpSetOk     ; free the right slot

; Read a numeric literal at HL as
; nlParse does, with B the bytes left,
; for the expression parser. D0h before
; it marks a negative &H constant: its
; sign belongs to the value, not to an
; operator, so it is flipped here and
; precedence cannot move it. A, HL, B
; and NlValue are nlParse's results.
; Main registers change.

nlMark:
  ld c,0         ; no mark
  cp $D0         ; a negative constant?
  jr nz,nlMLit
  inc hl         ; past the mark
  dec b
  ld c,$80       ; the sign to flip

nlMLit:
  ld a,c
  push af        ; the sign
  call nlParse   ; a numeric literal?
  pop de         ; D = the sign
  push af        ; its status
  ld a,(NlValue+3)
  xor d          ; flipped if marked
  ld (NlValue+3),a
  pop af
  ret

; Read a whole number at HL, with a
; minus token before it or not.
; Returns carry clear, DE the number as
; a word, B 1 when it is negative and 0
; when not, and HL after it. Returns
; carry set when there is no digit,
; when a positive number passes 65535
; or a negative one -32768, with HL
; undefined. AF, BC, DE and HL change.

intNum:
  ld a,(hl)
  cp $AB         ; a minus token?
  jr z,intNeg
  cp $D0         ; or a negative &H?
  jr z,intNeg
  call intDigS   ; DE = the number
  ld b,0         ; not negative
  ret

intNeg:
  inc hl         ; past the minus
  call intDigS   ; DE = its size
  ret c
  ld a,d
  cp $80         ; up to 32768?
  jr c,intNegOk
  scf
  ret nz         ; 32769 or more
  ld a,e
  or a           ; exactly 32768?
  scf
  ret nz

intNegOk:
  xor a
  sub e          ; DE = the number
  ld e,a
  sbc a,a
  sub d
  ld d,a
  ld b,1         ; negative
  or a           ; carry clear
  ret

; Read the digits at HL as a number.
; Returns carry clear, DE the number
; and HL after the digits, or carry set
; when there is no digit or the number
; passes 65535, with HL undefined. AF,
; BC, DE and HL change.

intDigS:
  ld a,(hl)      ; the first byte
  sub '0'
  cp 10          ; a digit first?
  ccf
  ret c          ; no: carry set
  ld b,h
  ld c,l         ; BC reads the digits
  ld hl,0        ; the number so far

intDig:
  ld a,(bc)
  sub '0'
  cp 10          ; a digit?
  jr nc,intDone
  ld d,h
  ld e,l
  add hl,hl      ; times 2
  ret c          ; past 65535
  add hl,hl      ; times 4
  ret c
  add hl,de      ; times 5
  ret c
  add hl,hl      ; times 10
  ret c
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ret c
  inc bc         ; past the digit
  jr intDig

intDone:
  ex de,hl       ; DE = the number
  ld h,b
  ld l,c         ; HL = after them
  or a           ; carry clear
  ret
