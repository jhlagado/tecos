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
; the terminal's size in Size, and
; MemTop below the terminal's shadow.

scrSet:
  ld c,TN_INFO
  call TEC_SVC   ; B: the devices
  ld (Size),hl   ; columns, then rows
  xor a
  ld (CurOn),a   ; no editor's cursor
  ld hl,(BDOS+1)
  ld a,b
  and HWBGLCD+HWBVDC
  ld (Term),a
  jr z,.top      ; the LCD: no shadow
  ld de,-SHAD
  add hl,de

.top:
  ld (MemTop),hl
  ret

; C rows of 20 bytes from HL to the
; display from row B. HL ends past
; them. The editor's text rows come
; through txtOut and keep 7Eh, a "~".

txtOut:
  ld a,$7F       ; 7Eh, a "~", as is
  jr rowsD

rowsOut:
  ld a,$7E       ; 7Eh, 7Fh: arrows

rowsD:
  ld (XLim),a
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

; On the terminal each row goes to its
; 20 bytes of the shadow at MemTop as
; characters, and only the cells from
; the first change to the last are
; sent.

tRows:
  push bc
  push hl
  ld a,b
  ld (ShRow),a
  add a,a
  add a,a
  add a,b
  add a,a
  add a,a        ; the row times 20
  ld hl,(MemTop)
  add a,l
  ld l,a
  jr nc,.sh
  inc h

.sh:
  ex de,hl       ; DE: the row's shadow
  pop hl
  ld bc,$FF00    ; no change, column 0

.cmp:
  ld a,(hl)
  inc hl
  call xlat
  ex de,hl
  cp (hl)
  jr z,.same
  ld (hl),a      ; the shadow follows
  ld a,c
  ld (Lst),a     ; the last change
  ld a,b
  inc a
  jr nz,.same    ; not the first
  ld b,c

.same:
  ex de,hl
  inc de
  inc c
  ld a,c
  cp 20
  jr c,.cmp
  ld a,b
  inc a
  jr z,.next     ; the row as it was
  push hl
  ld a,(Lst)
  sub b
  inc a
  ld c,a         ; the cells to send
  ld hl,-20
  add hl,de
  ld e,b
  ld d,0
  add hl,de      ; the first changed
  ld a,(ShRow)
  call tAt       ; to row A, column E
  ld b,c

.send:
  ld a,(hl)
  inc hl
  call chOut
  djnz .send
  pop hl

.next:
  pop bc
  inc b
  dec c
  jr nz,tRows

; The terminal's cursor waits in its
; last cell, where the GLCD and the VDP
; draw it at each wait for a key, but
; for the editor's, placed next.

  ld a,(CurOn)
  cp $0E
  ret z

park:
  ld a,(Parked)
  or a
  ret nz         ; there already
  ld de,(Size)
  ld a,d
  dec a
  dec e
  call tAt
  ld a,1
  ld (Parked),a
  ret

; Byte A as a terminal character, with
; XLim the first one that is not.
; Codes 0 to 7 are the glyphs. The
; editor's text holds only 20h to 7Eh.

xlat:
  cp SPACE
  jr c,.low
  push hl
  ld hl,XLim
  cp (hl)
  pop hl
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
; Keeps BC, DE and HL.

tAt:
  push bc
  push af
  xor a
  ld (Parked),a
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

; The terminal cleared and its shadow
; all spaces, as the screen is.

clear:
  ld a,(Term)
  or a
  ret z
  ld hl,(MemTop)
  ld b,SHAD

.sp:
  ld (hl),SPACE
  inc hl
  djnz .sp
  xor a
  ld (Parked),a  ; the cursor goes home
  ld a,FF
  jr chOut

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
