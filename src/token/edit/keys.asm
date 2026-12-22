edMore:
  ld b,0
edPoll:
  push bc
  call rawPoll
  pop bc
  or a
  ret nz
  djnz edPoll
  dec a
  ret

edEsc:
  call edMore
  cp '['
  jr z,edCSI
  cp 'O'
  jp nz,pEscape
edCSI:
  xor a
  ld (KeyArg),a
  call edMore
  cp '@'
  jr nc,edFinal
  cp '1'
  jr z,edMod
  ld (KeyArg),a
  call edMore
  cp '~'
  jr nz,edIgnore
  ld a,(KeyArg)
  cp '5'
  jp z,edPgUp
  cp '6'
  jp z,edPgDn
  jp pEscape

; A modifier must be exactly 1;2 or
; 1;5. Drain unknown sequences through
; their final byte without editing.
edMod:
  call edMore
  cp ';'
  jr nz,edIgnore
  call edMore
  cp '2'
  jr z,edModOk
  cp '5'
  jr nz,edIgnore
edModOk:
  sub '0'
  ld (KeyArg),a
  call edMore
edFinal:
  cp 'A'
  jr c,edIgnore
  ld (NavKey),a
  jp edArrow
edIgnore:
  cp '@'
  jp nc,pEscape
  call edMore
  jr edIgnore
