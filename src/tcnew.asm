; TC's new file, included by tc.asm.
; Shift+F4 asks for a name on the
; active panel's volume. A listed name
; opens as F4 opens it. A name TC keeps
; for itself, a full panel, a volume
; that cannot be written and a name
; already on the volume are refused
; with nothing written. Any other name
; opens the editor empty, and the file
; is made by its first save.
;
; The field below serves every prompt
; for a name.

NPFULL    EQU   27

; Shift+F4: a file to edit, by name.

newKey:
  xor a
  ld (InpLen),a  ; the field empty
  ld hl,newScr
  call field     ; Z: Enter
  ld a,NCANC
  jr nz,.note
  call parse     ; the name to Tmp
  ld a,NBADN
  jr c,.note
  ld de,Tmp
  call listed
  jr c,.new      ; not listed
  ld b,h
  ld c,l
  call panFix    ; under the cursor
  ld a,OMEDIT
  jp edit        ; as F4

.new:
  ld hl,Tmp
  ld de,Fcb+1
  ld bc,11
  ldir
  call mine      ; CY: TC's own
  ld a,NBADN
  jr c,.note
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  ld de,-CAP
  add hl,de      ; CY: CAP files
  ld a,NPFULL
  jr c,.note
  ld a,2
  ld (Op),a      ; checked as a delete
  call prep      ; CY: A its note
  jr c,.note
  ld hl,Tmp
  call absent    ; hidden or unlisted
  jp nc,edNew

.note:
  ld (Shown),a
  ret

; The new file's screen.

newScr:
  call clrScr
  ld hl,NewTx
  ld de,Scr
  ld bc,8
  ldir           ; New file
  jp fldScr      ; name

; Edit the name in Inp, InpLen long,
; drawing screen HL before each key.
; Backspace and Delete rub out, and
; letters go to upper case. Z: Enter,
; NZ: Escape.

field:
  push hl        ; the screen

.key:
  pop hl
  push hl
  call .draw
  call getKey
  cp CR
  jr z,.end
  cp ESC
  jr z,.end
  ld hl,InpLen
  cp 8
  jr z,.rub
  cp $7F
  jr z,.rub
  jr nc,.key     ; not a character
  cp SPACE+1
  jr c,.key
  call upper
  ld c,a
  ld a,(hl)
  cp 12
  jr nc,.key     ; full
  inc (hl)
  ld e,a
  ld d,0
  ld hl,Inp
  add hl,de
  ld (hl),c
  jr .key

.rub:
  ld a,(hl)
  or a
  jr z,.key
  dec (hl)
  jr .key

.end:
  pop hl
  cp CR          ; Z: Enter
  ret

.draw:
  jp (hl)

; After a save the saved volume's
; panels read again, and the cursor
; goes to a new file.

edFresh:
  call fresh     ; IX: the active panel
  ld a,(NewOn)
  or a
  ret z
  ld de,NewRec

; IX's cursor to the file named by the
; 11 bytes at DE, when IX lists it.

onName:
  call listed
  ret c
  ld b,h
  ld c,l
  jp panFix

; HL: the file IX lists named by the
; 11 bytes at DE. CY: none.

listed:
  ld hl,0

.file:
  ld c,(ix+PCNT)
  ld b,(ix+PCNT+1)
  or a
  sbc hl,bc
  add hl,bc
  ccf
  ret c          ; past the last
  push hl
  push de
  call entAddr   ; changes DE
  pop de
  push de
  ld b,11
  call same      ; Z and NC: the name
  pop de
  pop hl
  ret z
  inc hl
  jr .file

NewTx:    DB    "New filename "
