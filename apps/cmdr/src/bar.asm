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
  DB "V",'w'+80h,"E",'d'+80h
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
