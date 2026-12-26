; The panels in bands, included by
; cmdr.asm. Height says a panel's rows: 4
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

; Before each wait for a key: no block.
; The LCD's goes only if it is on.

rest:
  rst isTerm
  jr nz,noMark
  ld hl,Calls
  bit 3,(hl)
  ret z
  res 3,(hl)
  jr noMark

; Work under way: one block flashes in
; the last cell of a terminal's bottom
; row, which nothing else uses. On the
; LCD its cursor flashes under it.
; step turns it over as each file starts
; and march after every 8 records. Keeps
; IX.

step:
  ld hl,Calls
  ld a,(hl)
  and $F8        ; the turn is now
  ld (hl),a

march:
  ld hl,Calls
  dec (hl)
  ld a,(hl)
  cpl
  and 7
  ret nz
  bit 3,(hl)
  ld e,3         ; CONST shows it
  jr nz,mark

; No block. A space written there leaves
; the terminal's cursor past the edge,
; where the ROM shows none.

noMark:
  ld e,9         ; CONOUT

; BIOS entry E with the cursor there.
; The ROM shows the cursor as the cell
; reversed when CONST finds no key.

mark:
  push de
  rst isTerm
  jr z,.lcd
  ld de,(Size)
  dec d          ; the last row
  dec e          ; and column
  call tAt
  pop de
  ld d,0
  ld c,SPACE
  push ix
  call bios
  pop ix
  ret

.lcd:
  ld de,3*256+19
  call lcdAt
  pop de
  ld a,e         ; 3 on, 9 off
  and 2
  or $0C         ; 0Eh, 0Ch
  jp lcdOp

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
  call leaveBox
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
