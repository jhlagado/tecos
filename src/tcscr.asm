; The display, included by tc.asm.
; On the LCD, rows of 20 cells go
; through TN_LCD and the cursor through
; the controller's ports. On the GLCD
; or the VDP, Term is set and both go
; through BIOS CONOUT as the console
; terminal's sequences, the glyphs as
; plain characters.

FF        EQU   12

; The display chosen from INFO: Term,
; and the terminal's size in Size.

scrSet:
  ld c,TN_INFO
  call TEC_SVC   ; B: the devices
  ld (Size),hl   ; columns, then rows
  ld a,b
  and HWBGLCD+HWBVDC
  ld (Term),a
  ret

; C rows of 20 bytes from HL to the
; display from row B. HL ends past
; them. The editor's text rows come
; through txtOut and keep 7Eh, a "~".

txtOut:
  ld d,$7F       ; 7Eh, a "~", as is
  jr rowsD

rowsOut:
  ld d,$7E       ; 7Eh, 7Fh: arrows

rowsD:
  ld a,(Term)
  or a
  jr nz,tRows

lcdRows:
  push bc
  ld c,TN_LCD
  call TEC_SVC   ; HL advances 20
  pop bc
  inc b
  dec c
  jr nz,lcdRows
  ret

tRows:
  push bc
  ld a,b
  ld e,0
  call tAt       ; the row's first cell
  ld b,20

.cell:
  ld a,(hl)
  inc hl
  call xlat
  call chOut
  djnz .cell
  pop bc
  inc b
  dec c
  jr nz,tRows

; The terminal's cursor waits in its
; last cell: the GLCD and the VDP draw
; it at each wait for a key.

park:
  ld de,(Size)
  ld a,d
  dec a
  dec e
  jr tAt

; Byte A as a terminal character, with
; D the first one that is not. Codes 0
; to 7 are the glyphs. The editor's
; text holds only 20h to 7Eh.

xlat:
  cp SPACE
  jr c,.low
  cp d
  ret c          ; as it is
  cp $80
  jr nc,.dot
  cp LCDARR
  ld a,'>'
  ret z
  ld a,'<'       ; LCDLEFT
  ret

.low:
  cp 8
  jr nc,.dot
  push hl
  ld hl,GlyTx
  add a,l
  ld l,a
  jr nc,.g
  inc h

.g:
  ld a,(hl)
  pop hl
  ret

.dot:
  ld a,'.'
  ret

GlyTx:    DB    "^v+.>.*."

; The cursor to row A, column E.

curAt:
  ld d,a
  ld a,(Term)
  or a
  jr z,lcdAt
  ld a,(CurOn)
  cp $0E
  ret nz         ; hidden: stays parked
  ld a,d

; The terminal's cursor to row A,
; column E, from 0: ESC [ r ; c H.

tAt:
  push bc
  push af
  ld a,ESC
  call chOut
  ld a,'['
  call chOut
  pop af
  call num
  ld a,';'
  call chOut
  ld a,e
  call num
  pop bc
  ld a,'H'
  jr chOut

lcdAt:
  ld a,d
  ld hl,RowAt
  add a,l
  ld l,a
  jr nc,.h
  inc h          ; HL: the row's

.h:
  ld a,(hl)
  add a,e
  jr lcdOp

; A+1 in decimal, 1 to 99.

num:
  inc a
  ld c,'0'-1

.ten:
  inc c
  sub 10
  jr nc,.ten
  add a,'0'+10
  push af
  ld a,c
  cp '0'
  call nz,chOut  ; the tens
  pop af

; Character A to the console through
; BIOS CONOUT. Keeps every register.

chOut:
  push af
  push bc
  push de
  push hl
  push ix
  ld c,a
  ld hl,(1)      ; the BIOS's WBOOT
  ld de,9
  add hl,de      ; CONOUT
  ld de,.back
  push de
  jp (hl)

.back:
  pop ix
  pop hl
  pop de
  pop bc
  pop af
  ret

; The terminal cleared.

clear:
  ld a,(Term)
  or a
  ld a,FF
  jr nz,chOut
  ret

; The cursor shown or hidden. Keeps
; BC, DE and HL.

curShow:
  ld a,$0E       ; underline cursor
  jr curMode

curHide:
  ld a,$0C

; On the terminal only the flag: the
; next draw parks the cursor and only
; a shown one moves from there.

curMode:
  ld (CurOn),a
  ld a,(Term)
  or a
  ret nz
  ld a,(CurOn)

; LCD command A, sent directly so the
; ROM's record of the modes stays.
; Keeps BC.

lcdOp:
  push bc
  ld b,a
  ld c,0         ; 256 polls at most
.wait:
  in a,(LCDCMD)
  rlca
  jr nc,.go      ; not busy
  dec c
  jr nz,.wait
.go:
  ld a,b
  out (LCDCMD),a
  pop bc
  ret

RowAt:    DB    $80,$C0,$94,$D4
