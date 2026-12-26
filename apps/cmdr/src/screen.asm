; The display, included by cmdr.asm.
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

; Scr's first row to row A.

rowOut:
  ld c,1
  jr scrTo

; Band A, Scr's four rows, to row A.

bandOut:
  ld c,4

scrTo:
  ld b,a
  ld hl,Scr

; C rows from HL to IX's from row B.

panOut:
  ld a,$7E       ; 7Eh, 7Fh: arrows
  ld (XLim),a
  ld a,(ix+PCOL)
  jr rowsD

; Centre the prompt on a clear screen.
; A typed field keeps 7Eh as a tilde.

lcdOut:
  ld a,$7E       ; 7Eh, 7Fh: arrows
  jr scrOut

fldOut:
  ld a,$7F       ; 7Eh, a "~", as is

scrOut:
  ld (XLim),a
  call modal
  neg            ; negative: add sides
  ld (OutCol),a
  ld c,4
  ld hl,Scr
  rst isTerm
  jr z,lcdRows

; On a terminal the saved LCD cells
; and glyphs are unused. Frame the
; four rows there, past the 20 cells
; tRows uses to translate each row.

  push bc
  ld hl,RowBuf+21
  ld b,120

.rule:
  ld (hl),'-'
  inc hl
  djnz .rule
  ld hl,Scr
  ld de,RowBuf+41
  ld c,80
  ldir
  pop bc
  dec b
  ld c,6
  ld hl,RowBuf+21
  jr tRows

; C rows of 20 bytes from HL to the
; display from row B, column A.

rowsD:
  ld (OutCol),a
  rst isTerm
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

; From XLim, 7Eh and 7Fh are arrows.
; 80h on are reversed: the active
; volume. The editor's text and a typed
; field hold only 20h to 7Eh.

  cp $80
  jr nc,.k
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
  ld a,(OutCol)
  ld d,b
  ld e,a         ; row D, column E
  ld hl,RowBuf
  ld bc,20*256+TN_ROW
  or a
  jp p,.send
  cpl            ; centred column - 1
  ld e,a
  dec hl
  ld a,'|'
  ld (hl),a
  ld (RowBuf+20),a
  ld b,22

.send:
  call TEC_SVC   ; the cursor after it
  pop hl
  pop bc
  inc b
  dec c
  jr nz,tRows
  ret

; draw changes the cursor's, PanCh, for
; the panel not active.

GlyTx:    DB    "^v*.>.*."
PanCh     EQU   GlyTx+4

; Row B of the text from Scr, the whole
; width of the terminal.

edSend:
  rst isTerm
  ld hl,Scr
  ld c,1
  jp z,lcdRows
  ld d,b

; Scr to the whole of the terminal's row
; D.

rowAll:
  ld e,0
  ld a,(Size)
  ld b,a
  ld c,TN_ROW
  ld hl,Scr
  jp TEC_SVC

; The cursor to row A, column E. On
; the terminal it is the editor's and
; moves only when shown.

curAt:
  ld d,a
  rst isTerm
  jr z,lcdAt
  ld a,(CurOn)
  cp $0E
  ret nz         ; hidden: noMark's

; The terminal's cursor to row D,
; column E. TN_ROW with no cells writes
; nothing and moves it there.

tAt:
  ld bc,TN_ROW   ; B=0: no cells
  jp TEC_SVC

lcdAt:
  ld a,d
  rrca
  rrca           ; bits 1 and 0 to 7, 6
  jr nc,.up
  add a,$94      ; rows 2 and 3: 14h on

.up:
  add a,$80      ; 80h, C0h, 94h, D4h
  add a,e
  jr lcdOp

leaveBox:
  ld a,(BarOn)
  dec a
  ret nz
  jp clear

; BarOn is 1 while a dialogue owns
; the display. Keep it between keys.
; A: first column. B: prompt row.

modal:
  ld a,(BarOn)
  dec a
  jr z,.at
  call clear
  ld a,1
  ld (BarOn),a

.at:
  ld a,(LastB)
  rrca
  ld b,a
  ld a,(Size)
  sub 20
  srl a
  ret

; Neither panel's rows on the screen are
; its own.

gone:
  ld a,$FF
  ld (Pan0+PBND),a
  ld (Pan1+PBND),a
  ret

; The terminal cleared, by a form feed
; to BIOS CONOUT. Keeps IX.

clear:
  rst isTerm
  ret z
  call gone
  xor a
  ld (BarOn),a
  push ix
  ld c,FF
  ld de,9        ; CONOUT
  call bios
  pop ix
  ret

; The BIOS entry DE past WBOOT, with C
; and with E 1.

bios:
  ld hl,(1)      ; WBOOT
  add hl,de
  ld e,1
  jp (hl)

; The cursor shown or hidden. Keeps
; BC, DE and HL.

curShow:
  ld a,$0E       ; underline cursor
  jr curMode

curHide:
  ld a,$0C

; On the terminal only the flag: noMark
; hides the cursor before each wait and
; only a shown one is placed.

curMode:
  ld (CurOn),a
  rst isTerm
  ret nz
  ld a,(CurOn)

; LCD command A, sent directly so the
; ROM's record of the modes stays.
; Keeps BC.

lcdOp:
  push de
  ld d,a
  call cgAddr
  pop de
  ret
