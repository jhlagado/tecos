; Command arguments: addresses as a
; symbol, Owner.private, $hex or
; decimal, plus or minus one constant;
; and the commas between arguments.

;@ROUTINE OUT A,HL
; The next argument's first character,
; after spaces, at HL; inPtr stays.
;
; Look.

argPeek:
  ld hl,(inPtr)  ; The line.
  jr skipSp      ; Past spaces.

;@ROUTINE OUT A,ZERO
; Skip spaces and one comma at inPtr.
; Zero set when no argument follows.
;
; Move to the next argument.

argNext:
  call argPeek   ; Past spaces.
  cp ','         ; A comma?
  jr nz,.at      ; No.
  inc hl         ; Skip it.
  call skipSp    ; And spaces.

; Here the argument starts.

.at:
  ld (inPtr),hl  ; Keep the place.
  or a           ; Zero at the end of
                 ; the line.
  ret            ; Return.

;@ROUTINE OUT HL,CARRY
; Read an address at inPtr: a term, then
; + or - and a number. Carry if there is
; none or it cannot be read; the
; command fails.
;
; An address.

getAddr:
  call argNext   ; Any?
  scf            ; None: fail.
  ret z          ; Return.
  call getTerm   ; The first term.
  ret c          ; Not readable.

; An addend?

.more:
  push hl        ; Keep the value.
  ld hl,(inPtr)  ; What follows.
  ld a,(hl)      ; One character.
  cp '+'         ; Plus?
  jr z,.add      ; Yes.
  cp '-'         ; Minus?
  jr z,.add      ; Yes.
  pop hl         ; No addend.
  or a           ; Success.
  ret            ; Return.

; Read the number.

.add:
  inc hl         ; Past the sign.
  ld (inPtr),hl  ; Keep the place.
  push af        ; Keep the sign.
  call getNum    ; The number.
  pop bc         ; The sign in B.
  pop de         ; The value.
  ret c          ; Unreadable.
  ld a,b         ; Minus?
  cp '-'         ; Test.
  jr nz,.plus    ; Plus.
  ex de,hl       ; Value minus number:
  or a           ; clear carry,
  sbc hl,de      ; subtract.
  jr .more       ; Another?

; Value plus number.

.plus:
  add hl,de      ; Add.
  jr .more       ; Another?

;@ROUTINE OUT HL,CARRY
; A term: a number, or a symbol's value.
;
; A term.

getTerm:
  ld hl,(inPtr)  ; Its first character.
  ld a,(hl)      ; Look at it.
  cp '$'         ; Hex?
  jr z,getNum    ; A number.
  cp '0'         ; A digit?
  jr c,.name     ; No.
  cp '9'+1       ; Still a digit?
  jr c,getNum    ; A number.

; A symbol: up to a character that
; cannot be in a name.

.name:
  ld de,(inPtr)  ; Its start.
  ld b,0         ; Its length.

; One character.

.scan:
  ld a,(hl)      ; Look.
  call isName    ; Part of a name, or a
                 ; period?
  jr c,.end      ; No.
  inc hl         ; Yes.
  inc b          ; Count it.
  jr .scan       ; More.

; Look it up.

.end:
  ld (inPtr),hl  ; Past the name.
  ld a,b         ; Empty?
  or a           ; Test.
  scf            ; Fail if so.
  ret z          ; Return.
  ex de,hl       ; HL is the name, B its
                 ; length.
  jp symByNm     ; Its value in HL,
                 ; carry if unknown.

;@ROUTINE IN A OUT CARRY
; Carry when A cannot be part of a name:
; letters, digits, _ and . are.
;
; A name character?

isName:
  cp '.'         ; A period.
  ret z          ; Yes.
  cp '_'         ; An underscore.
  ret z          ; Yes.
  cp '0'         ; Below the digits?
  ret c          ; Not a name character.
  cp '9'+1       ; A digit?
  ccf            ; Carry clear for a
                 ; digit.
  ret nc         ; Yes.
  cp 'A'         ; Below the letters?
  ret c          ; Not one.
  cp 'Z'+1       ; A letter?
  ccf            ; Carry clear for a
                 ; letter.
  ret            ; Return.

;@ROUTINE OUT HL,CARRY
; A number at inPtr: $ and hex digits,
; or decimal digits.
;
; A number.

getNum:
  ld de,(inPtr)  ; The text.
  ld hl,0        ; The value.
  ld a,(de)      ; The first character.
  cp '$'         ; Hex?
  ld c,10        ; Decimal unless so.
  jr nz,.first   ; Decimal.
  ld c,16        ; Hex.
  inc de         ; Past the $.

; At least one digit.

.first:
  ld a,(de)      ; It.
  call .digit    ; Its value.
  ret c          ; None.

; Accumulate.

.loop:
  push de        ; Keep the place.
  ld e,a         ; The digit.
  ld d,0         ; As a word.
  push de        ; Keep it.
  ld d,h         ; HL times C:
  ld e,l         ; keep HL,
  ld b,c         ; count C,
  ld hl,0        ; from zero.

; Add HL once per count.

.mul:
  add hl,de      ; Add.
  djnz .mul      ; C times.
  pop de         ; The digit.
  add hl,de      ; Added.
  pop de         ; The place.
  inc de         ; The next character.
  ld a,(de)      ; It.
  call .digit    ; A digit?
  jr nc,.loop    ; Yes: more.
  ld (inPtr),de  ; Past the number.
  or a           ; Success.
  ret            ; Return.

; A digit's value in the base C, carry
; if not one.

.digit:
  sub '0'        ; From 0.
  ret c          ; Below.
  cp 10          ; A decimal digit?
  jr c,.inBase   ; Yes.
  sub 7          ; Letters from 10.
  cp 10          ; Between 9 and A?
  ret c          ; Not a digit.

; Within the base?

.inBase:
  cp c           ; Below it?
  ccf            ; Carry when not.
  ret            ; Return.
