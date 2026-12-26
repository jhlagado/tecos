; F2: rename the one marked file, or
; the current one, to a typed name.

renKey:
  rst panLd
  ret z          ; no current file
  ld a,3
  ld (Op),a
  xor a
  ld (Touch),a
  ld (Bat),a
  call tally
  call one
  ld a,NMANY
  jp nz,opEnd    ; one file only
  ld hl,renScr
  call srcFld    ; Z: Enter
  ld a,NCANC
  jp nz,opEnd
  call parse
  ld a,NBADN
  call nc,rename
  jp opEnd

; Rename's screen: the file, the name
; typed so far with a _ after it and
; the volume.

renScr:
  call verb      ; the operation
  ld hl,Nm
  call nameAt
  ld hl,ToTx

; Row 1's label at HL, five bytes, the
; field and a _, the volume and the
; keys.

fldScr:
  ld de,Scr+20
  call text
  ld hl,Inp
  ld a,(InpLen)
  call fldTx
  ld de,Scr+40
  call volTag    ; on

; The keys on row 3, then the screen.

entRow:
  ld hl,EntTx

footer:
  ld de,Scr+60
  call text      ; Enter yes  Esc no
  jp fldOut

; A bytes from HL to DE, then a _ over
; the byte after them.

fldTx:
  ld c,a
  ld b,0
  inc c
  ldir
  dec de
  ld a,'_'
  ld (de),a
  ret

; The typed name into Tmp as eleven
; bytes: a name of one to eight and
; an optional type of up to three,
; none of them a delimiter, ? or *.
; CY: not a name.

parse:
  ld hl,Tmp
  call spaces
  ld hl,Inp
  ld a,(InpLen)
  ld c,a
  ld de,Tmp
  ld b,8

; The next byte, refused when it is a
; delimiter, ? or *, or has no room.

.name:
  ld a,c
  and $7F
  jr z,.end
  dec c
  ld a,(hl)
  inc hl
  push hl
  push bc
  ld hl,Delims
  ld bc,12
  cpir
  pop bc
  pop hl
  scf
  ret z          ; refused
  cp '.'
  jr z,.dot
  inc b
  dec b
  scf
  ret z          ; no room
  ld (de),a
  inc de
  dec b
  jr .name

.dot:
  bit 7,c
  scf
  ret nz         ; a second dot
  ld de,Tmp+8
  ld b,3
  set 7,c        ; the type now
  jr .name

.end:
  ld a,(Tmp)
  cp SPACE
  scf
  ret z          ; no name
  or a
  ret

; Rename Nm to Tmp on IX's volume. CY:
; A the note, NC: A NRENAM.

rename:
  call volOK     ; entries at 0080h
  ret c
  call wild
  ret c          ; a ? in the old name
  call sameNm
  ld a,NSAME
  scf
  ret z          ; the same name

; R again after Split name: the same
; volume, old and new name finish it.

  ld hl,Pend
  ld a,(ix+PIDX)
  inc a
  cp (hl)
  jr nz,.check
  ld hl,PNm
  ld de,Nm
  ld b,22
  call same      ; both names
  jr nz,.check
  ld hl,(PRecs)
  ld (Recs),hl
  jr .go

.check:
  xor a
  ld (Pend),a    ; another rename
  call srcRW
  ret c
  call srcNm     ; HL: its end record
  call sizeAt
  ret c          ; A: its note
  call absTmp
  ret c          ; A: its note

.go:
  ld a,1
  ld (Touch),a
  ld hl,Nm
  ld de,Tmp
  call swap      ; renamed and flushed
  jr c,.fail
  ld a,(Sd)
  ld hl,Tmp
  call open
  jr c,.fail
  call count
  jr c,.fail
  ld de,(Recs)
  rst subDE
  jr nz,.fail    ; not every record
  call big
  jr c,.fail     ; and no more
  xor a
  ld (Pend),a
  call srcEnt
  ex de,hl
  ld hl,Tmp
  rst name11    ; the cursor follows
  ld a,NRENAM
  ret            ; NC

; Old and New name what is left. Both
; found is Split name, which the same
; R can finish.

.fail:
  ld a,$20       ; Old, Nm
  ld de,Left
  call leftOf
  ld a,$40       ; New, Tmp
  ld de,Left1
  call leftOf
  ld hl,(Left)   ; and Left1
  ld a,l
  or h
  rla
  jr c,.wf       ; a failed search
  ld a,l
  or a
  jr z,.wf
  ld a,h
  or a
  jr z,.wf
  ld a,(ix+PIDX)
  inc a
  ld (Pend),a
  ld hl,Nm
  ld de,PNm
  ld bc,22
  ldir           ; both names
  ld hl,(Recs)
  ld (PRecs),hl
  ld a,NSPLIT
  scf
  ret

.wf:
  ld a,NWRIT
  scf
  ret

ToTx:     DB    "to  ",SPACE+80h
Delims:   DB    "=:;,<>[]|!?*"
