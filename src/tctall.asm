; The panel in bands, included by
; tc.asm. Height says the panel's
; rows: 4 on the LCD, the display's
; rows in whole bands on a terminal.

; Build the panel in Scr four rows at
; a time and send each band down the
; display. The last band takes the
; note, remains or the volumes. A
; panel of one band is the LCD's.
; Only the bands of the cursor as it
; was and as it is go, unless the top
; moved, a note shows or the panel is
; stale.

draw:
  ld a,(Shown)
  ld (NoteNo),a
  call panLd     ; HL cursor, BC top
  sbc hl,bc      ; NC from panLd
  ld a,l
  and $FC        ; NC
  ld (NewB),a    ; the cursor's band
  ld l,(ix+PLTOP)
  ld h,(ix+PLTOP+1)
  sbc hl,bc
  call nz,stale  ; the top moved
  ld (ix+PLTOP),c
  ld (ix+PLTOP+1),b
  ld a,(NoteNo)
  cp NREAD
  call nc,stale  ; a note: every band
  ld h,b
  ld l,c         ; HL: the top file
  xor a          ; band 0

.band:
  ld (Band),a
  ld c,a
  ld a,(ix+PBND)
  inc a
  jr z,.draw     ; every band
  and $FC
  cp c
  jr z,.draw     ; as it was
  ld a,(NewB)
  cp c
  jr z,.draw     ; as it is
  inc hl
  inc hl
  inc hl
  inc hl         ; past the band
  jr .next

.draw:
  push hl
  call clrScr
  pop hl         ; the band's file
  ld a,(ix+PCNT)
  or (ix+PCNT+1)
  jr nz,.files
  ld a,(Band)
  or a
  jr nz,.over    ; the note in band 0
  ld a,(ix+PSCN)    ; no rows: its note
  ld de,Scr+1
  call note
  jr .over

.files:
  ld de,Scr
  ld b,4

.row:
  push bc
  push hl
  push de
  call drawRow
  pop hl
  ld de,20
  add hl,de
  ex de,hl       ; the next row
  pop hl
  inc hl         ; the next file
  pop bc
  djnz .row

.over:
  push hl        ; the next band's
  ld a,(LastB)
  ld hl,Band
  cp (hl)
  jr nz,.send    ; not the last band
  or a
  jr z,.end      ; one band
  ld hl,Scr+40
  ld b,40
  call fill      ; rows for volumes

.end:
  ld a,(NoteNo)
  cp NREAD
  jr c,.ori
  ld hl,Scr+60
  ld b,20
  call fill
  ld de,Scr+61
  call note      ; on the bottom row
  call remains   ; any copy left
  jr .send

.ori:
  ld hl,LastB
  or (hl)        ; always when tall
  call nz,orient

.send:
  ld a,(Band)
  call bandOut
  pop hl

.next:
  ld a,(LastB)
  ld b,a
  ld a,(Band)
  cp b
  jr z,.rec      ; the last band sent
  add a,4
  jp .band

; The cursor's band kept, when no note
; shows: the next key takes one off,
; with every row.

.rec:
  ld a,(NoteNo)
  cp NREAD
  ret nc
  ld a,(NewB)
  ld (ix+PBND),a
  ret

; IX's rows on the screen are not its
; own: the next draw sends them all.

stale:
  ld (ix+PBND),$FF
  ret
