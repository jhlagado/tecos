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
  ld hl,Pan0+PBND
  set 7,(hl)
  ld hl,Pan1+PBND
  set 7,(hl)
  call pick
  ld a,(Pan1+PCOL)
  or a
  ret nz
  jp stale       ; one panel's place

; Work under way: one, two then three
; chevrons to the panel the files go
; to, or dots for other work, in three
; cells of the active panel IX's volume
; row. They are beside a single panel at
; 32 columns and in the bottom row of
; the GLCD and the LCD. opEnd clears
; them. march steps on the first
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
  jr cells

; The three cells blank: no work.

idle:
  ld hl,NoStep

; Three cells from HL to their place.

cells:
  rst isTerm
  jr z,.lcd
  ld de,7*256+17    ; the GLCD
  ld a,(Size)
  cp 32
  jr c,.put
  ld de,21       ; beside one panel
  cp 40
  jr c,.put
  ld a,(ix+PCOL)
  add a,17       ; the volume row
  ld e,a

.put:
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

; The LCD: four rows of files, the last
; under a note or the volumes, or the
; last two.

draw:
  rst isTerm
  jr nz,.term
  rst panLd
  ld h,b
  ld l,c
  call .four
  ld a,(Shown)
  cp NREAD
  jr nc,.lcdNt
  or a
  call nz,orient
  jr .lcd

.lcdNt:
  call .note

.lcd:
  xor a
  jp bandOut

; A terminal: each panel has its volume
; on row 0, files below it and notes on
; the bottom row, else the key bar's.
; They go four rows at a time. Only the
; cursor's row as it was, in PBND, and
; as it is go, then the volume, unless
; the top moved, a note shows or the
; panel is stale. The panel not active
; goes first, and only when its PBND has
; bit 7. Its cursor shows as "-".

.term:
  call bar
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
  rst panLd     ; HL cursor, BC top
  call z,stale   ; no files: a note
  sbc hl,bc      ; CY is clear
  ld a,l
  ld (NewR),a    ; the cursor's row
  ld l,(ix+PLTOP)
  ld h,(ix+PLTOP+1)
  sbc hl,bc      ; CY is clear
  call nz,stale  ; the top moved
  ld (ix+PLTOP),c
  ld (ix+PLTOP+1),b
  ld h,b
  ld l,c         ; HL: the top file
  ld a,(ix+PBND)
  inc a
  jr z,.all
  dec a
  and $7F
  call .cur      ; as it was
  ld a,(NewR)
  ld (ix+PBND),a
  call .cur      ; as it is
  call topRow
  xor a
  jp rowOut

; Row A of IX's files.

.cur:
  ld (Band),a
  rst panLd
  ld a,(Band)
  ld l,a
  ld h,0
  add hl,bc
  call clrScr    ; DE: Scr
  call drawRow
  ld a,(Band)
  inc a          ; under the volume
  jp rowOut

; Every row, A 0. The first is no file's
; and takes the volume.

.all:
  dec hl

.band:
  ld (Band),a
  call .four
  push hl        ; the next band's
  ld a,(Band)
  or a
  call z,topRow
  ld a,(Band)
  ld hl,LastB
  cp (hl)
  ld c,4
  jr nz,.send
  dec c          ; the bar's row stays
  ld a,(NoteNo)
  cp NREAD
  jr c,.send
  call .note
  ld c,4

.send:
  ld a,(Band)
  call scrTo
  pop hl
  ld bc,(Band)   ; B: LastB
  ld a,c
  cp b
  jr z,.rec      ; the last band sent
  add a,4
  jr .band

; The cursor's row kept, when no note
; shows: the next key takes one off,
; with every row.

.rec:
  ld a,(NoteNo)
  cp NREAD
  ret nc
  ld a,(NewR)
  ld (ix+PBND),a
  ret

; Note A on Scr's last row, with any
; copy left above it.

.note:
  ld hl,Scr+60
  call fill20
  ld de,Scr+61
  call note
  jp remains

; Scr: the four files from HL, HL past
; them. With no files the panel's note
; is where the first would be: on row 0
; for file 0, row 1 for file -1.

.four:
  call clrScr
  ld b,4
  ld a,(ix+PCNT)
  or (ix+PCNT+1)
  jr z,.none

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
  ret

.none:
  ld de,Scr+21
  ld a,l
  inc a
  jr z,.read
  dec a
  ret nz         ; a later band
  ld de,Scr+1

.read:
  push hl
  ld a,(ix+PSCN)
  call note
  pop hl
  ld l,1         ; neither again
  ret

; The bottom row of a terminal, sent
; when it is not there: the function
; keys on the VDP, or blank for a note
; and on the GLCD.

bar:
  ld hl,BarOn
  ld a,(Shown)
  cp NREAD
  sbc a,a
  jr z,.put      ; a note
  cp (hl)
  ret z          ; still there

.put:
  ld (hl),a
  push af
  call clrScr
  pop af
  jr z,.send     ; Z: a note
  ld a,(Size)
  cp 32
  jr c,.send     ; the GLCD
  ld hl,Bar2     ; two letters
  ld bc,10*256+'1'
  cp 41
  jr c,.key
  ld hl,BarWd    ; or words
  ld de,Scr+10

.key:
  ld a,c
  ld (de),a
  inc de
  inc c
  cp '9'
  jr nz,.word
  ld c,'0'

.word:
  call text      ; keeps BC
  ld a,(Size)
  cp 40
  jr nc,.gap
  dec de         ; one at 32 columns
  ld a,SPACE
  ld (de),a

.gap:
  inc de
  djnz .key

.send:
  ld de,(Size)
  dec d          ; the last row
  jp rowAll

Bar2:     DB    "H",'e'+80h,"R",'e'+80h
  DB "V",'u'+80h,"E",'d'+80h
  DB "C",'p'+80h,"M",'v'+80h
  DB "V",'o'+80h,"D",'e'+80h
  DB "I",'n'+80h,"Q",'t'+80h
BarWd:    DB    "Hel",'p'+80h
  DB "Renam",'e'+80h
  DB "Vie",'w'+80h
  DB "Edi",'t'+80h
  DB "Cop",'y'+80h
  DB "Mov",'e'+80h
  DB "Vo",'l'+80h
  DB "De",'l'+80h
  DB "Inf",'o'+80h
  DB "Qui",'t'+80h

; Row 0 of a terminal: IX's volume over
; the names, from column 2, reversed
; when it is active. One panel has both,
; the left there and the right at the
; right, with the one not active cut
; when they do not fit.

topRow:
  ld hl,Scr
  call fill20    ; a file's row
  ld a,(Pan1+PCOL)
  or a
  jr z,.both
  push ix
  pop hl
  ld de,Scr+1
  ld a,(PanCh)
  cp '>'
  jp volArr

.both:
  call twoVol
  ld a,21        ; less its space
  sub c
  ld e,a         ; the right's start
  ld a,(Active)
  or a
  jr nz,.at      ; over the left's end
  ld a,(LenL)
  inc a          ; from column 1
  cp e
  jr c,.at
  ld e,a         ; cut to what is left

.at:
  ld d,0
  push de
  ld a,(LenL)
  ld c,a
  ld b,d
  ld de,Scr+1
  ld hl,VolL
  ldir
  pop hl
  ld a,20
  sub l
  ret z          ; no room at all
  ld c,a
  ld de,Scr
  add hl,de
  ld de,VolR+1   ; not its space
  jr toHL

; VolR's BC bytes to HL, or DE's.

volRAt:
  ld de,VolR

toHL:
  ex de,hl
  ldir
  ret

; Both volumes in VolL and VolR with the
; active one's sign, their lengths in
; (LenL) and C.

twoVol:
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
  ld c,a
  ret

; The LCD's orientation: the left volume
; at the left of the bottom row, the
; right at its right. Two long names
; take the bottom two rows.

orient:
  call twoVol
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
  sbc hl,bc      ; right-aligned
  jr volRAt

; Marker A, drive and trimmed label of
; panel HL at DE. Returns A its length.
; volArr: the arrow for Z, else space.
; On a terminal a space, the label
; reversed for Z and the number of files
; marked. 20 cells have no room for the
; last ")".

volArr:
  ld c,LCDARR
  jr z,.mark
  ld c,SPACE

.mark:
  rst isTerm
  ld a,c
  jr z,volName   ; the LCD
  push hl
  push bc
  ld a,SPACE
  call volName
  pop bc
  add hl,de      ; past the label
  bit 6,c        ; LCDARR has it
  jr z,.plain
  push hl
  ld b,a
  dec b          ; not the space

.rev:
  dec hl
  set 7,(hl)
  djnz .rev
  pop hl

.plain:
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
  pop bc
  ld a,e
  sub c
  cp 19
  ret z
  ld a,')'
  ld (de),a
  inc de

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
  rst name11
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
  rst subDE
  ld a,l
  ret
