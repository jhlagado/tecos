; TC's editor loader, included by
; tc.asm. F3 views and F4 edits the
; current file through TCEDIT.OVL,
; loaded at WsEnd from the drive and
; user TC came from. TC reads the file
; into the text after the overlay and
; keeps all file I/O. A save request
; goes to tcsave.asm. A failed save
; reopens the editor with the text.
;
; Mode holds the mode in bit 0 and the
; file's form from the read: bit 7 a
; 1Ah ended the text, 6 a CR waits for
; its LF, 5 a bare LF, 4 a CR LF.

EOF       EQU   $1A


f3Key:
  xor a          ; OMVIEW
  jr edit

f4Key:
  ld a,OMEDIT

; Load the overlay, read the file and
; enter in mode A, then give DMA, user
; and glyphs back and show a note on
; the bottom row. After any write the
; saved volume's panels read again.

edit:
  ld (Mode),a
  call panLd
  ld a,d
  or e
  ret z          ; no current file
  xor a
  ld (Wrote),a   ; nothing written
  ld (Own),a     ; no NAME.$$$ made
  ld (Pend),a    ; no rename to finish
  call load      ; CY: A its note
  call nc,file   ; CY: A its note
  call nc,run    ; A: the result's note
  ld (Shown),a
  ld de,DEFDMA
  ld c,26
  call dosCall
  call user
  ld a,(Wrote)
  or a
  call nz,fresh  ; the saved volume
  jp cgPut       ; slots 2, 4 and 6

; TC's user again.

user:
  ld a,(Usr)
  ld e,a
  ld c,32
  jp dosCall

; Read TCEDIT.OVL to WsEnd and check
; it. NC: loaded, (Text) just past its
; last record. CY: A a note.

load:
  call user
  ld a,(ExeIx)
  ld e,a
  ld hl,ExeId
  ld a,(ExeDrv)
  call known
  jr nz,.none    ; not TC's volume
  ld a,(ExeDrv)
  ld hl,OvName
  call open
  jr nc,.size
  jr nz,.disk

.none:
  ld a,NNOED
  jr .no

; Read 1 is the end of the file before
; the last record: short or a hole.

.fault:
  dec a
  jr nz,.disk

.bad:
  ld a,NBADE
  jr .no

.disk:
  ld a,(ExeDrv)
  call reset     ; log in again next
  ld a,NREAD
  jr .no

.room:
  ld a,NROOM

.no:
  scf
  ret

; Every record, rounded up, and the
; text's minimum must fit below
; (0006h) before the first read.

.size:
  call count     ; HL records, DE bytes
  jr c,.disk
  jr nz,.room    ; 64K or more
  ld a,h
  or l
  jr z,.bad      ; empty
  ld (Recs),hl
  ld hl,(BDOS+1)
  ld bc,OvLeast
  or a
  sbc hl,bc
  jr c,.room     ; not even the text
  sbc hl,de
  jr c,.room
  ld de,WsEnd
  ld bc,(Recs)

.read:
  push bc
  push de
  ld c,26        ; DMA at DE
  call dosCall
  ld de,Fcb
  ld c,20        ; the next record
  call dosCall
  pop de
  pop bc
  or a
  jr nz,.fault
  ld hl,128
  add hl,de
  ex de,hl
  dec bc
  ld a,b
  or c
  jr nz,.read
  ld (Text),de   ; past the last

; Magic, version, identity and origin,
; a length that needs every record and
; holds the entry, then the checksum.

check:
  ld hl,WsEnd
  ld de,OvHdr
  ld b,OHSUM     ; and the exact length
  call same
  jr nz,.bad
  ld hl,(OvLenW)
  ld de,-(OHSIZE+1)
  add hl,de
  jr nc,.bad     ; no entry
  ld hl,(OvLenW)
  dec hl
  add hl,hl      ; A:H (length-1)/128
  ld a,0
  rla
  ld de,(Recs)
  dec de
  cp d
  jr nz,.bad
  ld a,h
  cp e
  jr nz,.bad     ; records not needed
  ld hl,(Text)
  ld de,OvEntry
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; bytes after header
  ld hl,0
  ld de,OvEntry

.sum:
  ld a,(de)
  add a,l
  ld l,a
  jr nc,.rot
  inc h

.rot:
  add hl,hl      ; rotate left
  jr nc,.on
  inc l

.on:
  inc de
  dec bc
  ld a,b
  or c
  jr nz,.sum
  ld de,(OvSumW)
  sbc hl,de      ; CY clear from or
  ret z

.bad:
  ld a,NBADE
  scf
  ret

; Open the file named by the 11 bytes
; at HL in user Usr on drive A. NC:
; open. CY and NZ: a disk error. CY and
; Z: no such file.

open:
  ld de,Fcb
  inc a
  ld (de),a      ; the drive
  inc de
  ld bc,11
  ldir
  ex de,hl
  ld b,24
  call zero      ; EX to R2
  ld de,Fcb
  ld c,15        ; open
  call dosCall
  add a,1
  ret nc         ; open
  or h           ; H: a disk error
  scf
  ret

; The open file's records in HL and
; its padded bytes in DE. CY: a disk
; error. NZ: 512 records or more.

count:
  ld de,Fcb
  ld c,35        ; records
  call dosCall
  ld a,h
  or a
  scf
  ret nz         ; a disk error
  ld hl,(Fcb+33)
  ld d,l
  ld e,a         ; A is zero
  ld a,h
  srl a
  rr d
  rr e           ; DE: records * 128
  ld a,(Fcb+35)
  or a
  ret nz         ; 8 MB or more
  ld a,h
  and $FE        ; NZ: 64K or more
  ret

; Read the current file of IX's panel
; to (Text). It must be the file the
; panel listed, on the volume it
; listed, text in one convention that
; fits below (0006h). NC: Len its
; length. CY: A a note.

file:
  ld e,(ix+PIDX)
  push ix
  pop hl
  ld bc,PID
  add hl,bc
  ld a,(ix+PDRV)
  call known
  jr nz,.gone    ; not the panel's
  call panLd
  call entAddr   ; HL: the file's entry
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
  ld a,(ix+PDRV)
  call reset     ; log in again next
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
  call count     ; HL records, DE bytes
  pop bc
  jr c,.disk
  jr nz,.room    ; 64K or more
  push hl
  ld h,b
  ld l,c
  ld de,Fcb+33
  ld b,3
  call same
  pop bc         ; BC: the records
  jr nz,.gone    ; another size
  ld (Recs),bc
  ld hl,(BDOS+1)
  ld de,(Text)
  or a
  sbc hl,de
  ld (TxtCap),hl
  ld (OvLen),de  ; where text goes
  ld a,b
  or c
  jp z,.end      ; empty
  dec bc
  ld d,c
  ld e,0
  srl b
  rr d
  rr e           ; DE: records - 1
  sbc hl,de      ; times 128
  jr c,.room
  ld de,DEFDMA
  ld c,26        ; records to 0080h
  call dosCall

; Check each record, then copy its text
; on. C holds the form while it checks,
; E the text bytes in the record.

.rec:
  ld de,Fcb
  ld c,20        ; the next record
  call dosCall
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
  jp .not        ; a CR alone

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
  ld de,(OvLen)
  or a
  sbc hl,de      ; the room left
  sbc hl,bc      ; B is zero
  jp c,.room
  ld a,c
  or a
  jr z,.skip     ; no text here
  ld hl,DEFDMA
  ldir
  ld (OvLen),de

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
  ld hl,(OvLen)
  ld de,(Text)
  or a
  sbc hl,de
  ld (Len),hl
  ret            ; NC

; Enter the overlay with the text and
; the capacity to (0006h). A: the note
; for what it returns. A save request
; that fails enters it again.

run:
  ld a,(Mode)
  and 1          ; OMVIEW or OMEDIT


ovCall:
  ld hl,(Text)
  ld bc,(Len)
  ld de,(TxtCap)
  push ix
  ld (OvSp),sp
  call OvEntry

; The overlay returns here.

ovDone:
  ld (OvLen),bc
  ld hl,0
  add hl,sp
  ld sp,(OvSp)
  pop ix
  ld de,(OvSp)
  sbc hl,de      ; CY clear from add
  ld b,a         ; its status
  ld a,NBADR
  ret nz         ; SP moved
  ld a,b
  cp OSEDIT
  jr z,.edit
  jr nc,.bad     ; no such status
  add a,NSAME    ; or NCANC
  ld hl,(OvLen)
  ld de,(Len)
  sbc hl,de      ; CY clear from add
  ret z          ; the length kept

.bad:
  ld a,NBADR
  ret

; A save request only in edit mode and
; within the capacity.

.edit:
  ld a,(Mode)
  rra
  jr nc,.bad     ; viewing
  or a
  ld hl,(TxtCap)
  ld de,(OvLen)
  sbc hl,de
  jr c,.bad
  ld (Len),de    ; what it returned
  call store     ; CY: failed, shown
  ret nc         ; A: Saved
  ld a,OMMORE
  jr ovCall

; Z when container volume E is still
; the one with the id at HL, on drive
; A. Desc holds its descriptor.

known:
  push hl
  push af
  ld hl,Desc
  ld c,TN_DESC
  push ix
  call TEC_SVC   ; may change IX
  pop ix
  pop bc         ; B: the drive
  pop de         ; DE: the id
  sbc a,a
  ret nz         ; unreadable or gone
  ld a,(Desc+14)
  cp b
  ret nz         ; on another drive
  ld hl,Desc
  ld b,4

; Z when B bytes at HL and DE match.

same:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz same
  ret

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

OvName:   DB    "TCEDIT  OVL"
OvHdr:    DB    "TCE",OVVER
BuildId:  DW    0
  DW WsEnd
BuildLen: DW    0
