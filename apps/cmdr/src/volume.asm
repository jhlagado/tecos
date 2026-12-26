; CMDR's volume picker, included by
; cmdr.asm. F7 lists the card's volumes
; with their drives, the cursor on the
; active panel's. Up, Down and Ctrl with
; them move, Enter takes one, Escape
; or F7 leaves both panels as they
; were. A volume on a drive is shown
; from that drive. Another goes on the
; first free drive from B: that takes
; it, or, asked first, in place of a
; listed volume on a drive other than
; A:, CMDR's own or the other panel's.
; The list lives where a file's text
; loads and lasts until F7 returns.

volKey:
  ld a,(Height)
  ld (Page),a    ; the picker's page
  xor a          ; from the first

; Each row 16 bytes: the descriptor's
; flags, drive or FFh, a reserved byte
; and label. Rows stop at the
; first refusal, or at (0006h). A
; refusal is the end or a failed read:
; the ABI does not say which.

.desc:
  ld (DescIx),a
  call volRow
  push hl
  ld de,16
  add hl,de
  ex de,hl       ; DE: the row's end
  ld hl,(BDOS+1)
  rst subDE
  pop de         ; DE: the row
  ld a,NROOM
  jr c,.end      ; no room for it
  push de
  call getDesc
  pop de
  ld a,NREAD
  jr c,.end      ; the last, or unread
  ld hl,Desc+13
  ld bc,14
  ldir           ; flags to label
  ld a,(DescIx)
  inc a
  jr .desc       ; at most 127

; A: the note for an empty list.

.end:
  ld hl,DescIx
  ld e,(hl)      ; the count
  inc e
  dec e
  jp z,.note     ; none listed
  ld d,0
  ld (VList+PCNT),de
  ld a,(ix+PIDX)
  cp e
  jr c,.cur      ; listed
  xor a

.cur:
  ld l,a
  ld h,d
  push hl
  call listBox
  pop hl
  call panAt     ; in view

.loop:
  call drawPick
  call getKey
  cp CR
  jr z,.take
  cp ESC
  jr z,act       ; cancelled
  cp KVOL
  jr z,act       ; F7 again
  ld hl,MoveTab
  call keyIn
  jr .loop

; Volume (VList+PCUR) for the active
; panel: afresh from the card, then
; shown from its drive, a free one or
; a replaced one. Its own does nothing.

.take:
  call act
  ld a,(VList+PCUR)
  ld (DescIx),a
  cp (ix+PIDX)
  ret z          ; already here
  call getDesc
  ld a,NREAD
  jr c,.note
  ld a,(Desc+14)
  cp 4
  jr c,.put      ; on drive A
  call free
  jr nc,.new     ; on a free drive
  call victim
  ld a,NNODRV
  jr c,.note     ; nowhere to go
  call confirm
  ld a,NCANC
  jr c,.note
  call mount
  ld a,NMAP
  jr c,.note     ; the drive kept

; The ROM logs the BDOS's current drive
; in again after its mount and keeps no
; error from that.

.new:
  ld a,(Tgt)
  call reset     ; log in again next
  ld a,(Tgt)

.put:
  call setPan
  xor a
  ld (Pend),a    ; drop split rename
  ld (ix+PSCN),a
  ld a,(Active)
  jp pick        ; read it

; Every way out of the picker passes
; act, which undoes its page.

.note:
  ld (Shown),a

; IX: the active panel's record, and
; the page the panels move by.

act:
  call pgSet     ; the picker's undone
  ld a,(Active)

; IX: panel A's record. Keeps A.

panA:
  ld ix,Pan0
  or a
  ret z
  ld ix,Pan1
  ret

; HL: the row of volume A.

volRow:
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld de,VolTab
  add hl,de
  ret

; Describe volume (DescIx) into Desc.
; CY: past the last, or unread.

getDesc:
  ld a,(DescIx)
  ld e,a

; The same for volume E.

descE:
  ld hl,Desc
  ld c,TN_DESC

; Service C, which may change IX, with
; IX kept.

svcIX:
  push ix
  call TEC_SVC
  pop ix
  ret

; Mount volume (DescIx) on drive B:
; to D: in turn, each with no listed
; volume and empty by the BIOS. NC:
; mounted on (Tgt).

free:
  ld a,1

.try:
  ld (Tgt),a
  call held
  jr z,.next     ; a listed volume
  call probe
  jr nz,.next    ; a volume not listed
  call mount
  ret nc

.next:
  ld a,(Tgt)
  inc a
  cp 4
  jr nz,.try
  scf
  ret

; Volume (DescIx) on drive (Tgt). CY:
; refused, the drive as it was. The ROM
; also refuses when it cannot log in
; the volume it has just mounted. Its
; descriptor tells the two apart, and
; that one is mounted, for the panel's
; own read to try again.

mount:
  ld a,(Tgt)
  ld b,a
  ld a,(DescIx)
  ld e,a
  ld c,TN_MOUNT
  call svcIX
  ret nc
  call getDesc
  ret c
  ld a,(Tgt)
  ld hl,Desc+14  ; its drive
  cp (hl)
  ret z          ; NC: mounted
  scf
  ret

; NZ if occupied. Bind the default
; before BIOS SELDSK so we know which
; drive to restore. Resetting all
; drives would lose BDOS 28 on each.

probe:
  ld c,25
  call dosCall
  push af
  ld e,a
  ld c,14        ; bind default
  call dosCall
  or a
  jr nz,.fail
  ld a,(Tgt)
  call .sel
  ld a,h
  or l
  jr z,.empty    ; binding unchanged
  pop af
  call .sel      ; restore default
  or 1           ; NZ: occupied
  ret

.empty:
  pop bc
  ret            ; Z

.fail:
  pop af
  call reset     ; failed login
  or 1           ; no free slot
  ret

.sel:
  ld c,a
  ld de,24       ; SELDSK
  jp bios

; A drive whose volume may be replaced:
; the active panel's, else B: to D:.
; NC: (Tgt) the drive, HL its row's
; drive.

victim:
  ld a,(ix+PDRV)
  call fair
  ret nc
  ld a,1

.try:
  call fair
  ret nc
  ld a,(Tgt)
  inc a
  cp 4
  jr nz,.try
  scf
  ret

; NC when drive A, now (Tgt), holds a
; listed volume, HL its row's drive,
; and is not
; A:, CMDR's or the other panel's.

fair:
  ld (Tgt),a
  ld c,a
  or a
  jr z,.no       ; A: the system's
  ld a,(ExeDrv)
  cp c
  jr z,.no       ; CMDR's own volume
  call other
  ld b,(ix+PDRV)
  call act
  ld a,b
  cp c
  jr z,.no       ; the other panel's
  ld a,c
  call held
  ret z          ; NC from its cp

.no:
  scf
  ret

; Z when a listed volume is on drive
; (Tgt), HL its row's drive.

held:
  ld a,(Tgt)
  ld c,a
  ld a,(VList+PCNT)
  ld b,a
  ld hl,VolTab+1
  ld de,16

.row:
  ld a,(hl)
  cp c
  ret z
  add hl,de
  djnz .row
  ret            ; NZ from cp

; Ask before volume (DescIx) replaces
; the one whose row's drive is at HL,
; on drive (Tgt). NC: Enter,
; CY: Escape.

confirm:
  push hl
  xor a
  ld (BarOn),a   ; clear list on draw
  call clrScr
  ld hl,ReplTx
  inc de
  call text      ; Replace
  ld a,(Tgt)
  call drvAt
  pop hl
  inc hl
  inc hl         ; its label
  ld de,Scr+22
  rst name11
  ld hl,WithTx
  ld de,Scr+41
  call text      ; with
  ld hl,Desc+16
  rst name11

; Shared by remount and delete.

askKey:
  call entRow

.key:
  call getKey
  cp CR
  ret z          ; NC
  cp ESC
  jr nz,.key
  scf
  ret

; Help and F7 share the list column.

listBox:
  call modal
  ld ix,VList
  ld (ix+PCOL),a
  ret

; One row per volume. Clear unused
; rows too when the list scrolls.

drawPick:
  ld b,0

.row:
  push bc
  call clrScr
  pop bc
  push bc
  ld a,(VList+PTOP)
  add a,b
  call pickRow
  pop af         ; screen row
  push af
  call rowOut
  pop bc
  inc b
  ld a,(Height)
  cp b
  jr nz,.row
  ret

; Row DE for volume A: the arrow,
; its drive, its label and a tag, this
; panel's side or read-only.

pickRow:
  ld hl,VList+PCNT
  cp (hl)
  ret nc         ; past the last
  ld c,a
  ld a,(VList+PCUR)
  cp c
  ld a,SPACE
  jr nz,.ptr
  ld a,LCDARR    ; the current volume

.ptr:
  ld (de),a
  inc de
  push de
  ld a,c
  call volRow
  pop de
  ld b,(hl)      ; its flags
  inc hl
  ld a,(hl)      ; its drive
  inc hl
  inc hl
  push de
  cp 4
  call c,drvAt   ; else on no drive
  pop de
  inc de
  inc de
  push bc
  rst name11
  pop bc
  inc de         ; the gap
  ld a,(Pan0+PIDX)
  cp c
  ld a,(Pan1+PIDX)
  jr nz,.right
  cp c
  ld hl,BothTx
  jr z,.tag
  ld hl,Tags
  jr .tag

.right:
  cp c
  ld hl,Tags+4
  jr z,.tag
  bit 0,b
  ret z          ; writable
  ld hl,Tags+9

.tag:
  jp text

ReplTx:   DB    "Replace",SPACE+80h
WithTx:   DB    "with",SPACE+80h
EntTx:    DB    "Enter yes  Esc n"
  DB 'o'+80h
BothTx:   DB    "Bot",'h'+80h
Tags:     DB    "Lef",'t'+80h
  DB "Righ",'t'+80h
  DB "r/",'o'+80h
