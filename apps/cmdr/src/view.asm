; Fit the view to the cursor: its line
; start, column and row. Left keeps
; the cursor in the EdCols cells, Top
; within the EdRows rows.

fix:
  call gapSt
  ld (EdStart),hl
  ld de,0        ; DE: the column

.col:
  ld bc,(Gap)
  or a
  sbc hl,bc
  add hl,bc
  jr z,.at       ; at the cursor
  ld a,(hl)
  call adv
  inc hl
  jr .col

.at:
  ld (Col),de
  ld a,(Vert)
  or a
  jr nz,.keep    ; a move up or down
  ld (Want),de

.keep:
  xor a
  ld (Vert),a
  ex de,hl
  ld de,(EdLeft)
  rst subDE      ; HL: its cell
  jr c,.left     ; before the cells
  ld a,h
  or a
  jr nz,.left
  ld a,l
  ld hl,EdCols
  cp (hl)
  jr c,.rows     ; within them

; Out of view: Left EdStep to 7 more
; columns before the cursor, from 0.

.left:
  ld hl,(Col)
  ld de,(EdStep)
  add hl,de
  jr c,.on       ; that many or more
  ld hl,0

.on:
  ld a,l
  and $F8        ; a multiple of 8
  ld l,a
  ld (EdLeft),hl

; Back from the cursor's line to find
; Top. Further than row Deep, the last
; but after a page, puts the cursor
; there.

.rows:
  ld hl,(EdStart)
  ld b,0         ; B: rows above

.back:
  ld de,(Top)
  rst subDE
  add hl,de
  jr c,.top      ; above Top
  jr z,.found    ; HL is Top
  ld a,(Deep)
  cp b
  jr z,.top
  inc b
  push bc
  dec hl         ; its LF
  call lineSt    ; the line before
  pop bc
  jr .back

.top:
  ld (Top),hl

.found:
  ld a,b
  ld (Row),a     ; the cursor's row
  ld a,(EdRows)
  dec a
  ld (Deep),a
  ret

; Draw the rows from Top, each built in
; Scr and sent before the next, with a
; message in row MsgRow. That is the
; text's last of four rows, or a row of
; its own. Then put the cursor.

show:
  call leaveBox
  ld hl,(Top)    ; HL: the line, below
  ld b,0         ; 0100h after the last

.row:
  push bc        ; B: the row
  call clrScr
  pop bc
  push bc
  ld a,(MsgRow)
  cp b
  jr nz,.text
  ld de,(Msg)
  ld a,d
  or e
  jr z,.none
  ex de,hl
  ld de,Scr
  call text
  jr .send

.none:
  ld a,(EdRows)
  cp b
  jr z,.send     ; its own row, blank

.text:
  ld a,h
  or a
  jr z,.send     ; past the text
  push hl
  call line      ; HL: the next line
  ex (sp),hl     ; this one
  push af
  call selMark
  pop af
  pop hl
  jr nc,.send
  ld h,0         ; the text ended

.send:
  pop bc
  push bc
  push hl
  call edSend
  pop hl
  pop bc
  inc b
  ld a,(MsgRow)
  cp b
  jr nc,.row
  ld a,(Col)
  ld hl,EdLeft
  sub (hl)
  ld e,a         ; the cell
  ld a,(Row)
  jp curAt

; The line from HL to Scr, from column
; EdLeft for EdCols cells. HL: the next
; line. CY: the text ended. Scr holds
; spaces, so a tab only moves on. One
; can pass the row's end by 7 cells.

line:
  ld de,(EdLeft)
  call toCol     ; its first character
  ld de,Scr      ; DE: the cell

.run:
  call toStop    ; BC: bytes in a run
  scf
  ret z          ; the end
  ld a,(EdCols)
  add a,LOW(Scr)
  sub e
  dec a          ; cells left, less one
  cp 80
  jr nc,.rest    ; none
  inc a
  inc b
  dec b
  jr nz,.cells
  cp c
  jr nc,.byte    ; the run fits

.cells:
  ld b,0
  ld c,a

.byte:
  ld a,(hl)
  cp SPACE
  jr c,.ctl
  ldi
  jp pe,.byte    ; BC is not 0
  jr .run

.ctl:
  inc hl
  cp LF
  ret z          ; NC
  cp CR
  jr z,.run      ; its LF follows
  push hl
  ld hl,(EdLeft)
  add hl,de
  ld bc,Scr
  or a
  sbc hl,bc      ; the tab's column
  ld a,h
  pop hl
  cp TabPage
  jr c,.tab
  inc de         ; one space
  jr .run

.tab:
  inc de
  ld a,e
  sub LOW(Scr)
  and 7          ; Left is a multiple
  jr nz,.tab     ; of 8: so is the stop
  jr .run

; Past the rest of the line.

.rest:
  ld a,LF
  cpir
  ret z          ; NC
  call toStop
  jr nz,.rest
  scf
  ret

; At Gap, HL moves past the gap. BC:
; the bytes from HL to the gap or the
; text's end. Z: HL at the end. Keeps
; DE.

toStop:
  push de
  ld de,(Gap)
  rst subDE
  add hl,de      ; Z kept
  jr c,.to       ; before the gap
  jr nz,.past
  ld hl,(Tail)

.past:
  ld de,(Lim)

.to:
  push hl
  ex de,hl
  rst subDE
  ld b,h
  ld c,l
  pop hl
  pop de
  ret

; One key as getKey has it, with the
; editor's own wait. The function keys
; but F1 do nothing here.

key:
  call edConIn
  jp keySeq

; Wait for a console byte.

edConIn:
  call poll
  jr z,edConIn
  ret

; Messages of up to twenty cells, each
; ending as a Help row does.

HelpV:    DB    "Esc Back     F1 Hel"
  DB 'p'+80h
HelpE:    DB    "Esc Exit     F1 Hel"
  DB 'p'+80h
ViewMsg:  DB    "View onl",'y'+80h
FullMsg:  DB    "Text ful",'l'+80h
EdAsk:    DB    "Save changes? Y/"
  DB 'N'+80h
NotMsg:   DB    "Not saved: text kep"
  DB 't'+80h
SaveMsg:  DB    "Save",'d'+80h
SameMsg:  DB    "Unchange",'d'+80h

EdKeys:   DB    KUP
  DW up
  DB KDOWN
  DW down
  DB KLEFT
  DW goLeft
  DB KRIGHT
  DW goRight
  DB KPGUP
  DW pgUp
  DB KPGDN
  DW pgDown
  DB KHOME
  DW toHome
  DB KEND
  DW toEnd
  DB KLEFT+SHIFT
  DW fastL
  DB KRIGHT+SHIFT
  DW fastR
  DB CR
  DW split
  DB TAB
  DW insert
  DB 8
  DW rubout
  DB DELCH
  DW rubout
  DB KSUP
  DW selUp
  DB KSDN
  DW selDown
  DB 3           ; Ctrl-C, X, V and Y
  DW clipOut
  DB 24
  DW clipCut
  DB 22
  DW clipIn
  DB 25
  DW delSpan
  DB 6           ; Ctrl-F
  DW findKey
  DB 18          ; Ctrl-R
  DW replKey
  DB 19          ; Ctrl-S
  DW save
  DB ESC
  DW quit
  DB 0           ; every other key
  DW edChar
