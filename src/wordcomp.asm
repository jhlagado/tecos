; Integer values in compiled
; expressions. A slot of type 2 holds a
; number that the words module keeps as
; a word while it can: whole numbers
; and integer variables are read as
; words, and the operators that keep
; words call WD_OP, which works in
; words when both are words and the
; result fits, else the f32 way. Its
; tag at run time says which it holds.
; Anything that wants an f32 has the
; slot made one through WD_F32 first,
; so the f32 code never meets a word.
; The results are BAZ's and the f32
; ones.

; DE = the f32 in NlValue as a word,
; when it is a whole number from 0 to
; 32767; else carry. Its exponent must
; be 127 to 141, and the bits shifted
; out to leave the whole part zero.
; Main registers change.

nlWord:
  ld hl,(NlValue)
  ld a,(NlValue+2)
  ld c,a
  ld a,(NlValue+3)
  ld b,a         ; B C H L, high first
  or c
  or h
  or l           ; zero?
  ld d,a
  ld e,a         ; DE = 0
  ret z          ; carry clear
  bit 7,b        ; negative?
  scf
  ret nz
  ld a,c
  rla            ; exponent bit 0
  ld a,b
  rla            ; the exponent
  cp 127         ; below 1?
  ret c
  cp 142         ; 32768 or more?
  ccf
  ret c
  ld d,a
  ld a,150       ; the shift: 9 to 23
  sub d
  ld b,a
  ld a,c
  or $80         ; the hidden bit
  ld e,a         ; E H L, the bits

nlWLoop:
  srl e
  rr h
  rr l           ; one bit out
  ret c          ; a fraction
  djnz nlWLoop
  ex de,hl       ; DE = the word
  or a           ; carry clear
  ret

; xpReduce's unary operator on a word,
; with XPGOP the operator: minus is
; CALL WD_NEG and NOT CALL WD_NOT, in
; place, the type kept. A function has
; its operand made an f32 and goes on
; as a number.
