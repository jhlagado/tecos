; CMDR's editor entry, included by
; cmdr.asm. F3 views and F4 edits the
; current file in the editor of
; edit.asm. CMDR reads the file into
; the text at WsEnd and keeps all file
; I/O. A save request goes to
; save.asm. A failed save reopens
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
  ld a,NLARGE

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
