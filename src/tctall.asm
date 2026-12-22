; The panels in bands, included by
; tc.asm. Height says a panel's rows: 4
; on the LCD, the display's rows in
; whole bands on a terminal. A display
; of 40 columns or more shows both
; panels, each of 20 columns in the
; middle of its half, and Pan1's PCOL
; is 0 on any other.

; Each panel's first column, from the
; display's width.

cols:
  ld a,(Size)
  ld c,a
  sub 40
  ret c          ; both 0: one panel
  rrca
  rrca           ; 0 of 40, 10 of 80
  ld (Pan0+PCOL),a
  ld b,a
  ld a,c
  rrca           ; half the width on
  add a,b
  ld (Pan1+PCOL),a
  ret

; At the start, with both shown, the
; panel not active is read too. No list
; shows before both are read: until then
; no key is seen, and both panels keep
; the Reading that pick drew. IX: the
; active panel.

readTwo:
  ld a,(Pan1+PCOL)
  or a
  ret z          ; one panel
  call other
  call scan
  jp act

; Tab, Left and Right.

tabKey:
  ld a,(Active)
  xor 1          ; the other one
  jr goPan

leftKey:
  xor a          ; the left panel
  jr goPan

rightKey:
  ld a,1         ; the right panel

; Pick panel A with the arrows on both
; panels changed: bit 7 has each send
; its cursor's row and its volume. A
; panel that takes the other's place on
; the display sends every row.

goPan:
  ld c,a
  ld a,(Pan1+PCOL)
  sub 1          ; CY: one panel
  sbc a,a
  or $80         ; FFh for one, or 80h
  ld b,a
  ld hl,Pan0+PBND
  or (hl)
  ld (hl),a
  ld hl,Pan1+PBND
  ld a,b
  or (hl)
  ld (hl),a
  ld a,c
  jp pick

; Work under way: one, two then three
; chevrons to the panel the files go
; to, or dots for other work, in three
; cells of the active panel IX's volume
; row. A display of one panel has them
; in the row above, the LCD at the
; bottom row's end. The next note
; clears them. march steps on the first
; of 16 calls, one for each record, as
; the GLCD takes 20,000 to 34,000
; cycles. A delete, which reads none,
; steps for each file. Keeps IX.

march:
  ld hl,Calls
  ld a,(hl)
  inc (hl)
  and 15
  ret nz

step:
  ld a,(Step3)   ; any value at first
  dec a
  and 3
  jr nz,.n
  ld a,3

.n:
  ld (Step3),a
  ld c,a         ; 3, 2, 1
  ld b,0
  ld hl,Dots-1
  ld a,(Op)
  cp 2
  jr nc,.at      ; not a copy or move
  ld hl,ToRight-1
  ld a,(ix+PCOL)
  cp 20
  jr c,.at       ; to the right
  xor a
  sub c          ; NC: to the left
  ld c,a
  dec b
  ld hl,ToLeft+3

.at:
  add hl,bc

; Three cells from HL to their place.

cells:
  call isTerm
  jr z,.lcd
  ld a,(ix+PCOL)
  add a,17
  ld e,a
  ld a,(Size)
  cp 40
  ld a,(Height)
  sbc a,1        ; the last row
  ld d,a
  ld bc,3*256+TN_ROW
  jp TEC_SVC

.lcd:
  ld d,$E5       ; row 3, column 17
  ld bc,3*256+LCDDAT
  jp cgWrite

ToRight:  DB    ">>>"
NoStep:   DB    "   "      ; ToRight's too
Dots:     DB    "..."
ToLeft:   DB    "  <<<"
MarkTx:   DB    " ",'('+80h

; Build the panel in Scr four rows at
; a time and send each band down the
; display. The last band takes the
; note, remains or the volumes. A
; panel of one band is the LCD's.
; A terminal is sent only the cursor's
; row as it was, in PBND, and as it is,
; then the volumes, unless the top
; moved, a note shows or the panel is
; stale. The panel not active goes
; first, and only when its PBND has bit
; 7. Its cursor shows as "-".

draw:
  ld a,(Pan1+PCOL)
  or a
  jr z,.one      ; one panel
  call other
  bit 7,(ix+PBND)
  jr z,.act      ; nothing changed
  ld a,'-'
  ld (PanCh),a   ; its cursor
  xor a          ; no note there
  call .pan
  ld a,'>'
  ld (PanCh),a

.act:
  call act

.one:
  ld a,(Shown)

.pan:
  ld (NoteNo),a
  cp NREAD
  call nc,stale  ; a note: every band
  call panLd     ; HL cursor, BC top
  call z,stale   ; no files: a note
  sbc hl,bc      ; NC from panLd
  ld a,l
  ld (NewR),a    ; the cursor's row
  ld l,(ix+PLTOP)
  ld h,(ix+PLTOP+1)
  sbc hl,bc
  call nz,stale  ; the top moved
  ld (ix+PLTOP),c
  ld (ix+PLTOP+1),b
  ld h,b
  ld l,c         ; HL: the top file
  ld a,(ix+PBND)
  inc a
  jr z,.band     ; A 0: every band
  dec a
  and $7F
  call .cur      ; as it was
  ld a,(NewR)
  ld (ix+PBND),a
  call .cur      ; as it is

; The last two rows, with IX's volume
; or both.

  call clrScr
  call volRow1
  ld a,(LastB)
  add a,2
  ld b,a
  ld c,2
  ld hl,Scr+40
  jp panOut

; Row A of IX's files.

.cur:
  ld (Band),a
  call clrScr
  call panLd
  ld a,(Band)
  ld l,a
  ld h,0
  add hl,bc
  ld de,Scr
  call drawRow
  ld a,(Band)
  jp rowOut

.band:
  ld (Band),a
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
  call nz,volRow1

.send:
  ld a,(Band)
  call bandOut
  pop hl
  ld bc,(Band)   ; B: LastB
  ld a,c
  cp b
  jr z,.rec      ; the last band sent
  add a,4
  jp .band

; The cursor's row kept, when no note
; shows: the next key takes one off,
; with every row.

.rec:
  ld a,(Term)
  or a
  ret z          ; the LCD: its band
  ld a,(NoteNo)
  cp NREAD
  ret nc
  ld a,(NewR)
  ld (ix+PBND),a
  ret

; IX's rows on the screen are not its
; own: the next draw sends them all.

stale:
  ld (ix+PBND),$FF
  ret

; The bottom row: both volumes, or with
; both panels shown IX's own, with an
; arrow when it is active.

volRow1:
  ld a,(Pan1+PCOL)
  or a
  jp z,orient
  push ix
  pop hl
  ld de,Scr+60
  ld a,(PanCh)
  cp '>'
  jp volArr

; The orientation: the left volume at
; the left of the bottom row, the right
; at its right, the arrow on the
; active one. Two long names take the
; bottom two rows.

orient:
  ld a,(Active)
  or a
  ld hl,Pan0
  ld de,VolL
  call volArr
  ld (LenL),a
  ld a,(Active)
  dec a
  ld hl,Pan1
  ld de,VolR
  call volArr
  ld c,a         ; right's length
  ld a,(LenL)
  add a,c
  ld hl,Scr+60
  ld b,20
  cp 21
  jr c,.rows     ; one row holds both
  ld hl,Scr+40
  ld b,40

.rows:
  push hl
  call fill
  pop de         ; the left one's row
  ld hl,VolL
  push bc
  ld a,(LenL)
  ld c,a
  ldir           ; B is zero
  pop bc         ; C: right's length
  ld hl,Scr+80
  or a
  sbc hl,bc
  ex de,hl       ; right-aligned
  ld hl,VolR
  ldir
  ret

; Marker A, drive and trimmed label of
; panel HL at DE. Returns A its length.
; volArr: the arrow for Z, else space,
; and on a terminal the number of files
; marked after the label.

volArr:
  ld c,LCDARR
  jr z,.mark
  ld c,SPACE

.mark:
  ld a,(Term)
  or a
  ld a,c
  jr z,volName   ; the LCD
  push hl
  call volName
  add hl,de      ; past the label
  ex (sp),hl     ; the panel
  push de
  call marked
  pop bc         ; the start
  pop de         ; the end
  jr z,.len      ; none
  push bc
  push hl
  ld hl,MarkTx
  call text
  pop hl
  call numL
  ld a,')'
  ld (de),a
  inc de
  pop bc

.len:
  ld a,e
  sub c
  ret

volName:
  push de
  ld (de),a
  inc de
  ld a,(hl)      ; PDRV
  call drvAt
  ld bc,PLBL
  add hl,bc
  call name11
  ex de,hl
  ld b,11
  ld a,SPACE

.trim:
  dec hl
  cp (hl)
  jr nz,.end
  djnz .trim
  dec hl

.end:
  inc hl
  pop de         ; the start
  or a
  sbc hl,de
  ld a,l
  ret
