; C = FF if the key of number A is down,
; else 0.
; Compiled programs use this file too,
; in KEYRT.ASM.

khCode:
  cp 64
  jr nc,khBad
  ld c,$FE       ; row 0, active low
khRow:
  sub 8
  jr c,khRead
  rlc c
  jr khRow
khRead:
  add a,9        ; the bit, from 1
  ld b,a
  ld a,c
  in a,($FE)
  cpl
khBit:
  rrca
  djnz khBit
  sbc a,a        ; FF if down
  ld c,a
