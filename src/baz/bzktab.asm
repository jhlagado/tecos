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


; Note the tail needed for keyword A:
; SQR, LOG, EXP, COS, SIN, TAN and ATN,
; BAh to C1h but for RND, or one listed
; in TAILTOK. Only F changes.

TKMATH:
  push hl
  push bc
  ld hl,TAILTOK
  ld b,TAILTKN   ; the list's tokens

TKMLOOP:
  cp (hl)        ; this one?
  jr z,TKMUSE
  inc hl
  djnz TKMLOOP
  cp $BA         ; below SQR?
  jr c,TKMDONE
  cp $C2         ; above ATN?
  jr nc,TKMDONE
  cp $BB         ; RND is its own
  jr z,TKMDONE

TKMUSE:
  push af        ; the token kept
  ld a,1         ; the tail needed
  ld (TAILUSED),a
  pop af         ; the token again

TKMDONE:
  pop bc         ; theirs back
  pop hl
  ret

; The tail's other keywords: PEEK, POKE,
; OUT, WAIT, INP, FRE, POS, ERR, ERL,
; RESUME, DEF, FN and SWAP.

TAILTOK:  DB    $C2,$97,$CF,$92,$CE
          DB    $B8,$B9,$D3,$D4,$D5
          DB    $96,$A5,$DF
TAILTKN   EQU   $-TAILTOK

KTMASK:   DB    1,2,4,8,16,32,64,128
KTAB      EQU   VSTK
