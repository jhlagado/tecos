; CMDR's viewer and quick editor,
; included by cmdr.asm. It ends the key
; table. F3 views the current file's
; text and F4 also edits it and asks CMDR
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
  ld (Sp0),sp    ; CMDR's, for back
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
; Help uses the whole display.

edHelp:
  call curHide
  ld hl,HelpView
  ld a,(EdMode)
  or a
  jr z,.view
  ld hl,HelpEd

.view:
  call help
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

; The save prompt and the writer
; refer to the same directory name.

editName:
  ld hl,NewRec
  ld a,(NewOn)
  or a
  ret nz
  jp curEnt

; Escape clears an active selection
; first. A second Escape can leave.

quit:
  ld a,(SelWas)
  or a
  ret nz         ; the selection only

; Unchanged text returns immediately.
; Enter saves, N discards
; and Escape resumes editing.

askSave:
  ld a,(Dirty)
  or a
  jr z,edDone    ; OSSAME
  call curHide
  call editName
  call clrScr
  call nameAt
  ld hl,BackKey
  ld de,Scr+40
  call text
  ld hl,EdAsk
  call footer
  call rest      ; hide terminal cursor

.key:
  call key
  cp ESC
  jr nz,.answer
  call curShow
  jp findBack    ; restore selection

.answer:
  call upper     ; keep punctuation
  ld b,OSEDIT
  cp CR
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

; Status A and length BC to CMDR with the
; cursor off and CMDR's stack.

back:
  push af
  call curHide
  pop af
  ld sp,(Sp0)
  ret
