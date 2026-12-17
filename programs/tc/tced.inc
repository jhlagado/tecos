; TCEDIT.OVL's viewer and quick editor
; on the 20 x 4 LCD, included after the
; entry file's ORG. TC loads it at its
; WsEnd and passes the text; the build
; assembles it at that address. The
; entry file ends the key table.
;
; The text is a gap buffer from Buf to
; Lim. The cursor is the gap, from Gap
; to Tail. Every line ends in Eol
; bytes, CR LF or LF, and the cursor
; never sits between a CR and its LF.
; Left is a multiple of 8, so tabs stop
; at the same cells on every row.

BDOS      EQU   $0005
TAB       EQU   9
LF        EQU   10
CR        EQU   13
ESC       EQU   27
SPACE     EQU   32
DEL       EQU   $7F

; Keys as key decodes them: an arrow
; is 80h + its final letter's offset
; from A, Shift adds 8.

KUP       EQU   $80
KDOWN     EQU   $81
KRIGHT    EQU   $82
KLEFT     EQU   $83
KEND      EQU   $85
KHOME     EQU   $87
KSUP      EQU   $88
KSDOWN    EQU   $89
KSRIGHT   EQU   $8A
KSLEFT    EQU   $8B
KPGUP     EQU   $90
KPGDN     EQU   $91
KNONE     EQU   $FF

Base:     DB    "TCE",OVVER
  DW 0           ; identity: the build
  DW Base        ; origin
  DW Size        ; length
  DW 0           ; checksum: the build

; A mode, HL text, BC length, DE
; capacity. A private stack, the LCD's
; cursor on, then the gap after the
; text and the cursor at its start.

entry:
  ld (Sp0),sp    ; TC's, for back
  ld sp,Stack
  push af
  ld a,$0E       ; underline cursor
  call lcdOut    ; keeps BC
  pop af
  ld (Len0),bc   ; for Same or Cancel
  cp OMMORE
  jr z,again     ; a save declined
  ld (Mode),a
  ld (Buf),hl
  ld (Top),hl    ; the first row
  push hl
  add hl,de
  ld (Lim),hl    ; the capacity's end
  ld (Tail),hl
  pop hl
  push hl
  add hl,bc
  ld (Gap),hl    ; the gap at the end
  pop hl
  xor a
  ld (Dirty),a
  ld (Vert),a
  ld (Left),a
  ld (Left+1),a  ; column 0 at the left
  call eolOf     ; the text's line end
  ld hl,HelpV
  ld a,(Mode)
  or a
  jr z,.help     ; viewing
  ld hl,HelpE

.help:
  ld (Msg),hl    ; the keys, once
  ld hl,(Buf)
  call goto      ; the text after it
  jr loop

; TC declined a save: HL and BC give
; the text as it was returned. Open the
; gap where the cursor was and say
; nothing is saved. Top is still good.

again:
  add hl,bc
  ld (Gap),hl    ; the gap at the end
  ld hl,(Lim)
  ld (Tail),hl
  ld hl,(Cur)
  ld de,(Buf)
  add hl,de      ; the cursor's place
  call goto
  ld hl,NotMsg
  ld (Msg),hl

; Show, take a key, act. A message
; covers the bottom row until the next
; key, which still acts.

loop:
  call fix       ; Top, Left, the row
  call show
  call key       ; A: the key
  ld hl,0
  ld (Msg),hl    ; no message
  call do
  jr loop

; Run key A's handler from KeyTab with
; A the key. Others are characters to
; insert, from space to 7Eh.

do:
  ld hl,KeyTab
  ld b,a         ; B: the key

.find:
  ld a,(hl)
  or a
  jr z,.char     ; not in the table
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE: its handler
  inc hl
  cp b
  jr nz,.find
  ex de,hl
  ld a,b
  jp (hl)        ; it returns to loop

.char:
  ld a,b
  cp SPACE
  ret c          ; another control
  cp DEL
  ret nc         ; or an unknown key

; Insert character A.

insert:
  push af
  ld c,1         ; one byte of room
  call room
  pop bc         ; B: the character
  ret c          ; refused
  ld a,b

put:
  ld hl,(Gap)
  ld (hl),a      ; before the cursor
  inc hl
  ld (Gap),hl

changed:
  ld a,1
  ld (Dirty),a   ; now ask to discard
  ret

; Enter splits the line with the text's
; own line end.

split:
  ld a,(Eol)
  ld c,a         ; room for the end
  call room
  ret c
  ld a,(Eol)
  dec a          ; NZ: CR LF
  ld a,CR
  call nz,put
  ld a,LF
  jr put

; Backspace joins at a line's start.

rubout:
  ld c,0         ; no room needed
  call room
  ret c          ; viewing
  call before    ; HL: where it starts
  ret z          ; at the start
  ld (Gap),hl    ; into the gap
  jr changed

; Ctrl-G deletes the character at the
; cursor and joins at a line's end.

delete:
  ld c,0
  call room
  ret c
  call after     ; HL: just past it
  ret z          ; at the end
  ld (Tail),hl   ; into the gap
  jr changed

; NC when edits may add C bytes. CY:
; refused with a message.

room:
  ld a,(Mode)
  or a
  ld hl,ViewMsg
  jr z,.no       ; viewing
  ld hl,(Tail)
  ld de,(Gap)
  or a
  sbc hl,de      ; the gap's size
  ld b,0
  sbc hl,bc      ; less what is needed
  ret nc
  ld hl,FullMsg

.no:
  ld (Msg),hl
  scf
  ret

; Ctrl-S asks TC to save a changed
; text. Unchanged, it returns.

save:
  ld a,(Mode)
  or a
  ld hl,ViewMsg
  jr z,.view
  ld a,(Dirty)
  or a
  ld a,OSEDIT
  jr nz,done     ; a save request
  xor a          ; OSSAME
  jr done

.view:
  ld (Msg),hl
  ret

; Escape returns, but asks before it
; discards changes. Only Y discards;
; any other key edits on, unused.

quit:
  ld a,(Dirty)
  or a
  jr z,done      ; OSSAME
  ld hl,AskMsg
  ld (Msg),hl
  call show
  call key
  ld hl,0
  ld (Msg),hl
  and $DF        ; upper case
  cp 'Y'
  ret nz
  ld a,OSCANC

; Close the gap and return status A:
; the length for a save request, else
; the length given.

done:
  push af
  ld hl,(Gap)
  ld de,(Buf)
  or a
  sbc hl,de
  ld (Cur),hl    ; for again
  ld hl,(Lim)
  call goto      ; the gap after all
  ld hl,(Gap)
  ld de,(Buf)
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; BC: the length
  pop af
  cp OSEDIT
  jr z,back
  ld bc,(Len0)

; Status A and length BC to TC with the
; cursor off and TC's stack.

back:
  push af
  ld a,$0C       ; no cursor
  call lcdOut
  pop af
  ld sp,(Sp0)
  ret

; Moves. Up and Down keep the column
; they started from in Want.

up:
  ld a,1
  ld (Vert),a    ; keep Want
  ld hl,(Gap)
  call lineSt    ; HL: this line
  ld de,(Buf)
  or a
  sbc hl,de
  ret z          ; the first line
  add hl,de
  dec hl         ; its LF
  call lineSt    ; the line before
  call toCol
  jr goto

down:
  ld a,1
  ld (Vert),a
  call nextLn    ; HL: the next line
  ret nz         ; this is the last
  call toCol
  jr goto

pgUp:
  ld b,4         ; four lines

.up:
  push bc
  call up
  pop bc
  djnz .up
  ret

pgDown:
  ld b,4

.down:
  push bc
  call down
  pop bc
  djnz .down
  ret

toHome:
  ld hl,(Gap)
  call lineSt
  jr goto

toEnd:
  call lineEnd
  jr goto

first:
  ld hl,(Buf)    ; Shift-Up
  jr goto

last:
  ld hl,(Lim)    ; Shift-Down
  jr goto

goLeft:
  call before
  ret z          ; at the start
  jr goto

goRight:
  call after
  ret z          ; at the end
  jr goto

; Shift with Left or Right moves 20
; characters, staying on the line.

fastL:
  ld hl,(Gap)
  call lineSt
  ex de,hl       ; DE: the line start
  ld hl,(Gap)
  ld bc,-20
  add hl,bc
  or a
  sbc hl,de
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
  or a
  sbc hl,de
  add hl,de      ; CY: before the end
  jr c,goto
  ex de,hl

; Move the gap to start at HL, which is
; before it or from its end to Lim. A
; move on copies Tail up to HL down to
; Gap; a move back copies HL up to Gap
; to just below Tail.

goto:
  ld de,(Gap)
  or a
  sbc hl,de
  ret z          ; there already
  jr c,.back
  add hl,de      ; HL again
  ld de,(Tail)
  or a
  sbc hl,de
  ld a,h
  or l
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
  or a
  sbc hl,de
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
; HL, which is at or before the gap.

lineSt:
  ld de,(Buf)
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; BC: bytes before
  add hl,de
  ld a,b
  or c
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
  ld de,(Tail)
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; BC: bytes after
  ex de,hl       ; HL: Tail
  ld a,b
  or c
  jr z,.none
  ld a,LF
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
  or a
  sbc hl,de      ; back over the end
  ret

; HL on from a line start to the column
; Want, or to the line's end.

toCol:
  ld de,0        ; DE: the column

.col:
  push hl
  ld bc,(Lim)
  or a
  sbc hl,bc
  pop hl
  ret z          ; the text's end
  ld a,(hl)
  cp CR
  ret z          ; the line's end
  cp LF
  ret z
  call adv       ; DE: the next column
  push hl
  ld hl,(Want)
  or a
  sbc hl,de
  pop hl
  ret c          ; this one holds Want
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
  ld de,(Buf)
  or a
  sbc hl,de
  ret z          ; at the start
  add hl,de
  dec hl
  ld a,(hl)
  cp LF
  ret nz         ; one byte
  ld a,(Eol)
  dec a
  jr nz,.cr
  inc a          ; NZ: a bare LF
  ret

.cr:
  dec hl         ; its CR too
  ret            ; NZ

; HL = just past the character at the
; cursor, a line end as one. Z: none.

after:
  ld hl,(Tail)
  ld de,(Lim)
  or a
  sbc hl,de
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
  ld de,(Buf)
  or a
  sbc hl,de
  jr c,.lf       ; the first byte
  add hl,de
  ld a,(hl)
  cp CR
  ret z

.lf:
  ld a,1
  ld (Eol),a
  ret

; Fit the view to the cursor: its line
; start, column and row. Left keeps
; the cursor in the 20 cells, Top
; within the four rows.

fix:
  ld hl,(Gap)
  call lineSt
  ld (Start),hl
  ld de,0        ; DE: the column

.col:
  push hl
  ld bc,(Gap)
  or a
  sbc hl,bc
  pop hl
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
  ld de,(Left)
  or a
  sbc hl,de      ; HL: its cell
  jr c,.left     ; before the cells
  ld a,h
  or a
  jr nz,.left
  ld a,l
  cp 20
  jr c,.rows     ; within them

; Out of view: Left 12 to 19 columns
; before the cursor, from 0.

.left:
  ld hl,(Col)
  ld de,-12
  add hl,de
  jr c,.on       ; column 12 or more
  ld hl,0

.on:
  ld a,l
  and $F8        ; a multiple of 8
  ld l,a
  ld (Left),hl

; Back up to three lines from the
; cursor's to find Top. Further than
; that puts the cursor on the last row.

.rows:
  ld hl,(Start)
  ld de,(Top)
  or a
  sbc hl,de
  add hl,de      ; CY: above Top
  jr nc,.find
  ld (Top),hl    ; the top row
  xor a
  jr .row

.find:
  ld b,0         ; B: rows above

.back:
  ld de,(Top)
  or a
  sbc hl,de
  add hl,de
  jr z,.found    ; HL is Top
  ld a,b
  cp 3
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

.row:
  ld (Row),a     ; the cursor's row
  ret

; Draw four rows from Top, a message
; over the last, then put the cursor.

show:
  ld hl,Rows
  ld b,80

.blank:
  ld (hl),SPACE
  inc hl
  djnz .blank
  ld hl,(Top)
  ld de,Rows
  ld b,4

.line:
  push bc
  push de
  call line      ; HL: the next line
  pop de
  pop bc
  jr c,.msg      ; the text ended
  ld a,e
  add a,20
  ld e,a
  jr nc,.d
  inc d          ; DE: the next row

.d:
  djnz .line

.msg:
  ld hl,(Msg)
  ld a,h
  or l
  jr z,.send     ; none
  ld de,Rows+60
  ld bc,20
  ldir           ; over the last row

.send:
  ld hl,Rows
  ld b,0         ; B: the row

.row:
  push bc
  ld c,TN_LCD
  call TEC_SVC   ; HL advances 20
  pop bc
  inc b
  ld a,b
  cp 4
  jr nz,.row
  ld a,(Row)
  ld hl,RowAt
  add a,l
  ld l,a
  jr nc,.h
  inc h          ; HL: its address

.h:
  ld a,(Left)
  ld b,a
  ld a,(Col)
  sub b          ; the cell, 0 to 19
  add a,(hl)     ; the cursor's place

; LCD command A, sent directly so the
; ROM's record of the modes stays.
; Keeps BC.

lcdOut:
  push bc
  ld b,a
  ld c,0         ; 256 polls at most

.wait:
  in a,(LCDCMD)
  rlca
  jr nc,.go      ; not busy
  dec c
  jr nz,.wait

.go:
  ld a,b
  out (LCDCMD),a
  pop bc
  ret

; The line from HL in the 20 cells at
; DE, from column Left. HL: the next
; line. CY: the text ended.

line:
  ld bc,(Left)
  xor a
  sub c
  ld c,a
  sbc a,a
  sub b
  ld b,a         ; BC: -Left, the cell

.byte:
  call skip
  scf
  ret z          ; the end
  ld a,(hl)
  inc hl
  cp LF
  ret z          ; NC
  cp CR
  jr z,.byte     ; its LF follows
  cp TAB
  jr nz,.draw
  push hl
  ld hl,(Left)
  add hl,bc      ; absolute column
  ld a,h
  pop hl
  cp TabPage
  jr c,.tab
  ld a,SPACE

.draw:
  call cell
  jr .byte

.tab:
  ld a,SPACE
  call cell
  ld a,c
  and 7          ; Left is a multiple
  jr nz,.tab     ; of 8: so is the stop
  jr .byte

; Character A in cell BC of the 20 at
; DE if BC is one of them. BC moves on.

cell:
  push hl
  ld h,a         ; H: the character
  ld a,b
  or a
  jr nz,.next    ; off either side
  ld a,c
  cp 20
  jr nc,.next
  push de
  add a,e
  ld e,a
  jr nc,.put
  inc d          ; DE: the cell

.put:
  ld a,h
  ld (de),a
  pop de

.next:
  inc bc
  pop hl
  ret

; At Gap, HL moves past the gap. Z: HL
; at the text's end.

skip:
  push de
  ld de,(Gap)
  or a
  sbc hl,de
  add hl,de
  jr nz,.end     ; not the gap
  ld hl,(Tail)

.end:
  ld de,(Lim)
  or a
  sbc hl,de
  add hl,de      ; Z from sbc: at Lim
  pop de
  ret

; One key: a character, or an escape
; sequence as a K code, KNONE when
; unknown, ESC when alone.

key:
  call conIn
  cp ESC
  ret nz         ; a character
  call more
  jr c,.esc      ; Escape alone
  ld bc,0        ; number, modifiers
  cp '['
  jr z,.par
  cp 'O'
  jr nz,.none
  call more      ; F1 to F4: unused

.none:
  ld a,KNONE
  ret

.esc:
  ld a,ESC
  ret

.par:
  call more
  jr c,.none
  cp ';'
  jr z,.mod
  cp '0'
  jr c,.fin
  cp '9'+1
  jr nc,.fin     ; a final byte
  sub '0'
  ld e,a
  ld a,b
  add a,a
  add a,a
  add a,b
  add a,a        ; times 10
  add a,e
  ld b,a         ; B: the number
  jr .par

.mod:
  inc c          ; C: a modifier
  ld b,0
  jr .par

.fin:
  cp '~'
  jr z,.tilde
  sub 'A'
  cp 8
  jr nc,.none    ; not A to H
  dec c
  jr nz,.plain   ; no modifier
  cp 4
  jr nc,.none
  add a,8        ; Shift with an arrow

.plain:
  add a,$80
  ret

.tilde:
  ld a,b
  sub 5
  cp 2
  jr nc,.none    ; not a page key
  add a,KPGUP
  ret

; Wait for a console byte.

conIn:
  ld e,$FF
  ld c,6
  call BDOS
  or a
  jr z,conIn
  ret

; The next byte of a sequence. CY when
; none comes within 256 polls. Keeps
; BC.

more:
  push bc
  ld b,0

.poll:
  push bc
  ld e,$FF
  ld c,6
  call BDOS
  pop bc
  or a
  jr nz,.got
  djnz .poll
  scf

.got:
  pop bc
  ret

; Messages, twenty cells each.

HelpV:    DB    "View: Esc returns   "
HelpE:    DB    "Edit: ^S saves, Esc "
ViewMsg:  DB    "View only           "
FullMsg:  DB    "Text full           "
AskMsg:   DB    "Discard edits? Y/N  "
NotMsg:   DB    "Not saved: no writes"
RowAt:    DB    $80,$C0,$94,$D4

; The workspace, zero in the image. The
; stack's deepest measured use is 16.

Mode:     DS    1
Dirty:    DS    1
Vert:     DS    1
Eol:      DS    1
Row:      DS    1
Sp0:      DS    2
Buf:      DS    2
Lim:      DS    2
Gap:      DS    2
Tail:     DS    2
Top:      DS    2
Left:     DS    2
Start:    DS    2
Col:      DS    2
Want:     DS    2
Cur:      DS    2
Len0:     DS    2
Msg:      DS    2
Rows:     DS    80
StkLo:    DS    32
Stack:

KeyTab:   DB    KUP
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
  DB KSUP
  DW first
  DB KSDOWN
  DW last
  DB KSLEFT
  DW fastL
  DB KSRIGHT
  DW fastR
  DB CR
  DW split
  DB TAB
  DW insert
  DB 8
  DW rubout
  DB DEL
  DW rubout
  DB 7
  DW delete
  DB 19
  DW save
  DB ESC
  DW quit
