; The Editor starts with addresses in
; hex, as Code does. F2 shows or hides
; them and F3 switches hex and decimal,
; sharing Code's settings. ORG is
; display only.
;
; The view and editor on the 20x4 LCD,
; in the layout of the Debugger's Code:
; a marker column, four address digits,
; a gutter with > on the selected line's
; rows, and fourteen cells of text to
; the last column. A label alone takes
; one row, an equate one with no
; address, a label with bytes two, and
; after the last line the end takes one,
; at the address an append goes to.
;
; Up and Down move the selection, then
; the screen; Left and Right scroll the
; selected rows by four. A printable key
; or Enter edits the selected line,
; Enter on the end or Ctrl+Enter a new
; line above it: the line is one row,
; the LCD's cursor at the place. Left,
; Right and Backspace edit; Up and Down
; commit and move, Enter commits and
; opens a new line below, Enter on an
; empty new line ends; an error shows
; and the line stays. Esc abandons the
; draft. Ctrl+Y deletes the current
; line. Esc returns to Debug for file
; and execution keys. F3 shows and takes
; immediates, data and equates in
; decimal, or in hex. Shift+Up and
; Shift+Down select lines, with * in the
; marker column; a plain Up or Down, or
; Esc, drops the selection. Ctrl+C
; copies it, Ctrl+X cuts it and Ctrl+V
; pastes above the selected line.
; edfind.asm has the span and the
; clipboard. In an edit, Tab at the end
; of the line completes the word before
; it; e3clip.asm has it.

; The ROM's services.

TEC_SVC   EQU   $BF40
TN_LCD    EQU   2   ; Row B from HL.
TN_KEYS   EQU   6   ; Eight rows to HL.
TN_ASCII  EQU   21  ; Key E, Shift D.
TN_LCMD   EQU   22  ; Command B.

; The selection.

SELMARK   EQU   $7E

; Cut off: the LCD's own right arrow, as
; the Debugger uses A5h.

CUTCH     EQU   $7E
KNONE     EQU   $FF
K_UP      EQU   3   ; Row times eight
                    ; plus bit, as
K_DOWN    EQU   4
K_LEFT    EQU   5   ; Tecos numbers the
                    ; keys.
K_RIGHT   EQU   6
K_BS      EQU   8
K_ENTER   EQU   10
K_ESC     EQU   12
K_5       EQU   24  ; Fn+5: F5.
K_C       EQU   38
K_F       EQU   41
K_N       EQU   49
K_V       EQU   57
K_X       EQU   59
K_Y       EQU   60
KM_SHIFT  EQU   1
KM_CTRL   EQU   2
KM_FN     EQU   4
VWHIGH    EQU   4
VWCELLS   EQU   14
TEXTMAX   EQU   80  ; An edited line.

; The view, from the first line, until
; Esc or F2 leaves: 'T', or 'U' to
; discard the edits.

vwRun:
  ld hl,VwTop    ; The view's state, all
  ld b,20        ; zero: VwTop to VwMark
                 ; in work.asm.
  call zeroB
  ld hl,$FFFE    ; No name found: an
  ld (FdId),hl   ; id no line has.
  call toVwLoad
  ld hl,SESSION+132
  ld a,(hl)
  ld (hl),0
  or a
  ld hl,EditMsg
  jr z,.hint
  ld hl,SESSION+136
  ld de,VwMsg
  ld bc,20
  ldir
  ld a,1
  ld (VwMsgOn),a
  jr .scan

.hint:
  call z,msgStr

.scan:
  call keyScan   ; What is held now is
  ld (KeyLast),a    ; not a press.

.draw:
  call toVwDraw
  call .key      ; Each key's handler
  jr .draw       ; returns to draw.

.key:
  call keyNext   ; A the key, C Shift
  ld b,a         ; and the rest.

; F1 helps anywhere. F2 and F3, as a
; Ctrl chord, act only in the listing.
; Any chord with no action changes
; nothing.

  bit 2,c
  jr z,.ctrl
  ld a,b
  cp K_5-4
  jp z,toEdHelp  ; F1
  sub K_5-3      ; F2 0, F3 1
  cp 2
  ret nc

.ctrl:
  ld a,c
  and KM_CTRL+KM_FN
  jr z,.dispatch
  ld a,(VwEd)
  or a
  ret nz         ; edit, draft or Find

.dispatch:
  ld a,(VwMsgOn)
  ld d,a         ; for no action
  xor a          ; A message lasts until
  ld (VwMsgOn),a    ; the next key.
  ld hl,VwEd
  ld a,(hl)
  or a
  jp nz,.edit
  ld a,c
  and KM_CTRL+KM_FN
  jr nz,.chord
  ld a,b
  cp K_ENTER
  jp z,toEdBegi
  sub K_UP       ; Up or Down.
  cp 2
  jp c,.vert
  ld a,b
  cp K_LEFT
  jr z,.left
  cp K_ESC       ; Esc: the message and
  jr z,.esc      ; the mark go.
  cp K_RIGHT
  jr z,.right
  cp K_BS
  jr z,.bs
  call keyAsc    ; A printable key edits
  ret c          ; the line, with it;
  push af        ; with lines selected,
  ld a,(VwMkOn)  ; a new line in their
  or a           ; place.
  jr z,.plain

; Blank replacement over the cursor.
; Keep the mark until acceptance so
; the listing still owns both ends.

  ld a,ED_LINE
  call toEdNew
  ld hl,VwMkOn
  inc (hl)
  jr .started

.plain:
  call toEdBegi

.started:
  ld a,(VwEd)
  or a
  pop bc
  ret z
  ld a,b
  jp .char

.bs:             ; Backspace deletes the
  ld a,(VwMkOn)  ; lines selected.
  or a
  ret z
  call mkSpan
  jr .del

.esc:
  ld hl,VwMkOn
  ld a,(hl)
  ld (hl),0
  or a           ; drop selection first
  ret nz
  jp .toggle     ; save and return

.right:
  ld a,(VwClip)  ; Right while cut off.
  or a
  ret z
  ld a,(VwHoff)
  add a,4
  jr .hoff

.left:
  ld a,(VwHoff)
  or a
  ret z
  sub 4

.hoff:
  ld (VwHoff),a
  ret

.chord:          ; Ctrl chords, as
  ld a,b         ; the Debugger's,
  bit 2,c        ; and F2 and F3.
  jr nz,.view
  cp K_ENTER     ; Ctrl+Enter: a new
                 ; line
  jr nz,.ctrlY   ; above.
  ld a,ED_NEW
  jp toEdNew

; F2 shows or hides addresses and F3
; switches hex and decimal: bits 0 and
; 1 of VwSource, which Code shares.

.view:
  sub K_5-4      ; F2 1, F3 2
  ld hl,VwSource
  xor (hl)
  ld (hl),a
  xor a
  ld (VwHoff),a
  ld a,b
  cp K_5-2       ; F3 says which.
  ret nz
  bit 1,(hl)
  ld hl,HexMsg
  jr z,.say
  ld hl,DecMsg

.say:
  jp msgStr

.ctrlY:
  cp K_Y         ; Ctrl+Y: delete the
  jr nz,.ctrlC   ; line, unless the end.
  xor a
  ld (VwMkOn),a
  call mkSpan
  jr .del

.ctrlC:
  cp K_C         ; Ctrl+C: copy.
  jr nz,.ctrlX
  call toClCopy
  jr c,.clErr
  ld hl,CopyMsg
  jr .say

.ctrlX:
  cp K_X         ; Ctrl+X: copy, then
  jr nz,.ctrlV   ; delete.
  call endAsk
  ret c
  call toClCopy
  jr c,.clErr

.del:
  call endAsk
  ret c
  call toSpDel
  jp .fit

.ctrlV:
  cp K_V         ; Ctrl+V: paste.
  jr nz,.ctrlF
  call endAsk
  ret c
  xor a
  ld (VwHoff),a
  call toClPast
  jp nc,.fit
  ld a,(VwEd)    ; A line failed: its
  or a           ; message shows.
  jp nz,.fit

.clErr:
  ld a,8
  jp edErr

; F1's hint without LIVEDBG.HLP.

helpHint  EQU   $
  ld hl,HelpMsg
  jp msgStr

.ctrlF:
  cp K_F         ; Ctrl+F: find.
  jr nz,.refs
  ld a,ED_FIND
  jp toEdNew

.refs:
  sub K_UP       ; Ctrl+Up or Ctrl+Down
  cp 2
  jr c,.walk
  ld a,d         ; No action: the
  ld (VwMsgOn),a    ; message stays.
  ret

.walk:
  dec a          ; Z for next, NZ for
                 ; previous
  or a           ; NC for a reference
                 ; walk

.step:
  call toFdStep

.found:
  jp nc,.fit

.fnErr:
  jp edErr

.run:

.toggle:
  ld a,'T'

.prepare:
  push af
  call runCheck
  ld a,(RcOk)
  cp 2
  jr nz,.apply
  ld a,(WrPend)
  ld hl,BpFlag
  or (hl)
  jr nz,.apply
  call runOk
  jr c,.refuse
  jr .ready

.apply:
  call toPjPass
  jr c,.refuse

.saveExit:
  call runCheck
  call toNextAd
  ld a,8
  jr c,.refuse

.ready:
  pop af
  pop hl         ; leave .key
  ret

.refuse:
  pop hl         ; drop action
  cp E_FAULT
  jp nz,edErr
  call edErr     ; select the fault
  call toVwDraw
  ld hl,DropMsg
  ld bc,$0202    ; leave error below
  call askRow
  ret c
  ld a,'U'       ; retain work first
  push af
  jr .saveExit

.edit:           ; Editing a line.

; Only the first key after Enter can
; leave the automatic line in one Esc.

  cp ED_AUTO
  jr nz,.draft
  dec (hl)       ; Now an ordinary
                 ; insert.
  ld a,b
  cp K_ESC
  jr nz,.draft
  ld (hl),0
  call .up       ; Refit the accepted
                 ; line.
  jr .toggle

.draft:

; Find borrows the draft buffer.
; Keep the mark and pan until Enter.

  ld a,(hl)      ; VwEd
  cp ED_FIND
  ld a,b
  jr nz,.tab
  cp 9
  ret z          ; no Tab in Find
  cp K_ESC
  jr z,.cancel
  cp K_ENTER
  jr nz,.hitKey
  call toFdRun
  jr .found

.hitKey:
  ld hl,(FdSkip)
  cp K_UP
  jr nz,.downHit
  ld a,h
  or l
  ret z
  dec hl
  jr .select

.downHit:
  cp K_DOWN
  jr nz,.query
  ld a,(VwR)
  cp 2
  ret c
  inc hl

.select:
  ld (FdSkip),hl
  ret

.query:
  ld hl,0
  ld (FdSkip),hl
  cp K_BS
  jp z,toEdBack
  call keyAsc
  ret c
  call wdChar
  ret c
  ld hl,EdLen
  bit 3,(hl)
  ret nz
  jp edChar

.cancel:
  ld (hl),0
  ret

.tab:
  cp 9           ; Tab alone completes.
  jr nz,.ecomp

.complete:
  ld a,(EdLen)
  ld hl,EdCur
  cp (hl)
  jr nz,.ecomp
  call toCpNext
  jr .moved

.ecomp:
  ld hl,CpOn     ; Completing ends:
  ld a,(hl)      ; Backspace puts back
  ld (hl),0      ; what was typed.
  or a
  ld a,b
  jr z,.eesc
  cp K_BS
  jr nz,.eesc
  call toCpUndo
  jr .moved

.eesc:
  cp K_ESC
  jp z,edOff
  ld hl,EdCur
  cp K_LEFT
  jr nz,.eright
  ld a,(hl)
  or a
  ret z
  dec (hl)
  jr .moved

.eright:
  cp K_RIGHT
  jr nz,.ebs
  ld a,(EdLen)
  cp (hl)
  ret z
  inc (hl)

.moved:
  jp edScroll

.ebs:
  cp K_BS
  jr nz,.ecommit
  call toEdBack
  jr .moved

.ecommit:
  cp K_ENTER
  jr z,.commit
  cp K_UP
  jr z,.commit
  cp K_DOWN
  jr z,.commit
  call keyAsc
  ret c

.char:
  call edChar
  jr .moved

.commit:
  push bc
  call edCommit
  pop bc
  ret c          ; Stay on it.
  call edOff
  ld a,b
  cp K_UP
  jr z,.up
  cp K_DOWN
  jr z,.down
  ld a,(EdLen)
  or a
  jr z,.fit      ; empty insert ends
                 ; entry
  ld hl,(VwSel)  ; Enter: a new line
  inc hl         ; below.
  ld (VwSel),hl
  ld a,ED_AUTO
  call toEdNew
  jr .fit

.vert:           ; Up or Down: with
  ld a,c         ; Shift, the selection
  and KM_SHIFT   ; begun here or kept;
  jr z,.drop     ; without, dropped.
  ld a,(VwMkOn)
  or a
  jr nz,.keep
  ld hl,(VwSel)
  ld (VwMark),hl

.keep:
  ld a,1

.drop:
  ld (VwMkOn),a
  ld a,b
  cp K_UP
  jr z,.up

.down:
  ld hl,(VwSel)
  inc hl         ; fit clamps at EOF
  jr .move

.up:
  ld hl,(VwSel)
  ld a,h
  or l
  jr z,.fit
  dec hl

.move:
  ld (VwSel),hl
  xor a
  ld (VwHoff),a

.fit:            ; The selection inside
  ld hl,(VwSel)  ; the lines, at or
                 ; below
  call cpLines
  jr c,.top
  ld (VwSel),de

; Walk back to the old top or the
; first line that cannot fit. B is
; the remaining LCD row count.

.top:
  ld hl,(VwSel)
  ld b,VWHIGH

.fitRow:
  push hl
  push bc
  call toVwRows
  pop bc
  pop hl
  ld c,a
  ld a,b
  sub c
  jr c,.below
  ld b,a
  ld de,(VwTop)
  or a
  sbc hl,de
  ret z          ; old top fits
  add hl,de      ; carry above top
  jr c,.setTop
  dec hl
  jr .fitRow

.below:
  inc hl

.setTop:
  ld (VwTop),hl
  ret

; No edit, and the rows unscrolled. A 0.

edOff:
  xor a
  ld (VwEd),a

edHome:
  ld (VwMkOn),a
  ld (VwHoff),a
  ret

edScr0:
  xor a
  call edHome

edClear:
  xor a          ; Find keeps the
                 ; listing
  ld (EdScr),a
  ld (CpOn),a

; Keep the cursor inside the edit row.

edScroll:
  ld a,(EdCur)
  ld hl,EdScr
  cp (hl)
  jr nc,.right
  ld (hl),a      ; Left of them.
  ret

.right:
  ld b,a
  call vwWidth
  dec a
  ld c,a
  ld a,b
  sub c
  ret c
  cp (hl)
  ret c
  ret z
  ld (hl),a      ; Right of them.
  ret

; Put A at the cursor, unless the line
; is full.

edChar:
  ld c,a
  ld a,(EdLen)
  cp TEXTMAX
  ccf            ; Carry on full only.
  ret c
  ld hl,EdBuf    ; Move the rest right.
  ld e,a
  ld d,0
  add hl,de      ; HL past the end.
  ld a,(EdCur)
  ld b,a
  ld a,e
  sub b
  ld d,h
  ld e,l
  dec hl
  jr z,.put
  push bc
  ld c,a
  ld b,0
  lddr
  pop bc

.put:
  ld a,c         ; DE at the cursor.
  ld (de),a
  ld hl,EdLen
  inc (hl)
  inc hl         ; EdCur follows EdLen.
  inc (hl)
  ret

; Commit the edited line, or a new one
; if it has text. Carry and the message
; if it fails. A successful non-empty
; LIVE edit returns its line in HL.

edCommit:
  ld a,(EdLen)
  or a
  jr nz,.text
  ld a,(VwEd)
  cp ED_NEW
  ret z          ; NC: nothing to add.
  ld a,1         ; empty replacement
  jr .error      ; keep the draft

.text:
  ld hl,EdBuf    ; A copy: the encoder
  ld de,LineBuf+2   ; may change its
                    ; text.
  ld c,a
  ld b,0

; Empty drafts have already returned.

  ldir

.end:
  xor a
  ld (de),a

; A replacement uses the marked span.
; Paste inserts successive lines with
; no redraw. Take its current cursor.

  ld a,(VwEd)
  dec a          ; ED_LINE
  jr z,.span
  dec a          ; ED_NEW has no mark.
  ld hl,(VwSel)
  ld (EdFirst),hl
  ld (EdRemove),a
  ld (EdRemove+1),a

.span:
  ld hl,LineBuf+2
  call toEdLine
  jr c,.reject
  ld hl,(EdFirst)
  ld (VwSel),hl
  ret

.reject:
  or a
  jr nz,.error
  call edOff     ; N drops the draft
  scf
  ret

.error:
  call edErr
  scf
  ret

; A pasted line. An append takes the
; paste's bank from the window, and this
; jump brings it back. Keeps the carry
; and HL.

clOne:
  call edCommit
  jp toClNext

; Refused run or export. Bring the
; first faulty source row into view.
; Local edit failures keep the draft,
; cursor and selection unchanged.

NoPatch:  DB    "Edit not supported",0

edErr:
  cp E_PATCH
  jr nz,.usual
  ld hl,NoPatch
  jp msgStr

.usual:
  cp E_FAULT
  jr nz,.say
  ld hl,(PjFlt)
  ld a,h
  or l
  ld a,E_FAULT   ; empty program
  jr z,.say
  ld hl,(PjSum)
  ld (VwTop),hl
  call fdGo      ; select as in Find
  ld a,(LoadEnd)
  cp 2           ; same range message
  jr z,.say
  ld a,10        ; undefined name

.say:
  add a,EdMark
  ld (VwMsgOn),a
  cp EdMark+8
  jr z,.missing
  call helpRead
  jr nz,.missing
  ld de,VwMsg
  ld bc,20
  ldir
  ret

.missing:
  call msgOpen
  ld hl,ErrMsg
  call puts
  ld a,(VwMsgOn)
  sub EdMark
  cp 8
  jp z,puts
  jp putHex2
ErrMsg:   DB    "Error ",0,"file I/O",0

; Read one page into clipboard scratch.
; Like paste, a read-only open needs
; no writeback. Prefer the starter.

helpRead:
  push af
  ld hl,HlpName
  ld de,TmpFcb
  ld bc,12
  ldir
  ex de,hl
  ld b,FCBLEN-12
  call zeroB
  ld de,TmpFcb
  call fOpen
  jr nz,.read
  ld (TmpFcb),a
  call fOpen

.read:
  pop hl
  jr z,.bad
  ld l,h
  ld h,0
  ld bc,OutBuf
  call recRead
  ret c
  ld hl,OutBuf+2
  ld a,(hl)
  inc hl
  cp $A6
  ret

.bad:
  inc a
  ret

HlpName:  DB    1,"LIVE    HLP"

; Report without entering a draft.
; Clear carry so paste returns to fit.

tooLong:
  ld a,11        ; past the draft limit
  call edErr
  or a           ; paste returns to fit
  ret

; The message, the string at HL.

msgStr:
  push hl
  call msgOpen
  pop hl
  call puts
  jr msgClose

; Make the message by putc, to msgClose.

msgOpen:
  ld hl,VwMsg
  ld b,20
  call blankB
  ld (LcdEnd),hl
  ld hl,VwMsg
  ld (LcdOut),hl
  xor a
  ld (LcdSkip),a
  ret

msgClose:
  ld a,1
  ld (VwMsgOn),a
  ret

; A, the character of key B with the
; modifiers C, or carry if it has none.

keyAsc:

; Both callers have dispatched Ctrl
; and Fn already. Only Shift remains.

  ld d,c
  ld e,b
  ld c,TN_ASCII
  jp TEC_SVC

; From putc, with HL pushed: A into the
; open row. The first LcdSkip characters
; are dropped, as scrolled off; one past
; the last cell sets LcdClip and puts
; → in the last. Keeps all.

lcdPut:

; A row, message or draft spans at
; most 80 bytes. The first matching
; low byte is the end, even over a
; page boundary. HL is saved by putc.

  push af
  ld hl,LcdSkip
  ld a,(hl)
  or a
  jr z,.put
  dec (hl)
  jr .done

.put:
  ld hl,(LcdOut)
  ld a,(LcdEnd)
  cp l
  jr z,.clip
  pop af
  ld (hl),a
  inc hl
  ld (LcdOut),hl
  pop hl
  ret

.clip:
  dec hl
  ld (hl),CUTCH
  ld a,1
  ld (LcdClip),a

.done:
  pop af
  pop hl
  ret

; A, the lowest key held other than
; Shift, Ctrl and Fn, or KNONE with Z; C
; those three held.

keyScan:
  ld hl,LcdKeys
  ld c,TN_KEYS
  call TEC_SVC
  ld hl,LcdKeys
  ld a,(hl)
  and KM_SHIFT+2+KM_FN
  ld c,a         ; The modifiers.
  ld a,(hl)
  and $F8        ; Row 0 less those.
  ld e,0
  ld b,8

.row:
  or a
  jr nz,.bit
  ld a,e
  add a,8
  ld e,a
  inc hl
  dec b
  jr z,.none
  ld a,(hl)
  jr .row

.bit:
  rrca
  jr c,.found
  inc e
  jr .bit

.found:
  ld a,e         ; At least 3: NZ.
  or a
  ret

.none:
  ld a,KNONE
  cp a
  ret

; A, the next key pressed: a key held
; since the last is not pressed again.

keyNext:
  ld hl,FdKey
  ld a,(hl)
  or a
  jr z,.flush
  ld (hl),0
  inc hl
  ld c,(hl)
  ret

.flush:
  call ioFlush

.wait:
  call keyPoll
  jr z,.wait
  ret

; NZ for a new press. Track releases
; too, including during a Find scan.

keyPoll:
  call keyScan
  ld hl,KeyLast
  cp (hl)
  ret z
  ld (hl),a
  cp KNONE
  ret

; A is the number of text cells. Find
; always reserves six for its prompt.

vwWidth:
  ld a,(VwEd)
  cp ED_FIND
  ld a,VWCELLS
  ret z

vwRoom:
  ld a,(VwSource)
  rra
  ld a,19
  ret c
  ld a,VWCELLS
  ret
