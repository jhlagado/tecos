; CMDR's key input, included by cmdr.asm:
; console bytes and escape sequences
; as one key code each.

; One key from the console. An escape
; sequence becomes one of the K codes,
; KNONE for unsupported sequences.

getKey:
  call rest
  call conIn

; The key that byte A begins.

keySeq:
  cp ESC
  ret nz
  call escIn
  jr nc,.seq
  ld a,ESC       ; Escape alone
  ret

.seq:
  ld hl,0
  ld (KeyNum),hl    ; and KeyMod
  cp '['
  jr z,.param
  cp 'O'
  jr nz,.no
  call escIn
  jr c,.none
  sub 'P'        ; SS3 P through S
  cp 4
  jr nc,.ss3
  add a,KHELP    ; F1 through F4
  ret

; The arrows too, but not in the text,
; where the editor's cursor shows.

.ss3:
  add a,'P'
  ld b,a
  ld a,(CurOn)
  cp $0E
  ld a,b
  jr nz,.final

.no:
  jr .none

.param:
  call escIn
  jr c,.none
  cp ';'
  jr z,.semi
  cp '~'
  jr z,.fn       ; numbered keys
  cp '0'
  jr c,.final
  cp '9'+1
  jr nc,.final
  sub '0'
  ld c,a
  ld hl,KeyNum
  ld a,(hl)
  add a,a
  add a,a
  add a,(hl)
  add a,a        ; times 10
  add a,c
  ld (hl),a
  jr .param

.semi:
  ld (KeyMod),a  ; a modifier
  xor a
  ld (KeyNum),a  ; its number next
  jr .param

; CSI 15, 17 through 21, then ~.

.fn:
  ld hl,(KeyNum)    ; H: KeyMod
  ld a,h
  or a
  jr nz,.none
  ld a,l
  sub 15
  jr c,.none
  jr z,.fn5
  dec a          ; no key at 16
  jr z,.none
  cp 6
  jr nc,.none

.fn5:
  add a,KCOPY
  ret

; An arrow's final letter, A to D, is
; its code from KUP. CSI arrow
; modifiers: 2 adds SHIFT for range
; marking, 5 adds 4 for paging and
; ends.

.final:
  sub 'A'
  cp 4
  jr nc,.none
  ld b,a
  ld c,KUP
  ld hl,(KeyNum)
  ld a,h
  or a
  jr z,.arrow
  ld a,l
  ld c,KSUP
  cp 2
  jr z,.arrow
  ld c,KPGUP
  cp 5
  jr z,.arrow

.none:
  ld a,KNONE
  ret

.arrow:
  ld a,b
  add a,c
  ret

; For the key in A: its bit 0 in Mode,
; which is view or edit, and copy or
; move. A and Keys from the matrix's
; modifier row: bit 0 Shift, bit 1
; Ctrl. Z: neither. Keeps IX.

modOn:
  and 1
  ld (Mode),a
  ld hl,Keys
  ld c,TN_KEYS
  call svcIX

; The modifiers so read.

mods:
  ld a,(Keys)
  and 3
  ret

; A letter in A in upper case.

upper:
  cp 'a'
  ret c
  cp 'z'+1
  ret nc
  and $5F
  ret

; Wait for a console byte.

conIn:
  call poll
  jr z,conIn
  ret

; A console byte, or Z for none yet.

poll:
  ld e,$FF
  ld c,6
  call dosCall
  or a
  ret

; A sequence's next byte. Carry when
; none comes within 256 polls.

escIn:
  ld b,0

.poll:
  push bc
  call poll
  pop bc
  ret nz
  djnz .poll
  scf
  ret
