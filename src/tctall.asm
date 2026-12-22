; The panel in bands, included by
; tc.asm. Height says the panel's
; rows: 4 on the LCD, the display's
; rows in whole bands on a terminal.

; Build the panel in Scr four rows at
; a time and send each band down the
; display. The last band takes the
; note, remains or the volumes. A
; panel of one band is the LCD's.
; With Quick set by a move and the top
; as drawn last, only the bands of the
; cursor as it was and as it is go.

draw:
  call panLd     ; HL cursor, BC top
  ld a,(Quick)
  or a
  jr z,.all      ; every band
  sbc hl,bc
  ld a,l
  and $FC        ; NC
  ld (NewB),a    ; the new cursor's
  ld hl,(LastCur)
  sbc hl,bc
  ld a,l
  and $FC        ; NC
  ld (OldB),a    ; the old cursor's
  ld hl,(LastTop)
  sbc hl,bc
  jr z,.all
  xor a          ; the top moved
  ld (Quick),a

.all:
  ld h,b
  ld l,c         ; HL: the top file
  xor a          ; band 0

.band:
  ld (Band),a
  ld c,a
  ld a,(Quick)
  or a
  jr z,.draw     ; every band
  ld a,(OldB)
  cp c
  jr z,.draw
  ld a,(NewB)
  cp c
  jr z,.draw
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
  ld a,(Shown)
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

; The top and cursor drawn, after the
; sends, when no note shows, with A
; the last band's row. Quick lasts one
; draw, and one band keeps nothing.

.rec:
  or a
  ret z          ; one band
  xor a
  ld (Quick),a
  ld a,(Shown)
  cp NREAD
  ret nc         ; a note: all next
  call panLd
  ld (LastCur),hl
  ld (LastTop),bc
  ret

; Scr's four rows to the display's
; first four, or from row A.

lcdOut:
  xor a

bandOut:
  ld b,a
  ld c,4
  ld hl,Scr
  jp rowsOut
