; TC's key input, included by tc.asm:
; console bytes and escape sequences
; as one key code each.

; One key from the console. An escape
; sequence becomes one of the K codes,
; KNONE when unknown or modified.

getKey:
  call conIn
  cp ESC
  ret nz
  call escIn
  jr c,.esc      ; Escape alone
  ld hl,0
  ld (KeyNum),hl    ; and KeyMod
  cp '['
  jr z,.param
  cp 'O'
  jr nz,.none
  call escIn
  jr c,.none
  jr .final

.param:
  call escIn
  jr c,.none
  cp ';'
  jr z,.semi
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

; Shift, modifier 2, adds SHIFT to the
; code of a final letter: Up and Down
; become KSUP and KSDN, the rest keys
; TC ignores. Other modifiers and any
; modified ~ key are unknown.

.final:
  ld c,0
  ld b,a
  ld a,(KeyMod)
  or a
  jr z,.plain
  ld a,(KeyNum)
  cp 2
  jr nz,.none    ; later steps' keys
  ld a,b
  cp '~'
  jr z,.none     ; not its number
  ld c,SHIFT

.plain:
  ld a,b
  ld hl,FinTab
  ld b,6
  cp '~'
  jr nz,.look
  ld a,(KeyNum)
  ld hl,TilTab
  ld b,2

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
  add a,c        ; Shift's
  ret

.esc:
  ld a,ESC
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
