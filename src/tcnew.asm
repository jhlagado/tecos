; TC's new file, included by tc.asm.
; F3 or F4 with Ctrl or Shift asks for
; a name on the active panel, where Ctrl
; offers the name under the cursor and
; Shift an empty field. A listed name
; opens as the key alone opens it. F3
; refuses any other. A name TC keeps
; for itself, a full panel, a volume
; that cannot be written and a name
; already on the volume are refused
; with nothing written. Any other name
; opens the editor empty, and the file
; is made by its first save.
;
; F5 or F6 with Ctrl or Shift asks in
; the same way for a new name for the
; cursor's file, whatever is marked. F6
; then renames it on one volume. On
; one volume plain F5 asks too, for the
; one marked file or the cursor's. Its
; own name, a full panel and a name
; already on that volume are refused,
; and a copy that stops before its
; rename leaves no NAME.$$$.
;
; The field below serves every prompt
; for a name.

NPFULL    EQU   27

; Ctrl or Shift with F3 or F4: a file
; to view or edit, by name.

newKey:
  call panLd
  ld (Src),hl    ; the cursor's file
  ld a,d
  or e
  ld (InpLen),a  ; none: an empty field
  ld hl,newScr
  call nz,offer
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
  jp edit        ; as F3 or F4

.new:
  ld hl,Tmp
  ld de,Fcb+1
  ld bc,11
  ldir
  ld a,(Mode)
  cp OMEDIT      ; CY: none to view
  call nc,mine   ; CY: TC's own
  ld a,NBADN
  jr c,.note
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  ld de,-CAP
  add hl,de      ; CY: CAP files
  ld a,NPFULL
  jr c,.note
  call volOK     ; CY: A its note
  jr c,.note
  ld hl,Tmp
  call absent    ; hidden or unlisted
  jp nc,edNew

.note:
  ld (Shown),a
  ret

; The screen for F3's or F4's file.

newScr:
  call clrScr
  ld hl,NewTx    ; New file
  ld a,(Mode)
  or a
  jr nz,.title
  ld hl,ViewTx   ; View

.title:
  ld de,Scr
  ld bc,8
  ldir
  ld hl,NewTx+8  ; name
  jp fldScr

; A chord, or F5 with both panels on
; one volume: the new name to DNm. CY:
; A its note, a rename's too. NC: Z for
; DNm set, NZ for no name typed.

twin:
  ld a,(Keys)
  and 3
  jr nz,.ask     ; a chord
  ld a,(Op)
  or a
  ret nz         ; a move
  call oneVol
  ret nz         ; two volumes
  call one
  ld a,NMANY
  scf
  ret nz         ; one file only

.ask:
  ld hl,cpyScr
  call srcFld    ; Z: Enter
  ld a,NCANC
  scf
  ret nz
  call parse     ; the name to Tmp
  ld a,NBADN
  ret c
  call oneVol
  jr nz,.put     ; its own name will do
  ld a,(Op)
  or a
  jr z,.dup
  call rename    ; a move on one volume
  scf            ; A: its note
  ret

.dup:
  ld hl,Nm
  ld de,Tmp
  ld b,11
  call same
  ld a,NSAMEF
  scf
  ret z          ; its own name
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  ld de,-CAP
  add hl,de      ; CY: CAP files
  ld a,NPFULL
  ret c

.put:
  ld hl,Tmp
  ld de,DNm
  ld bc,11
  ldir
  call ask       ; shown while it runs
  xor a          ; Z, NC
  ld (Pend),a    ; no rename to finish
  ret

; Z and NC when both panels show one
; volume.

oneVol:
  ld a,(Pan0+PIDX)
  ld hl,Pan1+PIDX
  xor (hl)
  ret

; The copy's or move's screen, with the
; other panel's volume.

cpyScr:
  call other
  call renScr    ; Copy or Move
  jp act

; (Src)'s name in Nm and the field,
; which Shift leaves empty. Keeps HL.

offer:
  push hl
  ld hl,(Src)
  call entAddr
  push hl
  ld de,Nm
  ld bc,11
  ldir
  pop hl
  ld de,Inp
  call nameAt    ; the old name first
  ld a,(Keys)
  rra            ; CY: Shift
  ld a,e
  jr nc,.len
  ld a,LOW(Inp)

.len:
  sub LOW(Inp)   ; its length
  ld (InpLen),a
  pop hl
  ret

; The field so filled, edited under
; screen HL. Z: Enter, NZ: Escape.

srcFld:
  call offer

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
  cp SPACE
  jr z,.key
  call upper
  ld hl,InpLen
  ld de,Inp
  ld c,12
  call fldKey
  jr .key

.end:
  pop hl
  cp CR          ; Z: Enter
  ret

.draw:
  jp (hl)

; Key A in the text at DE, (HL) bytes
; of at most C: Backspace and Delete
; rub out the last byte and a character
; from space to 7Eh is added. Others
; and a full text change nothing.

fldKey:
  cp 8
  jr z,.rub
  cp $7F
  jr z,.rub
  ret nc
  cp SPACE
  ret c
  ld b,a
  ld a,(hl)
  cp c
  ret nc         ; full
  inc (hl)
  ld l,a
  ld h,0
  add hl,de
  ld (hl),b
  ret

.rub:
  ld a,(hl)
  or a
  ret z
  dec (hl)
  ret

; A copy on one volume that stopped
; before its rename deletes its
; NAME.$$$.

drop:
  ld hl,DNm
  call seek      ; CY failed, NZ found
  ret c
  ret nz         ; the rename began
  ld hl,Tmp
  jp del

; After F5 on one volume both panels
; read again, and the cursor goes to
; the copy.

dupEnd:
  call fresh
  ld de,DNm
  jr onName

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

NewTx:    DB    "New filename",SPACE+80h
