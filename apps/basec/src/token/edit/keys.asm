edEsc:
  xor a
  ld (KeyArg),a
  call edMore
  cp '['
  jr z,edCSI
  cp 'O'
  jp nz,pEscape
  call edMore    ; SS3 arrows only
  jr edFinal
edCSI:
  call edMore
  cp '@'
  jr nc,edFinal
  cp '1'
  jr z,edMod
  cp '2'
  jr z,edFn9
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
  cp '5'
  jr z,edFn5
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

; F9 is CSI 20~, F5 is CSI 15~.
; Dispatch through the control table
; so both commit the draft row first.

edFn9:
  call edMore
  cp '0'
  jr nz,edIgnore
  ld c,2         ; Ctrl-B
  jr edFnEnd

edFn5:
  ld c,18        ; Ctrl-R

edFnEnd:
  push bc
  call edMore
  pop bc
  cp '~'
  jr nz,edIgnore
  ld a,c
  jp pKey
