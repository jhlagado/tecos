; Conway's Life on the PICO9918, as
; LIFE.BAS draws it: 32 x 24 cells, four
; to a tile, double buffered. TAS LIFE,
; then LIFE. R new field, Q quit.

TEC_SVC   EQU   $BF40
ABITAB    EQU   $C003
ABIMAJ    EQU   $C006
TN_INFO   EQU   0
TN_VIDEO  EQU   3
TN_GLYPH  EQU   17
BDOS      EQU   5
VDPDAT    EQU   $BE
VDPCTL    EQU   $BF
COLS      EQU   32
ROWS      EQU   24
S         EQU   COLS+2
NN        EQU   S*(ROWS+2)
TX        EQU   8
TY        EQU   6
NAMES1    EQU   $1800
NAMES2    EQU   $1C00
Field0    EQU   $1000
Field1    EQU   Field0+NN
ColSum    EQU   Field1+NN

  ORG $0100

start:
  ld hl,ABITAB
  ld de,Tna
  ld b,3

.tag:
  ld a,(de)
  cp (hl)
  jr nz,.none
  inc hl
  inc de
  djnz .tag
  ld a,(ABIMAJ)
  cp 6
  jr nz,.none
  ld c,TN_INFO
  call TEC_SVC
  bit 1,b
  jr nz,.pico

.none:
  ld de,NoPico
  jp print

.pico:
  ld b,1
  ld c,TN_VIDEO
  call TEC_SVC
  ld a,r
  ld (Seed),a
  call setup

newField:
  ld a,6
  call show
  ld hl,Field0
  ld (Cur),hl
  ld hl,Field1
  ld (Nxt),hl
  ld hl,NAMES2
  ld (Hidden),hl
  ld hl,0
  ld (Count),hl
  ld hl,Field0
  ld de,Field0+1
  ld bc,NN+NN-1
  ld (hl),0
  ldir
  ld ix,Field0+S+1
  ld c,ROWS

.row:
  ld b,COLS

.cell:
  call random
  ld e,a
  rrca
  and e
  and 1
  ld (ix+0),a
  inc ix
  djnz .cell
  inc ix
  inc ix
  dec c
  jr nz,.row
  ld hl,NAMES1
  ld ix,Field0
  call draw

gen:
  call life
  ld hl,(Count)
  inc hl
  ld (Count),hl
  ld hl,(Hidden)
  ld ix,(Nxt)
  call draw
  call counter
  ld a,(Hidden+1)
  rrca
  rrca
  call show
  ld hl,(Cur)
  ld de,(Nxt)
  ld (Cur),de
  ld (Nxt),hl
  ld a,(Hidden+1)
  xor 4
  ld (Hidden+1),a
  ld e,255
  ld c,6
  call BDOS
  and $DF
  cp 'R'
  jp z,newField
  cp 'Q'
  jp nz,gen
  ld b,0
  ld c,TN_VIDEO
  call TEC_SVC
  ld hl,(Count)
  call number
  call print
  ld de,Gens
  jp print

; Next generation: Cur's cells to Nxt's.
; A cell's count, with itself, is three
; column sums: 3 lives, 4 stays.

life:
  ld ix,(Cur)
  ld de,S
  add ix,de
  ld hl,(Nxt)
  ld de,S+1
  add hl,de
  ex de,hl
  ld c,ROWS

.row:
  ld hl,ColSum
  ld b,S

.col:
  ld a,(ix-S)
  add a,(ix+0)
  add a,(ix+S)
  ld (hl),a
  inc hl
  inc ix
  djnz .col
  ld hl,ColSum
  ld b,COLS

.cell:
  ld a,(hl)
  inc hl
  add a,(hl)
  inc hl
  add a,(hl)
  dec hl
  cp 3
  jr z,.live
  cp 4
  ld a,0
  jr nz,.put
  ld a,(ix-S+1)
  jr .put

.live:
  ld a,1

.put:
  ld (de),a
  inc de
  inc ix
  djnz .cell
  inc de
  inc de
  push de
  ld de,-COLS
  add ix,de
  pop de
  dec c
  jr nz,.row
  ret

; Draw field IX on the screen at HL,
; a character for each 2 x 2 cells.

draw:
  ld de,32*TY+TX
  add hl,de
  ld de,S+1
  add ix,de
  ld c,ROWS/2

.row:
  push hl
  call vwa
  ld b,COLS/2

.tile:
  ld a,(ix+S+1)
  add a,a
  add a,(ix+S)
  add a,a
  add a,(ix+1)
  add a,a
  add a,(ix+0)
  out (VDPDAT),a
  inc ix
  inc ix
  djnz .tile
  ld de,S+2
  add ix,de
  pop hl
  ld de,32
  add hl,de
  dec c
  jr nz,.row
  ret

counter:
  ld hl,(Hidden)
  ld de,32*(TY+ROWS/2+1)+TX
  add hl,de
  ld de,GenText
  call text
  ld hl,(Count)
  call number
  call puts
  ld de,Pad
  jp puts

; HL in decimal: DE to its digits.

number:
  ld de,NumBuf
  ld bc,-10000
  call .digit
  ld bc,-1000
  call .digit
  ld bc,-100
  call .digit
  ld bc,-10
  call .digit
  ld a,l
  add a,'0'
  ld (de),a
  ld de,NumBuf
  ld b,4

.skip:
  ld a,(de)
  cp '0'
  ret nz
  inc de
  djnz .skip
  ret

.digit:
  ld a,'0'-1

.sub:
  inc a
  add hl,bc
  jr c,.sub
  sbc hl,bc
  ld (de),a
  inc de
  ret

; Graphics I, the font, the tiles and
; the two screens.

setup:
  ld hl,Regs
  ld c,$80

.reg:
  ld a,(hl)
  out (VDPCTL),a
  ld a,c
  out (VDPCTL),a
  inc hl
  inc c
  bit 3,c
  jr z,.reg
  ld hl,0
  ld bc,$4000
  ld e,0
  call fill
  ld hl,$1B00
  ld bc,1
  ld e,$D0
  call fill
  ld b,' '

.font:
  push bc
  ld hl,Glyph
  ld c,TN_GLYPH
  call TEC_SVC
  pop bc
  ld l,b
  ld h,0
  add hl,hl
  add hl,hl
  add hl,hl
  call vwa
  push bc
  ld hl,Glyph
  ld bc,8*256+VDPDAT
  otir
  pop bc
  inc b
  ld a,b
  cp 'Z'+1
  jr nz,.font
  ld hl,0
  call vwa
  ld c,0

.tile:
  ld a,c
  call half
  call row3
  ld a,c
  rrca
  rrca
  call half
  call row3
  inc c
  bit 4,c
  jr z,.tile
  ld hl,128
  ld bc,8
  ld e,$FF
  call fill
  ld hl,$2000
  ld bc,32
  ld e,$F1
  call fill
  ld hl,$2000
  ld bc,2
  ld e,$B1
  call fill
  ld bc,1
  ld e,$44
  call fill
  ld hl,NAMES1
  call screen
  ld hl,NAMES2

screen:
  push hl
  ld bc,768
  ld e,' '
  call fill
  pop hl
  push hl
  ld de,32*(TY-1)+TX-1
  add hl,de
  ld d,ROWS/2+2

.wall:
  push hl
  ld bc,COLS/2+2
  ld e,16
  call fill
  pop hl
  ld bc,32
  add hl,bc
  dec d
  jr nz,.wall
  pop hl
  push hl
  ld de,64+10
  add hl,de
  ld de,Title
  call text
  pop hl
  ld de,672+6
  add hl,de
  ld de,Keys
  jr text

; A tile row's pattern from A's bits 0
; and 1: a 3 x 3 square for each.

half:
  ld b,0
  rrca
  jr nc,.right
  ld b,$E0

.right:
  rrca
  ld a,b
  ret nc
  or $0E
  ret

row3:
  out (VDPDAT),a
  out (VDPDAT),a
  out (VDPDAT),a
  xor a
  out (VDPDAT),a
  ret

; BC bytes of E into VRAM at HL; HL
; is left past them.

fill:
  call vwa
  add hl,bc

.loop:
  ld a,e
  out (VDPDAT),a
  dec bc
  ld a,b
  or c
  jr nz,.loop
  ret

show:
  out (VDPCTL),a
  ld a,$82
  out (VDPCTL),a
  ret

text:
  call vwa

puts:
  ld a,(de)
  or a
  ret z
  out (VDPDAT),a
  inc de
  jr puts

vwa:
  ld a,l
  out (VDPCTL),a
  ld a,h
  or $40
  out (VDPCTL),a
  ret

print:
  ld a,(de)
  or a
  ret z
  push de
  ld e,a
  ld c,2
  call BDOS
  pop de
  inc de
  jr print

; xorshift16 (7, 9, 8): HL and A.

random:
  ld hl,(Seed)
  ld a,h
  rra
  ld a,l
  rra
  xor h
  ld h,a
  ld a,l
  rra
  ld a,h
  rra
  xor l
  ld l,a
  xor h
  ld h,a
  ld (Seed),hl
  ret

Tna:      DB    "TNA"
NoPico:   CSTR  "Needs the PICO9918\r\n"
Gens:     CSTR  " GENERATIONS\r\n"
Title:    CSTR  "CONWAY'S LIFE"
Keys:     CSTR  "R NEW FIELD   Q QUIT"
GenText:  CSTR  "GENERATION "
Pad:      CSTR  "    "
Regs:     DB    0,$C0,6,$80,0,$36,7,1
Seed:     DW    $ACE1
Cur:      DW    0
Nxt:      DW    0
Hidden:   DW    0
Count:    DW    0
NumBuf:   DS    6
Glyph:    DS    8
