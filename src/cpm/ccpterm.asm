; The CCP's terminal work: the pager for
; TYPE and DIR. Names follow
; Origo MD-16. Included by rom.asm.

; ---- The pager

; Put E through the pager, keeping the
; row and column as the screen does: LF,
; CR, BS and tab move the column, other
; controls take none, and a byte past
; the width wraps first. One row short
; of 24 rows on serial it waits at
; [more]. On a screen a page is all its
; rows, and it waits before the LF or
; wrap that would take the first away,
; with a block on the bottom-right cell
; for [more] (lcd.asm's LCPAUS).
; TN_PAGE gives it to the shell. Carry:
; the listing stopped. Changes AF, DE,
; HL, and BC at a pause.

pgPut:
  ld a,e         ; the byte
  cp LF
  jr z,.lf       ; out, then counted
  cp CR
  jr z,.cr       ; column 0
  cp 8
  jr z,.bs       ; a column back
  cp TAB
  jr z,.tab      ; to the next eighth
  cp SPACE
  jr c,.out      ; a control: no column
  ld a,(VWID)    ; the screen's width
  or a           ; 0 on serial
  jr nz,.wide
  ld a,80        ; serial: 80 columns

.wide:
  ld hl,PgCol
  sub (hl)       ; Z: the row is full
  ld a,(hl)      ; the column
  jr nz,.next    ; room on the row
  push de        ; the byte across
  call pgNewLn   ; wrap to a new row
  pop de
  ret c          ; stopped: not shown
  xor a          ; at column 0

.next:
  inc a          ; one column on

.set:
  ld (PgCol),a   ; the new column

.out:
  call PUTCHAR   ; E to the screen
  or a           ; NC: go on
  ret

.cr:
  xor a          ; back to column 0
  jr .set

.bs:
  ld a,(PgCol)
  or a           ; at column 0
  jr z,.out      ; it stays there
  dec a          ; else one back
  jr .set

.tab:
  ld a,(PgCol)
  or 7           ; the eighth's end
  inc a          ; and the next start
  jr .set

.lf:
  call pgRows    ; a screen's: the row
  jr c,.lcd      ; counted first
  call PUTCHAR   ; LF first, then
  jr pgNewLn     ; count the row

.lcd:
  call pgNewLn   ; a pause, then
  ret c          ; stopped: no LF
  ld e,LF
  jr .out

; A new row: one more counted, and with
; the page full, [more] and a key, read
; with no echo. ^C stops and drops the
; rest of the line (CHPOS bit 1); Esc
; or Q stops; any other key starts a
; new page. Carry: stopped.

pgNewLn:
  call pgRows    ; A: the page's rows
  ld hl,PgLine
  inc (hl)       ; one more row out
  cp (hl)
  jr z,.more     ; the page is full
  jr nc,.room    ; room on the page

.more:
  ld de,MoreMsg  ; [more] at the foot,
  ld a,$0D       ; or a screen's block
  call LCPAUS

.wait:
  ld e,$FF       ; BDOS 6: a key, not
  ld c,6         ; echoed, or 0
  call BDOS
  or a
  jr z,.wait     ; none yet
  push af        ; the key, kept
  ld de,UnMore   ; [more] erased, or
  ld a,$0C       ; the block taken off
  call LCPAUS
  pop af
  and $DF        ; q as Q
  cp 3           ; ^C
  jr z,.drop
  cp $1B         ; Esc
  jr z,.stop
  cp 'Q'
  jr z,.stop
  xor a          ; any other key:
  ld (PgLine),a  ; a new page

.room:
  xor a          ; column 0, NC
  ld (PgCol),a
  ret

.drop:
  ld hl,CHPOS    ; the line's rest is
  set 1,(hl)     ; dropped, for a shell

.stop:
  scf            ; the listing stops
  ret

; A: the rows a page holds. Carry on a
; screen, whose page is all its rows,
; the pause shown in its bottom-right
; cell; serial's is 23, one short of 24
; for [more]. Changes AF.

pgRows:
  ld a,(VHGT)    ; the screen's rows
  or a
  scf
  ret nz         ; a screen: carry
  ld a,23        ; serial
  or a           ; NC
  ret
