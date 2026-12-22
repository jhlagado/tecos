; TC's key input, included by tc.asm:
; console bytes and escape sequences
; as one key code each.

; One key from the console. An escape
; sequence becomes one of the K codes,
; KNONE for unsupported sequences.

getKey:
  call conIn
  cp ESC
  ret nz
  call escIn
  jp c,.esc      ; Escape alone
  ld hl,0
  ld (KeyNum),hl    ; and KeyMod
  cp '['
  jr z,.param
  cp 'O'
  jr nz,.none
  call escIn
  jr c,.none
  sub 'P'        ; SS3 P through S
  cp 4
  jr nc,.ss3
  add a,KHELP    ; F1 through F4
  ret

.ss3:
  add a,'P'      ; also accept arrows
  jr .final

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
  ld a,(KeyNum)
  ld b,a
  add a,a
  add a,a
  add a,b
  add a,a        ; times 10
  add a,c
  ld (KeyNum),a
  jr .param

.semi:
  ld (KeyMod),a  ; a modifier
  xor a
  ld (KeyNum),a  ; its number next
  jr .param

; CSI 15, 17 through 21, then ~.

.fn:
  ld a,(KeyMod)
  or a
  jr nz,.none
  ld a,(KeyNum)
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

; CSI arrow modifiers: 2 adds SHIFT
; for range marking, 5 adds 4 for
; paging and ends. Plain arrows use
; the code in FinTab.

.final:
  ld c,0
  ld b,a
  ld a,(KeyMod)
  or a
  jr z,.arrow
  ld a,(KeyNum)
  ld c,SHIFT
  cp 2
  jr z,.arrow
  ld c,4
  cp 5
  jr nz,.none

.arrow:
  ld a,b
  ld hl,FinTab
  ld b,4

.look:
  cp (hl)
  inc hl
  jr z,.hit
  inc hl
  djnz .look

.none:
  ld a,KNONE
  ret

.hit:
  ld a,(hl)
  add a,c        ; modifier offset
  ret

.esc:
  ld a,ESC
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
  push ix
  call TEC_SVC
  pop ix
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
  ld e,$FF
  ld c,6
  call dosCall
  or a
  jr z,conIn
  ret

; A sequence's next byte. Carry when
; none comes within 256 polls.

escIn:
  ld b,0

.poll:
  push bc
  ld e,$FF
  ld c,6
  call dosCall
  pop bc
  or a
  ret nz
  djnz .poll
  scf
  ret
