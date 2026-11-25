; Two of the tokenizer's helpers. KTAB
; is the table of the first two
; letters that may begin a keyword: a
; bit for each pair, four bytes a first
; letter, filled by BZKINIT and read by
; KWMAY. It lies in the evaluation
; slots, unused until the program runs.

; KTAB's byte and bit for first letter C
; and second B, 0 to 26: HL at the byte,
; A the bit's mask. Four bytes a letter.
; AF, DE and HL change.

KTBIT:
  ld a,b         ; the second
  rrca           ; the second over 8
  rrca
  rrca
  and 3          ; its byte, 0 to 3
  ld l,a         ; kept
  ld a,c         ; the first
  add a,a        ; four for a letter
  add a,a
  add a,l        ; plus the second's
  ld l,a
  ld h,0         ; HL = its offset
  ld de,KTAB     ; the table
  add hl,de      ; the byte
  ld a,b
  and 7          ; the bit
  ld e,a
  ld d,0         ; DE = the bit
  push hl
  ld hl,KTMASK   ; the masks
  add hl,de      ; its mask
  ld a,(hl)      ; A = the mask
  pop hl         ; the byte again
  ret


; SQR, LOG, EXP, COS, SIN, TAN and ATN,
; BAh to C1h but for RND, need the maths
; module: note it. Only F changes.

TKMATH:
  cp $BA         ; below SQR?
  ret c
  cp $C2         ; above ATN?
  ret nc
  cp $BB         ; RND is its own
  ret z
  push af
  ld a,1
  ld (MFUSED),a  ; needed
  pop af
  ret

KTMASK:   DB    1,2,4,8,16,32,64,128
KTAB      EQU   VSTK
