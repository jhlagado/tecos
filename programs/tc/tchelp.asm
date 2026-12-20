; Help for the browser and editor.
; HL points to B pages of 60 bytes.
; Scr holds each page and its footer.
; Up and Down wrap, and Esc or F1
; returns so the caller can redraw.

help:
  ld c,0         ; start at page zero

.page:
  push bc        ; page count and index
  push hl        ; first page
  ld a,c
  or a
  jr z,.copy
  ld de,60

.skip:
  add hl,de      ; one page forward
  dec a
  jr nz,.skip

.copy:
  ld de,Scr
  ld bc,60
  ldir           ; the three help rows
  ld hl,HelpFoot
  ld c,20        ; B is zero after LDIR
  ldir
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
  jr nz,.key     ; stay on this page
  pop hl
  pop bc
  inc c
  ld a,c
  cp b
  jr c,.page
  jr help        ; wrap to the first

.up:
  pop hl
  pop bc
  dec c
  jp p,.page
  ld c,b
  dec c          ; wrap to the last
  jr .page

.done:
  pop hl
  pop bc
  ret

HelpTC:   DB    "F3 View   F4 Edit   "
  DB "F5 Copy   F6 Move   "
  DB "F2 Rename  F8 Delete"
  DB "Tab or L/R     Panel"
  DB "F7 Volume picker    "
  DB "Enter Open or Run   "
  DB "Up/Down Select file "
  DB "Ctrl+Up/Dn Page     "
  DB "Ctrl+L/R First/Last "
  DB "Space Mark & advance"
  DB "Shift+Up/Dn Range   "
  DB "Esc Clear/Cancel    "
  DB "Ctrl+Enter Command  "
  DB "Ctrl+U Clear command"
  DB "F10 Quit            "

HelpEd:   DB    "Y Save  N Discard   "
  DB "Enter Split BS Erase"
  DB "Esc/^S  Save or exit"
  DB "^X Cut   ^V Paste   "
  DB "^Y Delete line(s)   "
  DB "Type replaces lines "

HelpView: DB    "Arrows Move         "
  DB "^Up/^Dn Page        "
  DB "^L/^R Line or text  "
  DB "Shift+L/R 20 columns"
  DB "Shift+Up/Dn Select  "
  DB "^C Copy line(s)     "

HelpFoot: DB    "Up/Dn Page  Esc Back"
