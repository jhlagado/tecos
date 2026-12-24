; TC's editor entry, included by
; tc.asm. F3 views and F4 edits the
; current file in the editor of
; tced.inc. TC reads the file into
; the text at WsEnd and keeps all file
; I/O. A save request goes to
; tcsave.asm. A failed save reopens
; the editor with the text.
;
; Mode holds the mode in bit 0 and the
; file's form from the read: bit 7 a
; 1Ah ended the text, 6 a CR waits for
; its LF, 5 a bare LF, 4 a CR LF.

EOF       EQU   $1A


; F3 and F4.

f3Key:
  call modOn     ; Mode: which one
  jp nz,newKey   ; a name first

; Read the file and enter the editor
; in (Mode), then give DMA, user
; and glyphs back and show a note on
; the bottom row. After any write the
; saved volume's panels read again.

edit:
  rst panLd
  ret z          ; no current file
  xor a
  ld (NewOn),a   ; a listed file

; A new file joins here with A zero.

edJoin:
  ld (Wrote),a   ; nothing written
  ld (Own),a     ; no NAME.$$$ made
  ld (Pend),a    ; no rename to finish
  cpl
  ld (Op),a      ; not a copy
  call user
  ld a,(NewOn)
  or a           ; NC
  call z,file    ; CY: A its note
  call nc,run    ; A: the result's note
  ld (Shown),a
  xor a
  ld (EdCols),a  ; not in the editor
  call clear     ; its text
  call user      ; and the DMA
  ld a,(Wrote)
  or a
  call nz,edFresh    ; the saved volume
  jp cgPut       ; slots 2, 4 and 6

; A new file from Ctrl or Shift with F4,
; its name at Tmp: no
; text, a 1Ah to end it and NewRec in
; place of a listed entry.

edNew:
  ld hl,Tmp
  ld de,NewRec
  rst name11
  ex de,hl
  ld b,3
  call zero      ; no records
  ld h,b
  ld l,b
  ld (Len),hl
  call txtRoom
  ld a,$81       ; OMEDIT, 1Ah ends it
  ld (Mode),a
  ld a,3         ; edited, not saved
  ld (NewOn),a
  xor a
  jr edJoin

; HL: the TPA above the workspace, DE
; WsEnd. CY: the workspace overruns.

wsRoom:
  ld hl,(BDOS+1)
  ld de,WsEnd
  rst subDE
  ret

; The same, with the text's capacity
; and its start set.

txtRoom:
  call wsRoom
  ld (TxtCap),hl
  ld (TxtEnd),de
  ret

; Open the file named by the 11 bytes
; at HL in user Usr on drive A. NC:
; open. CY and NZ: a disk error. CY and
; Z: no such file.

open:
  ld de,Fcb
  call mkFcb
  ld c,15        ; open
  jp fcbDo

; The open file's records in HL. CY: a
; disk error. NZ: 512 or more.

count:
  ld de,Fcb

; The same for another FCB at DE.

countAt:
  ld c,35        ; records
  call diskDo    ; A: FFh, DE kept
  ret nz         ; a disk error
  ld hl,33
  add hl,de
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  ld h,b
  ld l,c
  or a
  ret nz         ; 8 MB or more
  ld a,h
  and $FE        ; NZ: 64K or more
  ret

; Read the current file of IX's panel
; to WsEnd. It must be the file the
; panel listed, on the volume it
; listed, text in one convention that
; fits below (0006h). NC: Len its
; length. CY: A a note.

file:
  call ident
  jr nz,.gone    ; not the panel's
  call curEnt    ; HL: the file's entry
  push hl
  call wildAt    ; never open a pattern
  pop hl
  ret c
  ld a,(ix+PDRV)
  push hl
  call open
  pop hl
  jr nc,.size
  jr nz,.disk

.gone:
  ld a,NGONE
  jr .no

.not:
  ld a,NTEXT
  jr .no

.fault:
  dec a          ; 1: short or a hole
  jr z,.gone

.disk:
  ld a,NREAD
  jr .no

.room:
  ld a,NROOM

.no:
  scf
  ret

; The size the panel listed, then the
; records before the last within the
; capacity. One more must hold its 1Ah.

.size:
  ld bc,11
  add hl,bc      ; the listed end
  push hl
  call count     ; HL: records
  pop de         ; the listed end
  jr c,.disk
  jr nz,.room    ; 64K or more
  push hl
  ld hl,Fcb+33
  ld b,3
  call same
  pop bc         ; BC: the records
  jr nz,.gone    ; another size
  ld (Recs),bc
  call txtRoom   ; where text goes
  ld a,b
  or c
  jp z,.end      ; empty
  dec bc
  ld d,c
  ld e,0
  srl b
  rr d
  rr e           ; DE: records - 1
  rst subDE      ; times 128
  jr c,.room
  call dmaDef    ; records to 0080h

; Check each record, then copy its text
; on. C holds the form while it checks,
; E the text bytes in the record.

.rec:
  call march
  call fcbRd
  or a
  jr nz,.fault
  ld hl,DEFDMA
  ld b,128
  ld a,(Mode)
  ld c,a
  ld e,b         ; all of it text
  rla
  jr nc,.byte
  ld e,0         ; all of it after 1Ah

.byte:
  ld a,(hl)
  bit 7,c
  jr nz,.tail
  cp SPACE
  jr c,.ctl
  cp $7F
  jr nc,.bin

.char:
  bit 6,c
  jr z,.next     ; no CR waits

.bin:
  jr .not        ; a CR alone

.ctl:
  cp TAB
  jr z,.char
  cp LF
  jr z,.lf
  cp EOF
  jr z,.eof
  cp CR
  jr nz,.bin
  bit 6,c
  set 6,c
  jr z,.next
  jr .bin

.lf:
  ld a,$10       ; after a CR
  bit 6,c
  jr nz,.ends
  ld a,$20       ; alone

.ends:
  or c
  and $BF        ; no CR waits
  ld c,a
  and $30
  cp $30
  jr z,.bin      ; both kinds
  jr .next

.eof:
  bit 6,c
  jr nz,.bin     ; a CR alone
  set 7,c        ; the rest padding
  ld a,l
  sub LOW(DEFDMA)
  ld e,a         ; the text before it
  jr .next

.tail:
  or a
  jr z,.next     ; zero
  cp EOF
  jr nz,.bin     ; data after the end

.next:
  inc hl
  djnz .byte
  ld a,c
  ld (Mode),a
  ld c,e
  ld hl,(BDOS+1)
  ld de,(TxtEnd)
  rst subDE      ; the room left
  sbc hl,bc      ; B is zero
  jp c,.room
  ld a,c
  or a
  jr z,.skip     ; no text here
  ld hl,DEFDMA
  ldir
  ld (TxtEnd),de

.skip:
  ld hl,(Recs)
  dec hl
  ld (Recs),hl
  ld a,h
  or l
  jp nz,.rec
  ld a,(Mode)
  bit 6,a
  jp nz,.not     ; ends with a CR

.end:
  ld hl,(TxtEnd)
  ld de,WsEnd
  rst subDE
  ld (Len),hl
  ret            ; NC

; Enter the editor with the text and
; the capacity to (0006h). A: the note
; for what it returns. Resume after a
; failed save or an in-place save.

run:
  call clear     ; the panel off
  call mine      ; CY: view only
  ld a,(Mode)
  jr nc,.any
  xor a

.any:
  and 1          ; OMVIEW or OMEDIT

.enter:
  ld hl,Dd
  ld b,(ix+PDRV)
  ld (hl),b      ; TC.CLP's drive
  ld hl,WsEnd
  ld bc,(Len)
  ld de,(TxtCap)
  push ix
  call edEntry   ; A status, BC length
  pop ix
  cp OSEDIT
  jr nc,.edit
  ld hl,NewOn
  bit 1,(hl)
  jr z,.note
  ld a,OSCANC    ; no file: Cancelled

.note:
  add a,NSAME    ; or NCANC
  push af
  ld a,(Clip)
  or a
  jr z,.same
  call roomy     ; room for the names
  call nc,fresh  ; TC.CLP was written

.same:
  pop af
  ret

.edit:
  ld (Len),bc    ; what it returned
  push af        ; save and which exit
  call store     ; CY: failed, shown
  pop bc         ; B: editor status
  jr c,.bad
  dec b
  dec b
  ret z          ; save and leave
  ld a,(Len)
  and $7F
  jr z,.kept
  ld hl,Mode
  set 7,(hl)     ; padded with 1Ah

.kept:
  ld a,OMWROTE
  jr .enter

.bad:
  ld a,OMMORE
  jr .enter

; CY when the file in Fcb is one TC
; keeps for itself: TC.CLP or a $$$,
; $$0, BAK or BA0 type. It opens to
; view and is never saved.

mine:
  ld de,ClpName
  ld hl,Fcb+1
  ld b,11
  call nameEq
  scf
  ret z          ; the clipboard
  ld de,OwnTy
  ld c,4
  ld hl,Fcb+9
  call typeIn
  scf
  ret z
  or a           ; NC: any other file
  ret

; Z when the type at HL is one of the C
; at DE, flag bits left out.

typeIn:
  push hl
  ld b,3
  call nameEq    ; DE: the next type
  pop hl
  ret z
  dec c
  jr nz,typeIn
  inc c          ; NZ
  ret

; Z when the B bytes at DE are those
; at HL without their flag bits. DE
; ends after them either way.

nameEq:
  ld a,(de)
  xor (hl)
  and $7F
  inc hl
  inc de
  jr nz,.skip
  djnz nameEq
  ret            ; Z

.skip:
  djnz .past
  inc b          ; NZ
  ret

.past:
  inc de
  jr .skip

OwnTy:    DB    "$$$$$0BAKBA0"

; Z when container volume E is still
; the one with the id at HL, on drive
; A. Desc holds its descriptor.

known:
  push hl
  push af
  call descE
  pop bc         ; B: the drive
  pop de         ; DE: the id
  sbc a,a
  ret nz         ; unreadable or gone
  ld a,(Desc+14)
  cp b
  ret nz         ; on another drive
  ld hl,Desc
  ld b,4
  jr same

; Z when the entry of IX's file HL has
; the 11 bytes at DE for its name, HL
; and DE then past both. sameNm: Nm and
; Tmp.

sameNm:
  ld hl,Nm
  ld de,Tmp
  jr same11

sameEnt:
  push de
  call entAddr
  pop de

same11:
  ld b,11

; Z when B bytes at HL and DE match.

same:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz same
  ret

; Compare a file record with the DMA.

sameRec:
  ld de,DEFDMA
  ld b,128
  jr same

; Reset drive A through function 37.

reset:
  ld hl,1
  ld b,a
  inc b
  jr .bit

.drv:
  add hl,hl      ; its drive's bit

.bit:
  djnz .drv
  ex de,hl
  ld c,37
  jp dosCall
