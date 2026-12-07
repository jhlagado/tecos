; ---- The line editor

; EDIT: edit the line in the BDOS 10
; style buffer at DE: capacity, count,
; text. The cursor is where the line
; starts; any text in the buffer is
; shown from there and the cursor goes
; to its end. Left and Right move it,
; typing inserts and BS or DEL takes the
; byte before it. Enter returns A=CR and
; ^C A=3, the cursor at the line's end;
; Up returns C1h and Down C2h, the line
; cleared and the cursor at its start.
; The cursor moves by BS, which crosses
; back to the row above, so a line may
; wrap. SHELL's record, version 1, gives
; this entry as its table's first word.
; Changes AF, BC, DE and HL.

; Up or Down: the line cleared from the
; screen, the cursor at its start.

EDVERT:
  pop de         ; out of the loop
  push af
  ld b,(hl)
  ld a,8
  call EDREP     ; to the start
  call EDLEN
  ld b,a
  push bc
  ld a,' '
  call EDREP     ; cleared
  pop bc
  ld a,8
  call EDREP     ; back
  pop af
  ret

; Enter or ^C: the cursor to the end.

EDEND:
  pop de         ; out of the loop
  push af
  ld a,(hl)
  call EDTOEND
  pop af
  ret

EDIT:
  ld (EDB),de
  xor a          ; from its start
  call EDTOEND

; Each key's work returns to EDLOOP.

EDLOOP:
  ld hl,EDLOOP
  push hl
  call EDKEY
  ld hl,EDC
  cp CR
  jr z,EDEND
  cp 3
  jr z,EDEND
  cp 8
  jr z,EDBS
  cp $7F
  jr z,EDBS
  cp $C3         ; Right: ESC [ C
  jr z,EDRGHT
  cp $C4         ; Left: ESC [ D
  jr z,EDLEFT
  cp $C1         ; Up
  jr z,EDVERT
  cp $C2         ; Down
  jr z,EDVERT
  cp ' '
  ret c          ; another control
  cp $7F
  ret nc

; A printable key, put in at the cursor
; if the line has room, the bytes from
; there on carried up one.

EDINS:
  ld d,a
  call EDLEN
  dec hl
  cp (hl)
  ret z          ; full
  inc hl
  inc (hl)
  ld hl,EDC
  sub (hl)
  inc a
  ld b,a         ; to the old end
  ld a,(hl)
  inc (hl)
  push af
  call EDPTR
  ld a,d

.up:
  ld c,(hl)
  ld (hl),a
  ld a,c
  inc hl
  djnz .up
  pop af

; Draw the text from A to its end and
; a space, then back to the cursor.

EDTAIL:
  ld d,a
  call EDLEN
  sub d
  ld b,a
  ld a,d
  call EDPTR
  inc b

.text:
  dec b
  jr z,.pad
  ld a,(hl)
  call EDOUT
  inc hl
  jr .text

.pad:
  ld a,' '
  call EDOUT
  call EDLEN
  ld hl,EDC
  sub (hl)
  inc a
  ld b,a
  ld a,8         ; back by BS

; A to the console B times; B may be 0.

EDREP:
  inc b

.rep:
  dec b
  ret z
  call EDOUT
  jr .rep

; Left, as BS: NC and one back, or C at
; the start.

EDLEFT:
  ld a,(hl)
  sub 1
  ret c
  ld (hl),a
  ld a,8

; A to the console. Keeps AF, BC, HL.

EDOUT:
  push af
  ld e,a
  call PUTC
  pop af
  ret

EDRGHT:
  call EDLEN
  ld hl,EDC
  cp (hl)
  ret z          ; at the end
  ld a,(hl)
  inc (hl)
  jr EDTAIL      ; over the byte

; BS or DEL: the byte before the cursor
; taken, the rest moved down and drawn.

EDBS:
  call EDLEFT
  ret c
  call EDLEN
  dec (hl)       ; one fewer
  ld hl,EDC
  sub (hl)       ; the bytes from it on
  ld b,a
  ld a,(hl)
  push af
  call EDPTR

.down:
  inc hl
  ld a,(hl)
  dec hl
  ld (hl),a
  inc hl
  djnz .down
  pop af
  jr EDTAIL

; Draw from A to the end, the cursor
; going to the end.

EDTOEND:
  push af
  call EDLEN
  ld (EDC),a
  pop af
  jr EDTAIL

; A = the line's count, HL at it.

EDLEN:
  ld hl,(EDB)
  inc hl
  ld a,(hl)
  ret

; HL = the text's byte A. Changes F.

EDPTR:
  ld hl,(EDB)
  inc hl
  inc hl
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; The next key. A terminal key's escape
; sequence gives its final byte with bit
; 7 set: the arrows C1h to C4h.

EDKEY:
  call EDGET
  cp $1B
  ret nz
  call EDGET     ; [ or O

.fin:
  call EDGET
  cp $40
  jr c,.fin      ; digits and ;
  or $80
  ret

; A key, waiting for it, not echoed.

EDGET:
  ld e,$FF
  ld c,6
  call BDOS
  or a
  jr z,EDGET
  ret
