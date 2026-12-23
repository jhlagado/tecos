; TC's viewer and quick editor,
; included by tc.asm. It ends the key
; table. F3 views the current file's
; text and F4 also edits it and asks TC
; to save.
;
; Entry: A mode, HL text, BC length,
; DE capacity; text ends at (0006h).
; The text is the file's up to its
; first 1Ah: printable bytes and tabs
; in lines that all end in CR LF or
; all in LF. OMMORE and OMWROTE resume
; with the text, length and capacity
; after a failed or successful save.
; Return: A status, BC the length,
; SP as it came. OSEDIT saves and
; leaves, OSKEEP saves and resumes.
; OSSAME and OSCANC return the length
; given. IX may change.
;
; The text is a gap buffer from Buf to
; Lim. The cursor is the gap, from Gap
; to Tail. Every line ends in Eol
; bytes, CR LF or LF, and the cursor
; never sits between a CR and its LF.
; EdLeft is a multiple of 8, so tabs
; stop at the same cells on every row.

OMVIEW    EQU   0
OMEDIT    EQU   1
OMMORE    EQU   2
OMWROTE   EQU   3
OSSAME    EQU   0
OSCANC    EQU   1
OSEDIT    EQU   2
OSKEEP    EQU   3

DELCH     EQU   $7F

; A mode, HL text, BC length, DE
; capacity. A private stack, the LCD's
; cursor on, then the gap after the
; text and the cursor at its start.

; Bytes zeroed, as far as RepStr's
; length.

EDZERO    EQU   28

edEntry:
  ld (Sp0),sp    ; TC's, for back
  ld sp,Stack
  push af
  call curShow    ; keeps BC
  pop af
  ld (Len0),bc   ; for Same or Cancel
  cp OMMORE
  jr nc,again    ; resume after save
  ld (EdMode),a
  ld (Buf),hl
  ld (Top),hl    ; the first row
  push hl
  add hl,de
  ld (Lim),hl    ; the capacity's end
  ld (Tail),hl
  pop hl
  add hl,bc
  ld (Gap),hl    ; the gap at the end
  ld hl,Dirty    ; to RepStr's length
  ld b,EDZERO
  call zero
  call eolOf     ; the text's line end
  call edSize
  ld hl,HelpV
  ld a,(EdMode)
  or a
  jr z,.help     ; viewing
  ld hl,HelpE

.help:
  ld (Msg),hl    ; the keys, once
  ld hl,(Buf)
  call goto      ; the text after it
  jr loop

; The text's columns and rows, the row
; of its messages and the step sideways.
; The viewer takes all of
; the GLCD and the VDP, with messages on
; the bottom row. The LCD and the editor
; have 4 rows of 20, with a message over
; the last.

edSize:
  ld hl,4*256+20
  ld de,-12
  ld c,3
  ld a,(EdMode)
  or a
  jr nz,.set     ; editing
  rst isTerm
  jr z,.set
  ld hl,(Size)
  dec h
  ld c,h
  ld a,20
  sub l
  ld e,a         ; -12, -20 or -60
  inc a
  jr nz,.set
  ld e,$FC       ; -4: 21 columns

.set:
  ld (EdCols),hl ; and EdRows
  ld (EdStep),de
  ld a,c
  ld (MsgRow),a
  ret

; Resume from the returned text, HL
; and BC, with the cursor and top row
; restored. Only success clears Dirty.

again:
  push af
  add hl,bc
  ld (Gap),hl    ; the gap at the end
  ld hl,(Lim)
  ld (Tail),hl
  call toCur
  ld hl,NotMsg
  pop af
  cp OMWROTE
  jr nz,.msg
  xor a
  ld (Dirty),a
  ld hl,SaveMsg

.msg:
  ld (Msg),hl

; Show, take a key, act. A message
; shows until the next key, which still
; acts.

loop:
  call fix       ; Top, EdLeft, row
  call show
  call key       ; A: the key
  cp KHELP
  jr nz,.act
  call edHelp
  jr loop        ; keep the text view

.act:
  ld hl,0
  ld (Msg),hl    ; no message
  call do
  jr loop

; Hide the text cursor while reading
; help and turn it on for the redraw.
; The viewer gets the read-only keys.
; Help is over the right panel.

edHelp:
  call curHide
  ld ix,Pan1
  ld hl,HelpView
  ld a,(EdMode)
  or a
  jr z,.view
  ld hl,HelpEd

.view:
  call help
  call act
  call clear
  jp curShow

; Run key A's handler from EdKeys with
; A the key. Others are characters to
; insert, from space to 7Eh.

do:
  ld b,a         ; B: the key
  ld hl,SelOn
  ld a,(hl)
  ld (hl),0      ; dropped unless the
  inc hl         ; key keeps it
  ld (hl),a      ; SelWas
  ld hl,EdKeys
  ld a,b
  jp keyIn       ; returns to loop

; A key not in the table.

edChar:
  cp SPACE
  ret c          ; another control
  cp DELCH
  ret nc         ; or an unknown key

; Insert character A.

insert:
  ld b,a
  ld a,(SelWas)
  or a
  ld a,b
  jp nz,typeOver ; over the lines
  push af
  ld c,1         ; one byte of room
  call edRoom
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
  call edRoom
  ret c
  ld a,(Eol)
  dec a          ; NZ: CR LF
  ld a,CR
  call nz,put
  ld a,LF
  jr put

; Backspace joins at a line's start.

rubout:
  ld a,(SelWas)
  or a
  jp nz,delSpan  ; the selected lines
  call mayCut
  ret c          ; viewing
  call before    ; HL: where it starts
  ret z          ; at the start
  ld (Gap),hl    ; into the gap
  jr changed

; NC when edits may add C bytes, or
; none for mayCut. CY: refused with a
; message.

mayCut:
  ld c,0

edRoom:
  ld a,(EdMode)
  or a
  ld hl,ViewMsg
  jr z,msgNo     ; viewing
  ld hl,(Tail)
  call subGap    ; the gap's size
  ld b,0
  sbc hl,bc      ; less what is needed
  ret nc
  ld hl,FullMsg

; Message HL. CY.

msgNo:
  ld (Msg),hl
  scf
  ret

; Ctrl-S saves and resumes at the
; same cursor, with its selection.

save:
  call mayCut
  ret c          ; viewing
  call findBack  ; the selection
  ld a,(Dirty)
  or a
  ld a,OSKEEP
  jr nz,edDone
  ld hl,SameMsg
  jp setMsg

; Escape clears an active selection
; first. A second Escape can leave.

quit:
  ld a,(SelWas)
  or a
  ret nz         ; the selection only

; Unchanged text returns immediately.
; Y saves, N leaves without saving
; and Escape resumes editing.

askSave:
  ld a,(Dirty)
  or a
  jr z,edDone    ; OSSAME
  ld hl,EdAsk
  ld (Msg),hl
  call show

.key:
  call key
  ld hl,0        ; no message
  cp ESC
  jp z,msgBack   ; undo Ctrl-S's drop
  and $DF        ; upper case
  ld b,OSEDIT
  cp 'Y'
  jr z,.out
  dec b          ; OSCANC
  cp 'N'
  jr nz,.key     ; require an answer

.out:
  ld a,b

; Close the gap and return status A:
; the length for a save request, else
; the length given.

edDone:
  push af
  call edPack
  call subBuf
  ld b,h
  ld c,l         ; BC: the length
  pop af
  cp OSEDIT
  jr nc,back
  ld bc,(Len0)
  jr back

; Close the gap, saving the cursor
; offset in Cur. HL is the text end.

edPack:
  ld hl,(Gap)
  call subBuf
  ld (Cur),hl    ; for again
  ld hl,(Lim)
  call goto      ; the gap after all
  ld hl,(Gap)
  ret

; Status A and length BC to TC with the
; cursor off and TC's stack.

back:
  push af
  call curHide
  pop af
  ld sp,(Sp0)
  ret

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
