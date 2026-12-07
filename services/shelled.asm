; ---- The line editor

; EDIT: edit the line in a BDOS 10 style
; buffer at DE: its capacity, its count
; and the text. The count's text is shown
; first, from the cursor, which is at
; column A of its row, and the cursor
; starts at its end. Left, Right, Home
; and End move (^B, ^F, ^A, ^E too);
; typing inserts; BS or DEL takes the
; byte before the cursor, Delete or ^D
; the one under it; ^X empties the line.
; Long lines wrap at the screen's width.
; Returns A, the key that ended it: CR,
; ^W (17h) for Up, ^N (0Eh) for Down,
; or ^C (3) on an empty line, with the
; count in the buffer and the cursor at
; the line's end. SHELL's record, version
; 1, gives this entry as its first word.
; Changes AF, BC, DE and HL.

EDIT:
  ld (EDB),de
  ld (EDS),a
  ld (PCOL),a
  xor a
  ld (PROW),a
  ld a,(de)
  ld (EDM),a     ; the capacity
  ld c,TN_INFO
  call TEC_SVC   ; L columns, H rows
  ld a,l
  ld (EDW),a
  or a
  jr nz,.cells
  dec a          ; serial: no wrap
  ld (EDW),a
  jr .show

; On a screen the line keeps to the
; cells after its start, one spare, so
; its first row never scrolls away.

.cells:
  ld e,l
  ld d,0
  ld b,h
  ld hl,0

.mul:
  add hl,de
  djnz .mul
  ld a,(EDS)
  inc a
  ld e,a
  or a
  sbc hl,de      ; the cells it may use
  ld a,h
  or a
  jr nz,.show    ; more than the buffer
  ld a,(EDM)
  cp l
  jr c,.show
  ld a,l
  ld (EDM),a

.show:
  ld hl,(EDB)
  inc hl
  ld a,(hl)      ; the text given
  ld (EDC),a     ; the cursor after it
  xor a
  ld e,a         ; nothing to clear
  call EDDRAW

; The next key, until one ends the line.

EDLOOP:
  call EDKEY
  cp CR
  jp z,EDENTR
  cp LF
  jp z,EDENTR
  cp $17         ; ^W, Up
  ret z
  cp $0E         ; ^N, Down
  ret z
  cp 3
  jp z,EDCTLC
  cp 8
  jp z,EDBS
  cp $7F
  jp z,EDBS
  cp 4
  jp z,EDDEL
  cp 1
  jp z,EDHOME
  cp 5
  jp z,EDEND
  cp 2
  jp z,EDLEFT
  cp 6
  jp z,EDRGHT
  cp $18
  jp z,EDCLR
  cp ' '
  jp c,EDLOOP    ; another control
  cp $7F
  jp nc,EDLOOP
  jp EDINS

; ^C ends an empty line, as at the ROM's
; prompt; on a line with text it is
; ignored.

EDCTLC:
  call EDLEN
  or a
  jp nz,EDLOOP
  ld a,3
  ret

EDENTR:
  call EDLEN
  call EDMOVE    ; the cursor to the end
  ld a,CR
  ret

EDHOME:
  xor a
  jp EDGO

EDEND:
  call EDLEN
  jp EDGO

EDLEFT:
  ld a,(EDC)
  or a
  jp z,EDLOOP
  dec a
  jp EDGO

EDRGHT:
  call EDLEN
  ld b,a
  ld a,(EDC)
  cp b
  jp nc,EDLOOP
  inc a

EDGO:
  ld (EDC),a
  call EDMOVE
  jp EDLOOP

; ^X: the line emptied, and its old
; cells cleared.

EDCLR:
  ld hl,(EDB)
  inc hl
  ld e,(hl)      ; the cells shown
  ld (hl),0
  xor a
  ld (EDC),a
  call EDDRAW
  jp EDLOOP

; BS or DEL: the byte before the cursor.

EDBS:
  ld a,(EDC)
  or a
  jp z,EDLOOP
  dec a
  ld (EDC),a
  jp EDREM

; Delete or ^D: the byte under it.

EDDEL:
  call EDLEN
  ld b,a
  ld a,(EDC)
  cp b
  jp nc,EDLOOP   ; at the end: none

; Remove the byte at A, close the gap,
; and redraw from there with one cell
; cleared.

EDREM:
  ld c,a
  call EDPTR
  ld d,h
  ld e,l
  inc hl
  push hl
  ld hl,(EDB)
  inc hl
  ld a,(hl)
  dec (hl)       ; one fewer
  sub c
  dec a          ; the bytes after it
  pop hl
  jr z,.done
  push bc
  ld c,a
  ld b,0
  ldir
  pop bc

.done:
  ld a,c
  ld e,1
  call EDDRAW
  jp EDLOOP

; A printable key, inserted at the
; cursor if the line has room.

EDINS:
  ld c,a
  ld hl,(EDB)
  inc hl
  ld a,(EDM)
  cp (hl)
  jp z,EDLOOP    ; full
  ld b,(hl)      ; the count
  inc (hl)
  ld a,b
  call EDPTR     ; past the last byte
  ld d,h
  ld e,l
  dec hl
  ld a,(EDC)
  push bc
  ld c,a
  ld a,b
  sub c          ; the bytes to move
  jr z,.put
  ld c,a
  ld b,0
  lddr

.put:
  pop bc
  ld a,(EDC)
  call EDPTR
  ld (hl),c
  ld a,(EDC)
  inc a
  ld (EDC),a
  dec a
  ld e,0
  call EDDRAW
  jp EDLOOP

; EDNEW: the buffer holds a new line;
; A is the count shown before. Show it,
; the cursor at its end, and edit on, as
; EDIT returns.

EDNEW:
  ld hl,(EDB)
  inc hl
  ld b,(hl)
  sub b
  jr nc,.more
  xor a

.more:
  ld e,a         ; old cells to clear
  ld a,b
  ld (EDC),a
  xor a
  call EDDRAW
  jp EDLOOP

; Draw the text from index A to its end
; and E blank cells after it, then put
; the cursor back at EDC.

EDDRAW:
  ld d,a
  push de
  call EDMOVE
  pop de
  call EDLEN
  sub d
  ld b,a
  ld a,d
  call EDPTR
  inc b

.text:
  dec b
  jr z,.blank
  ld a,(hl)
  call EDPUTC
  inc hl
  jr .text

.blank:
  ld a,e
  or a
  jr z,.back
  ld b,e

.sp:
  ld a,' '
  call EDPUTC
  djnz .sp

.back:
  ld a,(EDC)

; Put the cursor at index A. Its row and
; column follow from the start column and
; the width. A cell at column 0 past the
; start is reached as the terminal would
; leave it after the byte before: that
; byte is written again.

EDMOVE:
  ld b,a
  ld a,(EDS)
  add a,b
  ld c,a
  ld a,(EDW)
  ld e,a
  ld d,0
  ld a,c

.div:
  cp e
  jr c,.at
  sub e
  inc d
  jr .div

.at:
  or a
  jr nz,.go
  or b
  jr z,.go       ; the start itself
  ld a,b
  dec a
  push af
  call EDMOVE
  pop af
  call EDPTR
  ld a,(hl)
  jr EDPUTC

.go:
  ld c,a
  ld a,(PROW)
  sub d
  jr z,.col
  ld e,'A'       ; up
  jr nc,.vert
  neg
  ld e,'B'       ; down

.vert:
  call EDCSI
  ld a,d
  ld (PROW),a

.col:
  ld a,(PCOL)
  cp c
  ret z
  ld a,CR
  call EDOUT
  ld a,c
  ld (PCOL),a
  or a
  ret z
  ld e,'C'       ; right

; ESC [ A E: A from 1 to 99. Keeps BC.

EDCSI:
  push bc
  push af
  ld a,$1B
  call EDOUT
  ld a,'['
  call EDOUT
  pop af
  ld b,'0'-1

.tens:
  inc b
  sub 10
  jr nc,.tens
  add a,10+'0'
  ld c,a
  ld a,b
  cp '0'
  call nz,EDOUT
  ld a,c
  call EDOUT
  pop bc
  ld a,e

; A to the console. Keeps BC, DE and HL.

EDOUT:
  push bc
  push de
  push hl
  ld e,a
  ld c,2
  call BDOS
  pop hl
  pop de
  pop bc
  ret

; A to the console at the cursor, which
; moves on, wrapping as the terminal
; does: to the next row at the next byte.

EDPUTC:
  push hl
  push af
  ld a,(EDW)
  ld hl,PCOL
  cp (hl)
  jr nz,.on
  ld (hl),0
  ld hl,PROW
  inc (hl)
  ld hl,PCOL

.on:
  inc (hl)
  pop af
  pop hl
  jr EDOUT

; A = the line's count.

EDLEN:
  ld hl,(EDB)
  inc hl
  ld a,(hl)
  ret

; HL = the text's byte A. Changes F.

EDPTR:
  ld hl,(EDB)
  inc hl
  inc hl
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; The next key, a terminal key's escape
; sequence given as its control: Up ^W,
; Down ^N, Right ^F, Left ^B, Home ^A,
; End ^E, Delete ^D; any other, 0. An
; escape before another byte is dropped.

EDKEY:
  call EDGET
  cp $1B
  ret nz
  call EDGET
  cp '['
  jr z,.csi
  cp 'O'
  ret nz

.csi:
  ld b,0

.par:
  call EDGET
  cp $40
  jr nc,.fin
  sub '0'
  cp 10
  jr nc,.par     ; ; and the like
  ld b,a         ; the last digit
  jr .par

.fin:
  ld hl,EDKTAB
  cp '~'
  jr nz,.find
  ld a,b
  add a,'0'      ; 1~, 3~, 4~ by digit

.find:
  ld c,a
  ld b,EDKN

.look:
  ld a,(hl)
  inc hl
  cp c
  ld a,(hl)
  inc hl
  ret z
  djnz .look
  xor a          ; not one of them
  ret

EDKTAB:
  DB 'A',$17,'B',$0E,'C',6,'D',2
  DB 'H',1,'F',5,'1',1,'4',5,'3',4

EDKN EQU 9

; A key, waiting for it, not echoed.

EDGET:
  ld e,$FF
  ld c,6
  call BDOS
  or a
  jr z,EDGET
  ret
