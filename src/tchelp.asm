; Help for the browser and editor.
; HL points to B rows of 20 bytes.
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
  push hl        ; top row
  ld de,Scr
  ld bc,80
  ldir           ; all four rows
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
  ld de,20
  add hl,de
  jr .draw

.up:
  pop hl
  pop bc
  ld a,c
  or a
  jr z,.draw     ; first row in view
  dec c
  inc b
  ld de,-20
  add hl,de
  jr .draw

.done:
  pop hl
  pop bc
  ld hl,CgBuf    ; restore slots 0, 1

.glyphs:
  ld d,$40       ; first CGRAM byte
  ld bc,16*256+LCDDAT
  jp cgSlots

HelpTC:   DB    "F1 Help    F2 Rename"
  DB "F3 View    F4 Edit  "
  DB "F5 Copy    F6 Move  "
  DB "F7 Volume  F8 Delete"
  DB "F10 Exit            "
  DB "Shift+F4 New file   "
  DB "Tab Switch panel    "
  DB "Space Mark          "
  DB "Shift+",LCDUP,"/",LCDDOWN," Select    "
  DB "Enter Open/Run      "
  DB "^Enter Command      "
  DB "Esc Clear/Cancel    "
  DB "^",LCDUP,"/^",LCDDOWN," Page          "
TcHRows   EQU   ($-HelpTC)/20

HelpEd:   DB    "Y Save  N Discard   "
  DB "Enter Split BS Erase"
  DB "Esc Exit            "
  DB "^X Cut   ^V Paste   "
  DB "^Y Delete line(s)   "
  DB "Type replaces lines "
  DB "^S Save             "
  DB "^R Replace          "

HelpView: DB    LCDUP,LCDDOWN,LCDLEFT,LCDARR," Move           "
  DB "^",LCDUP,"/^",LCDDOWN," Page          "
  DB "^",LCDLEFT,"/^",LCDARR," Line or text  "
  DB "Shift+",LCDLEFT,"/",LCDARR," 20 columns"
  DB "Shift+",LCDUP,"/",LCDDOWN," Select    "
  DB "^C Copy line(s)     "
  DB "^F Find             "

EdHRows   EQU   ($-HelpEd)/20
VwHRows   EQU   ($-HelpView)/20

; A00 supplies the horizontal arrows.

HelpArw:  DB    0,4,14,21,4,4,0,0
  DB 0,4,4,21,14,4,0,0
