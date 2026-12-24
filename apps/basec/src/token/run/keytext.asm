; The number of the key that the string
; at DE names. DE is a descriptor.
; Compiled programs use this file too,
; in KEYRT.ASM.

  ld a,(de)
  or a
  jr z,khBad     ; empty
  call ywText
  ld a,(hl)
  call upper
  sub '@'        ; 2 has its key
  jr z,khBad
  add a,2        ; > gives 0, ? gives 1
  cp 2
  jr nc,khPlain
  sub 16         ; as . and /
khPlain:
  add a,'>'-29
  cp 15
  jr nc,khCode
  cp 3           ; a space
  ld a,13
  jr z,khCode
khBad:
  jp QHOOK
