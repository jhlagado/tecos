; Help for the browser and editor.
; HL points to rows of up to 20 bytes,
; bit 7 set on each one's last, with
; ENDROW after them. They take the full
; height of the display in IX's panel,
; whose files are drawn again after.
; Up and Down scroll a row when there
; are more. Esc and F1 go back.

LCDUP     EQU   0
LCDDOWN   EQU   1
LCDLEFT   EQU   $7F
ENDROW    EQU   $80

help:
  push hl
  ld hl,HelpArw
  call .glyphs
  pop hl
  ld c,0         ; rows above the view

.draw:
  push hl
  push bc
  ld a,c
  call skipTx
  ld b,0

.row:
  push bc
  push hl
  call clrScr
  pop hl
  ld de,Scr
  ld a,(hl)
  cp ENDROW
  call nz,helpTx ; else a blank row
  pop af         ; the row
  push af
  push hl
  call rowOut
  pop hl
  pop bc
  inc b
  ld a,(Height)
  cp b
  jr nz,.row
  push hl        ; the row below
  call getKey
  pop de
  pop bc
  pop hl
  cp ESC
  jr z,.done
  cp KHELP
  jr z,.done
  cp KDOWN
  jr z,.down
  cp KUP
  jr nz,.draw
  inc c
  dec c
  jr z,.draw     ; the first in view
  dec c
  jr .draw

.down:
  ld a,(de)
  cp ENDROW
  jr z,.draw     ; the last in view
  inc c
  jr .draw

.done:
  call stale
  ld hl,CgBuf    ; restore slots 0, 1

.glyphs:
  ld d,$40       ; first CGRAM byte
  ld bc,16*256+LCDDAT
  jp cgSlots

; The row at HL to DE, HL past it. A
; terminal has no arrows and gets words.

helpTx:
  call isTerm
  jr z,text

.ch:
  ld a,(hl)
  and 7Fh
  cp LCDARR
  jr nc,.arrow
  cp LCDDOWN+1
  jr c,.arrow
  ld (de),a
  inc de

.next:
  bit 7,(hl)
  inc hl
  jr z,.ch
  ret

.arrow:
  push hl
  and 3          ; 7Eh right, 7Fh left
  ld hl,ArrowTx
  call textA
  pop hl
  jr .next

ArrowTx:  DB    "U",'p'+80h
  DB "D",'n'+80h
  DB "Righ",'t'+80h
  DB "Lef",'t'+80h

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
  DB "F9 Info    F10 Exi",'t'+80h
  DB "^/Shift+F3-F6 Nam",'e'+80h
  DB "Tab Switch pane",'l'+80h
  DB LCDLEFT,"/",LCDARR
  DB " Pane",'l'+80h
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
  DB "^",LCDLEFT,"/^",LCDARR
  DB " End",'s'+80h
  DB ENDROW

; The editor has these, then the
; viewer's.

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
  DB LCDUP,"/",LCDDOWN,"/"
  DB LCDLEFT,"/",LCDARR
  DB " G",'o'+80h
  DB "^",LCDUP,"/^",LCDDOWN
  DB " Pag",'e'+80h
  DB "^",LCDLEFT,"/^",LCDARR
  DB " End",'s'+80h
  DB "Shift+",LCDLEFT,"/",LCDARR
  DB " 2",'0'+80h
  DB "Shift+",LCDUP,"/",LCDDOWN
  DB " Selec",'t'+80h
  DB "^C Copy line(s",')'+80h
  DB "^F "

; The search's title too.

FindTx:   DB    "Fin",'d'+80h
  DB ENDROW

; A00 supplies the horizontal arrows.

HelpArw:  DB    0,4,14,21,4,4,0,0
  DB 0,4,4,21,14,4,0,0
