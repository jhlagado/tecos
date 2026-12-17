; TC's editor loader, included by
; tc.asm. F3 views and F4 edits the
; current file through TCEDIT.OVL,
; loaded at WsEnd from the drive and
; user TC came from. This step passes
; the file's name as scratch text and
; discards what comes back.

f3Key:
  xor a          ; OMVIEW
  jr edit

f4Key:
  ld a,OMEDIT

; Load and enter the overlay in mode A,
; then give DMA, user and glyphs back
; and show a note on the bottom row.

edit:
  ld (Mode),a
  call panLd
  ld a,d
  or e
  ret z          ; no current file
  call load      ; CY: A its note
  call nc,run    ; A: the result's note
  ld (Shown),a
  ld de,DEFDMA
  ld c,26
  call dosCall
  call user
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
  ld hl,Desc
  ld c,TN_DESC
  push ix
  call TEC_SVC   ; may change IX
  pop ix
  jr c,.none     ; gone or unreadable
  ld hl,Desc
  ld de,ExeId
  ld b,4
  call same
  jr nz,.none    ; another volume
  ld a,(ExeDrv)
  ld hl,Desc+14
  cp (hl)
  jr nz,.none    ; on another drive
  ld hl,Fcb
  inc a
  ld (hl),a      ; TC's drive
  inc hl
  ex de,hl
  ld hl,OvName
  ld bc,11
  ldir
  ex de,hl
  ld b,24
  call zero      ; EX to R2
  ld de,Fcb
  ld c,15        ; open
  call dosCall
  inc a
  jr nz,.size
  or h           ; H: a disk error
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
  ld de,Fcb
  ld c,35        ; records
  call dosCall
  ld a,h
  or a
  jr nz,.disk
  ld hl,(Fcb+33)
  ld a,(Fcb+35)
  or a
  jr nz,.room    ; 8 MB or more
  ld a,h
  cp 2
  jr nc,.room    ; 64K or more
  or l
  jr z,.bad      ; empty
  ld (Recs),hl
  ld d,l
  ld e,0
  srl h
  rr d
  rr e           ; DE: records * 128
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
  ld b,OHSUM       ; include exact length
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

; The current file's name as text at
; (Text), then enter the overlay with
; the capacity to (0006h). A: the note
; for what it returns.

run:
  call panLd
  call entAddr   ; its entry
  ld de,(Text)
  call nameAt
  ex de,hl
  ld de,(Text)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld (Len),bc
  ld hl,(BDOS+1)
  sbc hl,de
  ex de,hl       ; DE: the capacity
  ld (TxtCap),de
  ld a,(Mode)
  push ix
  ld (OvSp),sp
  call OvEntry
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

; Changed only in edit mode and within
; the capacity. Nothing is saved yet.

.edit:
  ld a,(Mode)
  or a
  jr z,.bad
  ld hl,(TxtCap)
  ld de,(OvLen)
  sbc hl,de
  jr c,.bad
  ld a,NSAVE
  ret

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
