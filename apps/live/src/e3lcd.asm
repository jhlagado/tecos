; Read line LsLine, its references, and
; its address in the target, LnAddr.

lnLoad:
  call lnRead
  call refLoad
  call lsAddr
  ld (LnAddr),hl
  ret

; Edit the selected line: its text, the
; cursor at its end; on the end, a new
; line.

edBegin:
  ld hl,(VwSel)
  call cpLines
  ld a,ED_NEW
  jr nc,edNew
  add hl,de      ; Undo cpLines.
  call lsSeek
  call lnLoad
  ld hl,EdBuf
  call lnRender
  jp c,tooLong
  ld l,a         ; Draft length and
                 ; cursor.
  ld h,a
  ld a,ED_LINE
  jr edStart

edNew:
  ld hl,0

edStart:
  ld (VwEd),a
  ld (EdLen),hl
  ld (FdSkip),hl
  cp ED_FIND
  jp z,edClear
  jp edScr0

; Delete the character before the
; cursor.

edBack:
  ld a,(EdCur)
  or a
  ret z
  ld e,a
  ld d,0
  ld hl,EdBuf
  add hl,de      ; HL at the cursor.
  ld a,(EdLen)
  sub e
  ld d,h
  ld e,l
  dec de
  jr z,.done
  ld c,a
  ld b,0
  ldir

.done:
  ld hl,EdLen
  dec (hl)
  inc hl
  dec (hl)
  ret

; The Editor shares LIVE.HLP.
; Records 12..16 follow VwEd, then
; marks, errors 1..11 and the two
; confirmation hints. An error's
; first row doubles as its short hint.
; Keep the draft, completion prefix,
; Find masks and current message.

edHelp:
  ld a,(VwMsgOn)
  cp EdMark
  jr nc,.page
  ld a,(VwEd)
  or a
  jr nz,.field
  ld a,(VwMkOn)
  or a
  jr z,.field
  ld a,EdMark-EdGuide

.field:
  add a,EdGuide

.page:
  call helpRead
  jr z,.show
  ld a,(VwMsgOn)    ; keep any error
  or a
  ret nz
  jp helpHint

.show:
  ld a,VWHIGH
  ld (VwCurR),a
  call showRows

.key:
  call keyNext
  cp K_ESC
  ret z
  cp K_5-4
  jr nz,.turn
  bit 2,c
  ret nz
  jr .key

.turn:
  sub K_LEFT
  cp 2
  jr nc,.key
  ld hl,OutBuf
  or a
  jr z,.link
  inc hl

.link:
  ld a,(hl)
  cp $FF
  jr z,.key
  jr .page

; Render the loaded descriptor into HL.
; A length, Z empty, carry clipped.

lnRender:
  ld de,TEXTMAX
  push hl
  ld (LcdOut),hl
  add hl,de
  ld (LcdEnd),hl
  ld hl,0
  ld (LcdSkip),hl   ; and LcdClip
  call lsText
  ld hl,(LcdOut)
  pop de
  or a
  sbc hl,de
  ld a,(LcdClip)
  rra
  ld a,l
  ex de,hl
  ret

; HL line to A rows. A label with
; bytes takes two. EOF takes one.
; Fitting needs only the descriptor
; and resident definition state.

vwRows:
  call cpLines
  ld a,1
  ret nc
  add hl,de
  call lnGet
  ld a,(LnLen)
  or a
  ld a,1
  ret z
  call symOf
  ld a,1
  ret z
  call stGet
  cp ST_DEF+ST_LABEL
  ld a,1
  ret nz
  inc a
  ret

; Draw the view: the rows into LcdMem,
; then to the LCD, with the message and
; the cursor. VwClip is set if a
; selected row is cut off; VwN counts
; the draws.

vwDraw:
  ld hl,LcdMem

; The spare row absorbs overflow.
; Only the four panel rows are read
; back for display.

  ld b,VWHIGH*20
  call blankB
  xor a
  ld (VwR),a
  ld (VwClip),a
  ld (VwUp),a
  dec a
  ld (VwCurR),a
  ld a,(VwEd)
  cp ED_FIND
  jr nz,.listing
  call fdList
  jr .said

.listing:
  call vwOrigin
  call mkSpan    ; The span, for vwOpen.
  ld hl,(VwTop)
  call lsSeek

.line:
  ld a,(VwR)
  cp VWHIGH
  jr nc,.show
  ld a,(VwEd)    ; Not Ctrl+F's.
  dec a
  cp ED_FIND-1
  jr nc,.rows
  ld hl,(LsLine)    ; The line edited?
  ld de,(VwSel)
  or a
  sbc hl,de
  jr nz,.rows
  call vwEdit
  ld a,(VwEd)
  cp ED_LINE
  jr nz,.after
  call lsLeft    ; mark ends at EOF
  jr nc,.show
  call vwPast    ; In place of its rows.
  jr .line

.after:
  ld hl,(VwSel)  ; A new one: the line's
  push hl        ; rows follow, not
  ld hl,$FFFF    ; selected.
  ld (VwSel),hl
  call .one
  pop hl
  ld (VwSel),hl
  jr nc,.line
  jr .show

.rows:
  call .one
  jr nc,.line

.show:

.said:
  ld a,(VwMsgOn)
  or a
  jr z,.lcd
  ld hl,LcdMem+60   ; The last row, or
                    ; the
  ld a,(VwUp)    ; first when a selected
  or a           ; row is the last.
  jr z,.msg
  ld hl,LcdMem

.msg:
  ex de,hl
  ld hl,VwMsg
  ld bc,20
  ldir

.lcd:
  ld hl,LcdMem
showRows  EQU   $
  ld b,0

.out:
  push bc
  ld c,TN_LCD
  call TEC_SVC   ; HL moves on twenty.
  pop bc
  inc b
  ld a,b
  cp VWHIGH
  jr nz,.out
  ld b,$0C       ; No cursor, unless one
  ld a,(VwCurR)  ; is edited.
  cp VWHIGH
  jr nc,.cursor
  ld hl,LcdLines
  add a,l
  ld l,a
  jr nc,.base
  inc h

.base:
  ld a,(EdScr)
  ld b,a
  ld a,(EdCur)
  sub b
  add a,(hl)
  ld b,a
  call vwWidth
  neg
  add a,$80+20
  add a,b
  ld b,a
  ld c,TN_LCMD
  call TEC_SVC
  ld b,$0E       ; then the cursor on.

.cursor:

; Do not change the guest's tracked
; display mode. Wait at most 256 polls
; before a raw cursor command.

  ld c,TN_LWAIT
  call TEC_SVC   ; keeps BC and DE
  jr c,.drawn    ; no send on timeout
  ld a,b
  out (LCDCMD),a

.drawn:
  ld hl,(VwN)
  inc hl
  ld (VwN),hl
  ret

; One line's rows, or the end's. Carry
; after the end.

.one:
  call lsLeft
  jr nc,.end
  call vwLine
  or a
  ret

.end:
  call lsAddr
  or a
  call vwOpen
  call vwClose
  scf
  ret

; The rows.

LcdLines: DB    $00,$40,$14,$54

; The edited line's row, at LsLine.

vwEdit:
  call lsAddr
  or a
  call vwOpen
  ld a,(VwR)
  ld (VwCurR),a
  ld de,(LcdOut)
  call edCells
  jp vwClose

; The edit's text from EdScr to DE, at
; most the current field width.

edCells:
  call vwWidth
  ld b,a
  ld a,(EdScr)
  ld c,a
  ld a,(EdLen)
  sub c
  ret z
  cp b
  jr c,.copy
  ld a,b

.copy:
  ld b,a
  ld a,c
  ld c,b
  ld b,0
  call edAt
  ldir
  ret

; Step past line LsLine.

vwPast:
  call lnRead
  jp lnNext

; The rows of line LsLine, and step past
; it.

vwLine:
  call lnLoad
  call lnKind
  or a
  jr z,.code
  cp 2
  jr nz,.label
  push hl        ; An equate: no
                 ; address.
  scf
  call vwOpen
  pop hl
  call lsEqu
  jr .close      ; The row ends.

.label:
  push hl
  ld hl,(LnAddr)
  or a
  call vwOpen

; The label and operation are one
; selection. Leave the cursor on the
; operation and keep its label still.

  xor a
  ld (LcdSkip),a
  ld hl,(LcdOut)
  dec hl         ; Gutter.
  ld a,(VwSource)
  rra            ; Addresses shown?
  jr nc,.numeric
  ld (LcdOut),hl    ; Label starts at
                    ; zero.
  ld a,(LnLen)
  or a
  jr nz,.name    ; Overwrite the marker.
  ld a,(hl)      ; Label alone: show its
  ld hl,(LcdEnd)    ; marker at far
                    ; right.
  dec hl
  ld (hl),a
  jr .name

.numeric:
  ld a,(LnLen)
  or a
  jr z,.name     ; Keep a lone cursor.
  ld (hl),' '

.name:
  pop hl
  call lsLabel
  call vwClose
  ld a,(LnLen)
  or a
  jp z,lnNext

.code:
  ld hl,(LnAddr)
  or a
  call vwOpen
  ld a,(LnLen)
  or a
  call nz,lsCode

.close:
  call vwClose
  jp lnNext

; Open row VwR for text: the address HL,
; or none with carry, and the gutter's >
; if line LsLine is selected. Rows past
; the last go to the spare row.

vwOpen:
  push hl
  push af
  ld a,(VwR)
  cp VWHIGH
  jr c,.row
  ld a,VWHIGH

.row:
  ld hl,LcdMem
  ld de,20
  or a
  jr z,.at
  ld b,a

.step:
  add hl,de
  djnz .step

.at:
  ld a,(VwMkOn)  ; * if line LsLine is
  or a           ; selected.
  jr z,.unmarked
  push hl
  ld hl,(LsLine)
  ld de,(EdFirst)
  or a
  sbc hl,de      ; Below: too large.
  ld de,(EdRemove)
  sbc hl,de
  pop hl
  jr nc,.unmarked
  ld (hl),'*'

.unmarked:
  inc hl         ; Past the marker.
  ex de,hl       ; DE the address
                 ; digits.
  pop af
  pop hl
  ld a,(VwSource)   ; Keep equate carry.
  bit 0,a
  jr z,.address
  dec de         ; Share the mark cell.
  jr .gutter

.address:
  jr c,.none
  call lcdW
  jr .gutter

.none:
  inc de
  inc de
  inc de
  inc de

.gutter:
  xor a
  ld (VwMine),a
  ld (LcdSkip),a
  ld (LcdClip),a
  ld hl,(LsLine)
  push de
  ld de,(VwSel)
  or a
  sbc hl,de
  pop de
  jr nz,.text
  ld a,(de)      ; Source view combines
  cp '*'         ; selection and mark.
  ld a,SELMARK   ; Edit gutter
  jr nz,.cursor
  ld a,'+'

.cursor:
  ld (de),a
  ld (VwMine),a
  ld a,(VwR)     ; On the last row: the
  cp VWHIGH-1    ; message goes on the
  jr nz,.skip    ; first.
  ld (VwUp),a

.skip:
  ld a,(VwHoff)
  ld (LcdSkip),a

.text:
  inc de         ; Past the gutter.
  ld (LcdOut),de
  call vwRoom
  ld l,a
  ld h,0
  add hl,de
  ld (LcdEnd),hl
  ret

; Close the row: putc goes to the
; console again.

vwClose:
  ld a,(VwMine)
  or a
  jr z,.next
  ld a,(LcdClip)
  or a
  jr z,.next
  ld (VwClip),a

.next:
  ld hl,VwR
  inc (hl)
  ret

; Four hex digits of HL at DE, which
; moves past them.

lcdW:
  ld a,h
  call lcdHex
  ld a,l

lcdHex:
  push af
  rrca
  rrca
  rrca
  rrca
  call .digit
  pop af

.digit:
  and $0F
  add a,$90
  daa
  adc a,$40
  daa
  ld (de),a
  inc de
  ret

; A fresh session has no target end.
; Restore the contiguous top and
; selection words only on a return.

vwLoad:
  call coKeep

; pjLoad already matched the end
; against 0100h plus the image size.

  ld hl,0
  ld (SESSION+100),hl
  ld a,(VwSource)
  rla            ; A first visit?
  jr c,.fresh
  ld hl,(VwSaved+2)
  call cpLines
  jr c,.check
  jr nz,.fresh

.check:
  add hl,de      ; undo cpLines
  ld de,(VwSaved)
  or a
  sbc hl,de
  ld a,l
  and $FC        ; offsets 0..3
  or h
  jr nz,.fresh
  ld hl,VwSaved
  ld de,VwTop
  ld bc,4
  ldir
  ret

.fresh:
  ld hl,VwSource    ; Keep the view Code
  res 7,(hl)     ; chose.
  ret

; Reserve the first row only at the
; first selection. A line occupies at
; most two rows. Never displace a
; cursor or a message.

vwOrigin:
  ld a,(VwSource)
  rra
  ret nc
  ld hl,(VwSel)
  ld a,(VwEd)
  or h
  or l
  ret nz
  ld hl,.org
  ld de,LcdMem+1
  ld bc,8
  ldir
  ld a,1
  ld (VwR),a
  ret

.org:
  DB "ORG 0100"  ; A COM's origin.
