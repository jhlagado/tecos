; Help for the browser and editor.
; HL points to B rows of up to 20
; bytes, bit 7 set on each row's last.
; Spaces pad each row to 20.
; Four rows show at once. Up and Down
; scroll a row. Esc and F1 go back.

LCDUP     EQU   0
LCDDOWN   EQU   1
LCDLEFT   EQU   $7F

help:
  push bc
  push hl
  ld hl,HelpArw
  call .glyphs
  pop hl
  pop bc
  ld a,b
  sub 4
  ld b,a         ; rows below the view
  ld c,0         ; rows above it

.draw:
  push bc
  push hl        ; the first row
  ld a,c
  call skipTx    ; the rows above
  ld de,Scr
  ld c,4         ; rows in view

.row:
  call rowTx
  dec c
  jr nz,.row
  call lcdOut

.key:
  call getKey
  cp ESC
  jr z,.done
  cp KHELP
  jr z,.done
  cp KUP
  jr z,.up
  cp KDOWN
  jr nz,.key     ; stay here
  pop hl
  pop bc
  ld a,b
  or a
  jr z,.draw     ; last row in view
  dec b
  inc c
  jr .draw

.up:
  pop hl
  pop bc
  ld a,c
  or a
  jr z,.draw     ; first row in view
  dec c
  inc b
  jr .draw

.done:
  pop hl
  pop bc
  ld hl,CgBuf    ; restore slots 0, 1

.glyphs:
  ld d,$40       ; first CGRAM byte
  ld bc,16*256+LCDDAT
  jp cgSlots

; The row of text at HL to the 20 cells
; at DE: its bytes to the one with bit
; 7 set, then spaces. HL and DE move
; past both and B ends 0. Keeps C.

rowTx:
  ld b,20

.ch:
  ld a,(hl)
  and 7Fh
  ld (de),a
  inc de
  dec b
  cp (hl)
  inc hl
  jr z,.ch       ; bit 7 clear
  ld a,SPACE
  inc b
  jr .pad

.sp:
  ld (de),a
  inc de

.pad:
  djnz .sp       ; spaces to 20
  ret

; HL past A texts that end at a byte
; with bit 7 set. B ends 0.

skipTx:
  ld b,a
  inc b
  jr .from

.past:
  bit 7,(hl)
  inc hl
  jr z,.past

.from:
  djnz .past
  ret

; The text at HL to Scr's start, the
; rest of it cleared.

title:
  push hl
  call clrScr
  pop hl
  ld de,Scr
  jr text

; Text A of the table at HL to DE. HL
; and DE move past it. B ends 0, C is
; kept.

textA:
  call skipTx

; The text at HL to DE. Keeps BC.

text:
  ld a,(hl)
  and 7Fh
  ld (de),a
  inc de
  cp (hl)
  inc hl
  jr z,text      ; bit 7 clear
  ret

; Rows end at the byte with bit 7 set.

HelpTC:
  DB "F1 Help    F2 Renam",'e'+80h
  DB "F3 "

; newScr's title too, eight bytes.

ViewTx:   DB    "View    F4 Edi",'t'+80h
  DB "F5 Copy    F6 Mov",'e'+80h
  DB "F7 Volume  F8 Delet",'e'+80h
  DB "F10 Exi",'t'+80h
  DB "^/Shift+F3-F6 Nam",'e'+80h
  DB "Tab Switch pane",'l'+80h
  DB "Space Mar",'k'+80h
  DB "Shift+",LCDUP,"/",LCDDOWN
  DB " Selec",'t'+80h
  DB "A Replace al",'l'+80h
  DB "Enter Open/"

; The command line's title too.

RunTx:    DB    "Ru",'n'+80h
  DB "^Enter Comman",'d'+80h
  DB "Esc Clear/Cance",'l'+80h
  DB "^",LCDUP,"/^",LCDDOWN
  DB " Pag",'e'+80h
TcHRows   EQU   14

HelpEd:
  DB "Y Save  N Discar",'d'+80h
  DB "Enter Split BS Eras",'e'+80h
  DB "Esc Exi",'t'+80h
  DB "^X Cut   ^V Past",'e'+80h
  DB "^Y Delete line(s",')'+80h
  DB "Type replaces line",'s'+80h
  DB "^S Sav",'e'+80h
  DB "^R Replac",'e'+80h

HelpView:
  DB LCDUP,LCDDOWN,LCDLEFT,LCDARR
  DB " Mov",'e'+80h
  DB "^",LCDUP,"/^",LCDDOWN
  DB " Pag",'e'+80h
  DB "^",LCDLEFT,"/^",LCDARR
  DB " Line or tex",'t'+80h
  DB "Shift+",LCDLEFT,"/",LCDARR
  DB " 20 column",'s'+80h
  DB "Shift+",LCDUP,"/",LCDDOWN
  DB " Selec",'t'+80h
  DB "^C Copy line(s",')'+80h
  DB "^F "

; The search's title too.

FindTx:   DB    "Fin",'d'+80h

EdHRows   EQU   15  ; edit, then view
VwHRows   EQU   7

; A00 supplies the horizontal arrows.

HelpArw:  DB    0,4,14,21,4,4,0,0
  DB 0,4,4,21,14,4,0,0
