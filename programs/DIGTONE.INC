; Six-digit scan and speaker tone. Keep serial TX idle on port 01h.
DGT_PORT EQU $01
DGT_SEG EQU $02
DGT_IDLE EQU $40

; HL points to six segment bytes, leftmost first. Advances HL by six.
DigScan:
  ld c,$20       ; bit 5 is the leftmost
                 ; digit

HWSDL:
  ld a,(hl)

; Update segments with all digits off,
; then enable only the current digit.

  out (DGT_SEG),a
  ld a,c
  or DGT_IDLE
  out (DGT_PORT),a
  ld b,0

HWSDD:
  djnz HWSDD
  ld a,DGT_IDLE
  out (DGT_PORT),a
  inc hl
  srl c
  jr nz,HWSDL
  xor a
  ret

; B = pitch delay, DE = number of half cycles.
PlayTone:
  ld a,d
  or e
  ret z          ; A=0, no carry
  ld a,DGT_IDLE

HWSTL:
  xor $80
  out (DGT_PORT),a
  ld c,b

HWSTD:
  dec c
  jr nz,HWSTD
  dec de
  ld c,a
  ld a,d
  or e
  ld a,c
  jr nz,HWSTL
  ld a,DGT_IDLE
  out (DGT_PORT),a
  xor a
  ret

