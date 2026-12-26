; Open the source again. CY: A a note.

srcOpen:
  ld a,(Sd)
  ld hl,Nm
  call open
  ret nc
  ld a,NGONE
  ret z          ; no such file
  ld a,NREAD
  ret

; Make the copy. From here the other
; panel is read again.

tryMk:
  ld a,1
  ld (Touch),a
  call make
  jr nc,keep

; Name what is left: NAME.$$$ on row
; 2, Split name for any NAME.EXT. A
; failed search shows Check. On one
; volume NAME.$$$ goes first unless
; the rename began.

cpFail:
  push af
  call oneVol
  call z,drop
  xor a          ; Left, Tmp
  ld de,Left
  call leftOf
  ld a,(Repl)
  dec a
  jr z,kept1     ; its old file whole
  ld hl,DNm
  call seek
  jr c,kept1
  jr z,kept1
  pop af
  ld a,NSPLIT

; Note A, the DMA at 0080h again.

keep:
  push af

kept1:
  call dmaDef
  pop af
  ret

; NAME.$$$ made, then written in
; chunks read from the source. A: the
; copy's note. CY: it failed.

make:
  call mkTmp
  ret c

  ld hl,(Recs)
  ld (Todo),hl

.chunk:
  call take
  jr z,.seal     ; all written
  push bc
  ld e,20
  call io        ; from the source
  pop bc
  jr c,.rd
  ld e,21
  call io        ; to NAME.$$$
  jr nc,.chunk
  call wrNote
  push af
  call seal      ; what it can
  pop af         ; CY
  ret

; The source may be on that drive too:
; its reset comes after the close.

.rd:
  push af
  call seal
  pop af
  jp rdNote

.seal:
  call seal
  ld a,NWRIT
  ret c

; Both files from the start: each
; record of NAME.$$$ against the
; source, then both at their ends.

  call srcOpen
  ret c
  call tmpOpn
  ret c
  ld hl,(Recs)
  ld (Todo),hl

.part:
  call take
  jr z,.ends
  push bc
  ld e,20
  call io        ; source records
  pop bc
  call c,rdNote
  ret c
  ld hl,WsEnd

.cmp:
  push bc
  push hl
  call next      ; NAME.$$$'s record
  pop hl
  or a
  jr nz,.bad
  call sameRec   ; HL moves on 128
  jr nz,.bad
  pop bc
  dec bc
  ld a,b
  or c
  jr nz,.cmp
  jr .part

.bad:
  pop bc         ; A: a byte or result
  jp badCpy

.ends:
  call fcbRd     ; DMA still 0080h
  dec a
  ld a,NGONE
  scf
  ret nz         ; the source grew
  call next
  dec a
  ld a,NBAD
  scf
  ret nz         ; no end of file

; A replaced file goes now that its
; copy is whole. Its first entry was
; writable when Replace was asked, so a
; refusal comes after an entry went.
; The copy then stays, as after any
; delete that stops part way.

  ld hl,Repl
  ld a,(hl)
  or a
  jr z,.name
  inc (hl)       ; 2: its delete began
  ld hl,DNm
  call noFile    ; NC: or gone already
  ld a,NWRIT
  ret c

; NAME.$$$ becomes NAME.EXT, then
; neither may be left as it was.

.name:
  ld hl,Tmp
  ld de,DNm
  call swap
  ld a,NWRIT
  ret c
  ld a,NCOPY
  ret            ; NC

; Read IX's panel again, its marks and
; cursor found by name through WsEnd.
; A cursor whose name went goes to the
; first file, or with (Place) set keeps
; its place or the last file. A panel
; whose last read failed has no files
; to keep and tries again. An unread one
; reads when shown. With no files the
; name kept begins 0, which no name
; does.

renew:
  ld a,(ix+PSCN)
  or a
  ret z          ; unread
  rst panLd     ; A: 0 for no files
  ld (OldC),hl
  sbc hl,bc      ; CY is clear
  ld (Off),hl    ; the cursor's row
  add hl,bc
  ld de,WsEnd
  ld (NmEnd),de
  ld (de),a
  or a
  call nz,.put   ; the cursor's name
  ld hl,0

.save:
  call inCnt
  jr nc,.scan    ; every file seen
  push hl
  call markAt
  and (hl)
  pop hl
  push hl
  call nz,.put   ; a marked name
  pop hl
  inc hl
  jr .save

.put:
  call entAddr
  ld de,(NmEnd)
  rst name11
  ld (NmEnd),de
  ret

.scan:
  call scan
  ld a,(ix+PSCN)
  dec a
  ret nz         ; failed: no files
  ld hl,WsEnd+11

.mark:
  ld de,(NmEnd)
  rst subDE
  add hl,de
  jr nc,.cur     ; every name
  push hl
  ex de,hl
  call look
  jr c,.gone
  call markAt
  or (hl)
  ld (hl),a      ; marked again

.gone:
  pop hl
  ld de,11
  add hl,de
  jr .mark

.cur:
  ld de,WsEnd
  call look
  jr nc,.at      ; found by name
  ld a,(Place)
  or a
  ret z          ; the first
  rst panLd
  ret z          ; no files
  ld hl,(OldC)
  rst subDE
  add hl,de
  jr c,.at       ; its place
  ex de,hl
  dec hl         ; the last

.at:
  push hl
  ld de,(Off)
  rst subDE
  jr nc,.top
  ld hl,0

.top:
  ld b,h
  ld c,l         ; the same row
  pop hl
  jp panFix

; HL: the file IX lists named by the
; 11 bytes at DE, through the chains
; scan left. CY: none.

look:
  call findNm
  ld h,b
  ld l,c
  ret

; BC: up to (Room) of (Todo) records,
; taken from it. Z: none.

take:
  ld hl,(Todo)
  ld bc,(Room)
  or a
  sbc hl,bc
  jr nc,.part
  add hl,bc      ; the rest
  ld b,h
  ld c,l
  ld hl,0

.part:
  ld (Todo),hl
  ld a,b
  or c
  ret
