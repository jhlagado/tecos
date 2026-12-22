; The display, included by tc.asm.
; On the LCD, rows of 20 cells go
; through TN_LCD and the cursor through
; the controller's ports. On the GLCD
; or the VDP, Term is set and rows go
; through TN_ROW as plain characters,
; the glyphs among them, and TN_ROW
; with no cells places the cursor.

FF        EQU   12

; The display chosen from INFO: Term,
; the terminal's size in Size and the
; panel's rows in Height.

scrSet:
  ld c,TN_INFO
  call TEC_SVC   ; B: the devices
  ld (Size),hl   ; columns, then rows
  xor a
  ld (CurOn),a   ; no editor's cursor
  ld (Quick),a   ; every band
  ld a,b
  and HWBGLCD+HWBVDC
  ld (Term),a
  ld a,h         ; a terminal's rows
  jr nz,.t
  ld a,4         ; the LCD's

.t:
  and $FC        ; whole bands of rows
  ld (Height),a

; Page and LastB from Height: one band
; pages by 4, more by the rows less 2.
; Changes A.

pgSet:
  ld a,(Height)
  sub 4
  ld (LastB),a   ; the last band's row
  jr nz,.pg
  ld a,2         ; one band: page 4

.pg:
  add a,2
  ld (Page),a
  ret

; C rows of 20 bytes from HL to the
; display from row B. On the LCD HL
; ends past them. On the terminal no
; register is kept.
; The editor's text rows come through
; txtOut and keep 7Eh, a "~". So does
; a screen with a typed field, all of
; Scr through fldOut.

fldOut:
  ld bc,4        ; rows 0 to 3
  ld hl,Scr

txtOut:
  ld a,$7F       ; 7Eh, a "~", as is
  jr rowsD

rowsOut:
  ld a,$7E       ; 7Eh, 7Fh: arrows

rowsD:
  ld (XLim),a
  ld a,$FF
  ld (LastTop+1),a  ; not the panel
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

; On the terminal each row goes to
; RowBuf as characters and all 20 cells
; go from there to the screen.

tRows:
  push bc
  ld de,RowBuf
  ld a,(XLim)
  ld c,a
  ld b,20

.x:
  ld a,(hl)
  inc hl
  cp SPACE
  jr c,.low      ; a glyph or control
  cp c
  jr c,.k        ; as it is

; From XLim, 7Eh and 7Fh are arrows
; and 80h on are dots. The editor's
; text and a typed field hold only 20h
; to 7Eh.

  cp $80
  jr nc,.dot
  cp LCDARR
  ld a,'>'
  jr z,.k
  ld a,'<'       ; LCDLEFT
  jr .k

; Codes 0 to 7 are the glyphs.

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
  jr .k

.dot:
  ld a,'.'

.k:
  ld (de),a
  inc de
  djnz .x

; TN_ROW's carry is ignored: Commander
; holds the console while it runs.

  pop bc
  push bc
  push hl
  ld d,b
  ld e,0         ; row D, column 0
  ld hl,RowBuf
  ld bc,20*256+TN_ROW
  call TEC_SVC   ; the cursor after it
  pop hl
  pop bc
  inc b
  dec c
  jr nz,tRows

; The terminal's cursor waits in its
; last cell, where the GLCD and the VDP
; draw it at each wait for a key, but
; for the editor's, placed next. The
; panel, 20 columns by the display's
; rows, never reaches that cell: every
; display here is wider than 20.

  ld a,(CurOn)
  cp $0E
  ret z
  ld de,(Size)
  dec d          ; the last row
  dec e          ; and column
  jr tAt

GlyTx:    DB    "^v*.>.*."

; The cursor to row A, column E. On
; the terminal it is the editor's and
; moves only when shown.

curAt:
  ld d,a
  ld a,(Term)
  or a
  jr z,lcdAt
  ld a,(CurOn)
  cp $0E
  ret nz         ; hidden: stays parked

; The terminal's cursor to row D,
; column E. TN_ROW with no cells writes
; nothing and moves it there.

tAt:
  ld bc,TN_ROW   ; B=0: no cells
  jp TEC_SVC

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
  ret z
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
