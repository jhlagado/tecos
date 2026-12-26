; Function E, 20 reading the source or
; 21 writing NAME.$$$, for BC records
; from WsEnd. CY: A its result, with no
; drive reset, for rdNote after a read.

io:
  ld hl,WsEnd

.rec:
  push bc
  push de
  push hl
  ex de,hl
  call dmaSet    ; DMA at the record
  call march
  pop hl
  pop de
  push de
  push hl
  ld c,e
  ld de,Fcb
  bit 0,c
  jr z,.do       ; 20
  ld de,Dst

.do:
  call dosCall
  pop hl
  ld bc,128
  add hl,bc
  pop de
  pop bc
  cp 1
  ccf
  ret c          ; not 0
  dec bc
  ld a,b
  or c
  jr nz,.rec
  ret            ; NC from or

; Source read result A: 1 the end
; early, else a disk error, its drive
; reset. Keeps CY.

rdNote:
  dec a
  ld a,NGONE
  scf
  ret z
  ld a,(Sd)
  call reset     ; log in again next
  ld a,NREAD
  scf
  ret

; NAME.$$$'s next record to 0080h. A:
; its result.

next:
  ld c,20

; Read NAME.$$$ to 0080h using C,
; sequentially or at its random record.

readTmp:
  push bc
  call dmaDef
  call march
  pop bc

; Function C on Dst.

dstDo:
  ld de,Dst

; Function C on FCB DE. CY: A is FFh.
; CY and NZ: a disk error, H, which may
; have stopped a login part way. The
; BDOS then keeps the drive logged in
; with used blocks free, so it is reset
; here to log in again. Every call that
; can log a drive in comes this way or
; resets the drive itself.

diskDo:
  push de
  call dosCall
  pop de
  ret nc
  inc h
  dec h          ; keeps CY
  ret z          ; none, or no error
  push hl
  push af
  ld a,(de)
  dec a          ; the FCB's drive
  call reset
  pop af
  pop hl
  ret

; Write the record at the DMA to Dst.
; Its make logged the drive in. A reset
; before the close would lose the
; blocks its entry does not name yet.

dstWr:
  ld c,21
  ld de,Dst
  jp dosCall

; Delete the file named at HL on Dd.

dstDel:
  call dstFcb
  ld c,19
  jr dirDo

; Rename the name in Dst to HL's.

renTo:
  ld de,Dst+17
  rst name11
  ld c,23

; Function C on Dst, a delete or a
; rename. CY: A the BDOS's error, 0
; for no such file and 3 a read-only
; file. Any but 0 comes with NZ, after
; flushing what was written.

dirDo:
  call dstDo
  ld a,h         ; H: the error
  ret nc         ; done
  ret z          ; no such file
  push af
  call flush     ; entries changed
  pop af
  ret

; Open the source again, not a file
; marked read-only. CY: A a note.

srcRW:
  call srcOpen
  ret c

; CY and A NRO: the open file is
; read-only.

roFile:
  ld a,(Fcb+9)
  rla            ; its T1
  ld a,NRO
  ret

; (Src)'s name to Nm. HL: its entry's
; end record.

srcNm:
  call srcEnt
  ld de,Nm
  rst name11
  ret

; Delete the file named at HL on Dd if
; it is there. CY: A dirDo's error.

noFile:
  call dstDel
  ret nz         ; done, or an error
  or a           ; NC: no such file
  ret

; Function C on Dd for name HL alone:
; open, make. CY: FFh.

nameDo:
  push bc
  call dstFcb
  pop bc
  jr dstDo

; Open NAME.$$$. CY: A NBAD.

tmpOpn:
  ld hl,Tmp
  ld c,15
  call nameDo
  ld a,NBAD
  ret

; The note for write result A: 1 or 2
; full, 3 and up a disk error. CY.

wrNote:
  cp 3
  jr c,.full
  ld a,3

.full:
  add a,NDIRF-1  ; NDIRF NFULL NWRIT
  scf
  ret

; The open source's records to (Recs).
; CY: A a note when they cannot be
; read, differ from the listed end at
; HL or pass a 16-bit count.

sizeAt:
  push hl
  call count
  ld (Recs),hl
  pop hl
  ld a,NREAD
  ret c
  ld de,Fcb+33
  ld b,3
  call same
  ld a,NGONE
  scf
  ret nz         ; another size

; CY and A NBIG when the open file has
; 65,536 records or more, past the
; 16-bit counts kept here.

big:
  ld a,(Fcb+35)
  add a,$FF      ; CY: not zero
  ld a,NBIG
  ret

; Close NAME.$$$, then flush. CY: one
; failed.

seal:
  ld c,16
  call dstDo
  ret c

flush:
  ld e,0
  ld c,48
  jp dosCall

; Search drive Dd for name HL, any
; extent, with the DMA at 0080h. CY: a
; disk error, A NREAD and the drive
; reset. NC and Z: none, NZ: found,
; B its entry at 0080h, 0 to 3.

seek:
  push hl
  call dmaDef    ; entries at 0080h
  pop hl
  call dstFcb
  ld a,'?'
  ld (Dst+12),a
  ld c,17
  call dstDo
  jr c,.ff
  ld b,a
  or 1           ; NZ, NC
  ret

.ff:
  ld a,NREAD
  ret nz         ; a disk error
  ccf            ; Z, NC: none
  ret

; Dst on the other drive with name HL
; and the rest zero.

dstFcb:
  ld de,Dst
  ld a,(Dd)

; FCB DE the same on drive A.

mkFcb:
  inc a
  ld (de),a
  inc de
  rst name11
  ex de,hl
  ld b,24
  jp zero

; CY for software write protection.
; Keep the entry mask too. BDOS 37
; clears a bit on a failed scan.

softRO:
  ld a,(ix+PDRV)

; The same for drive A.

softA:
  push af
  ld c,29
  call dosCall
  ld hl,InitRO
  or (hl)
  pop bc         ; B: the drive
  inc b

.bit:
  rrca
  djnz .bit
  ret

; Z when IX's volume is still there.

ident:
  ld e,(ix+PIDX)
  push ix
  pop hl
  ld bc,PID
  add hl,bc
  ld a,(ix+PDRV)
  jp known

; IX: the inactive panel's record.

other:
  ld a,(Active)
  xor 1
  jp panA

; Rows 2 and 1 name what Left and
; Left1 say is left, and a batch's
; count ends row 3. Each holds the
; drive + 1 in bits 0 to 4 and its
; label in bits 5 and 6, in RoleTx's
; order from Left: Left and New name
; Tmp, Old and Kept Nm. Bit 7: Check,
; its search failed.

remains:
  ld a,(Bat)
  or a
  call nz,tally1
  ld a,(Left1)
  ld de,Scr+20
  call .slot
  ld a,(Left)
  ld de,Scr+40

.slot:
  or a
  ret z          ; nothing
  ld c,a
  ld h,d
  ld l,e
  call fill20
  ld hl,Tmp
  bit 5,c
  jr z,.nm
  ld hl,Nm

.nm:
  ld a,c
  and $1F
  dec a
  ld b,a         ; B: the drive
  ld a,c
  rlca
  rlca
  rlca
  and 7
  cp 4
  jr c,.role
  ld a,4         ; Check

.role:
  inc a          ; from Left
  jp roleAt

; (Did)/(Total) at row 3's end, or on a
; terminal before its last cell, which
; is noMark's.

tally1:
  ld hl,(Total)
  ld c,0
  ld de,Scr+80
  rst isTerm
  jr z,.put
  dec de

.put:
  call putNum
  dec de
  ld a,'/'
  ld (de),a
  ld hl,(Did)
  jp putNum

; Slot DE names what a search on Dd
; finds for label A: Tmp for Left and
; New, Nm for Kept and Old. NZ: found,
; or Check when the search failed.

leftOf:
  push de
  push af
  ld hl,Tmp
  bit 5,a
  jr z,.seek
  ld hl,Nm

.seek:
  call seek      ; CY failed, NZ found
  pop bc         ; B: the label
  pop de
  jr c,.chk
  ld a,0
  jr z,.put      ; not there
  jr .drv

.chk:
  set 7,b

.drv:
  ld a,(Dd)
  inc a
  or b

.put:
  ld (de),a
  or a
  ret

; Each text ends at a byte with bit 7
; set, for text and textA.

OnTx:     DB    "on ",SPACE+80h
DelAsk:   DB    "Y yes  N n",'o'+80h
AllTx:    DB    "  A al",'l'+80h
DelOneTx: DB    "1 fil",'e'+80h
FirstTx:  DB    "First",SPACE+80h
Verbs:    DB    "Cop",'y'+80h
  DB "Mov",'e'+80h
  DB "Delet",'e'+80h
  DB "Renam",'e'+80h
Files:    DB    " file",'s'+80h
