; A page is the rows of text. But for
; four rows, where the view only follows
; the cursor, the cursor keeps its row
; while the text fills the rows below.

pgUp:
  ld hl,up
  jr pgGo

goHL:
  jp (hl)

pgDown:
  ld hl,down

pgGo:
  ld a,(EdRows)
  ld b,a

.n:
  push bc
  push hl
  call goHL
  pop hl
  pop bc
  djnz .n
  ld a,(EdRows)
  cp 4
  ret z

; For fix, the cursor's row: (Row), or
; as far below it as leaves no row
; empty under the text's end.

reTop:
  ld hl,(Buf)
  ld (Top),hl
  ld a,(EdRows)
  dec a
  push af
  call nextLn
  pop de         ; D: the last row

.low:
  jr nz,.set     ; no line after
  ld a,(Row)
  cp d
  jr z,.set
  dec d          ; one line under it
  ld a,b
  or c
  jr z,.set      ; that one is empty
  ld a,LF
  cpir           ; the next, as nextLn
  jr .low

.set:
  ld a,d
  ld (Deep),a
  ret

; Moves. Up and Down keep the column
; they started from in Want.

up:
  ld a,1
  ld (Vert),a    ; keep Want
  call gapSt     ; HL: this line
  call subBuf
  ret z          ; the first line
  add hl,de
  dec hl         ; its LF
  call lineSt    ; the line before

colGo:
  ld de,(Want)
  call toCol
  jr goto

down:
  ld a,1
  ld (Vert),a
  call nextLn    ; HL: the next line
  ret nz         ; this is the last
  jr colGo

; Ctrl-Left and Ctrl-Right go to the
; line's ends, and from there to the
; text's.

toHome:
  call gapSt
  call subGap
  add hl,de
  jr nz,goto     ; the line's start
  ld hl,(Buf)
  jr goto

toEnd:
  call lineEnd
  call subTail
  add hl,de
  jr nz,goto     ; the line's end
  ld hl,(Lim)
  jr goto

goLeft:
  call before
  ret z          ; at the start
  jr goto

goRight:
  call edAfter
  ret z          ; at the end
  jr goto

; Shift with Left or Right moves 20
; characters, staying on the line.

fastL:
  call gapSt
  ex de,hl       ; DE: the line start
  ld hl,(Gap)
  ld bc,-20
  add hl,bc
  rst subDE
  add hl,de      ; CY: before the line
  jr nc,goto
  ex de,hl
  jr goto

fastR:
  call lineEnd
  ex de,hl       ; DE: the line end
  ld hl,(Tail)
  ld bc,20
  add hl,bc
  rst subDE
  add hl,de      ; CY: before the end
  jr c,goto
  ex de,hl
  jr goto

; The gap back to the cursor in Cur.

toCur:
  ld hl,(Cur)
  ld de,(Buf)
  add hl,de

; Move the gap to start at HL, which is
; before it or from its end to Lim. A
; move on copies Tail up to HL down to
; Gap; a move back copies HL up to Gap
; to just below Tail.

goto:
  call subGap
  ret z          ; there already
  jr c,.back
  add hl,de      ; HL again
  call subTail
  ret z          ; HL is Tail
  ld b,h
  ld c,l         ; BC: bytes to move
  ld hl,(Tail)
  ld de,(Gap)
  ldir
  ld (Gap),de
  ld (Tail),hl   ; HL as given
  ret

.back:
  add hl,de      ; HL again
  push hl
  ex de,hl
  rst subDE
  ld b,h
  ld c,l         ; BC: bytes to move
  ld hl,(Gap)
  dec hl
  ld de,(Tail)
  dec de
  lddr           ; from the top down
  inc de
  ld (Tail),de
  pop hl
  ld (Gap),hl
  ret

; HL = the start of the line holding
; the cursor or, from lineSt, HL, which
; is at or before the gap.

gapSt:
  ld hl,(Gap)

lineSt:
  call subBuf
  ld b,h
  ld c,l         ; BC: bytes before
  add hl,de      ; Z kept
  ret z          ; the first byte
  dec hl
  ld a,LF
  cpdr           ; back to an LF
  inc hl
  ret nz         ; none: HL = Buf
  inc hl         ; past the LF
  ret

; HL just past the LF that ends the
; cursor's line. NZ: none, HL at Lim.

nextLn:
  ld hl,(Lim)
  call subTail
  ld b,h
  ld c,l         ; BC: bytes after
  ex de,hl       ; HL: Tail
  ld a,LF
  jr z,.none     ; Z from subTail
  cpir           ; Z: found
  ret

.none:
  inc a          ; NZ
  ret

; HL = the end of the cursor's line:
; its line end or Lim.

lineEnd:
  call nextLn
  ret nz         ; at Lim
  ld a,(Eol)
  ld e,a
  ld d,0
  rst subDE      ; back over the end
  ret

; HL less the gap's start, left in DE.

subGap:
  ld de,(Gap)
  rst subDE
  ret

; HL on from a line start to column DE,
; or to the line's end.

toCol:
  ld (Goal),de
  ld de,0        ; DE: the column

.col:
  ld bc,(Lim)
  or a
  sbc hl,bc
  add hl,bc
  ret z          ; the text's end
  ld a,(hl)
  cp CR
  ret z          ; the line's end
  cp LF
  ret z
  call adv       ; DE: the next column
  push hl
  ld hl,(Goal)
  rst subDE
  pop hl
  ret c          ; this one holds it
  inc hl
  jr .col

; DE the column after a character A at
; column DE. Expand tabs every 8
; cells up to column 4000h, then
; use one space. Text starts above
; 4000h, so even a full buffer with
; this extra width fits in 16 bits.

TabPage   EQU   $40

adv:
  cp TAB
  jr nz,.one
  ld a,d
  cp TabPage
  jr nc,.one
  ld a,e
  or 7           ; the stop's last
  ld e,a

.one:
  inc de
  ret

; HL = the character before the cursor,
; a line end as one. Z: none.

before:
  ld hl,(Gap)
  call subBuf
  ret z          ; at the start
  add hl,de
  dec hl
  ld a,(hl)
  cp LF
  ret nz         ; one byte
  ld a,(Eol)
  dec a
  jr z,.lf
  dec hl         ; its CR too

.lf:
  inc a          ; NZ
  ret

; HL = just past the character at the
; cursor, a line end as one. Z: none.

edAfter:
  ld hl,(Tail)
  ld de,(Lim)
  rst subDE
  ret z          ; at the end
  add hl,de
  ld a,(hl)
  inc hl
  cp CR
  jr nz,.nz
  inc hl         ; and its LF

.nz:
  or a           ; NZ: text has no 0
  ret

; Eol from the first line end: CR LF
; unless it is a bare LF. Text with no
; line end takes CR LF.

eolOf:
  ld a,2
  ld (Eol),a
  ld hl,(Buf)
  ld bc,(Len0)
  ld a,b
  or c
  ret z          ; empty
  ld a,LF
  cpir
  ret nz         ; no line end
  dec hl
  dec hl         ; before the LF
  call subBuf
  jr c,.lf       ; the first byte
  add hl,de
  ld a,(hl)
  cp CR
  ret z

.lf:
  ld a,1
  ld (Eol),a
  ret
