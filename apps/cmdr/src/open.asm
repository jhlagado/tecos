; Enter the editor with the text and
; the capacity to (0006h). A: the note
; for what it returns. Resume after a
; failed save or an in-place save.

run:
  call clear     ; the panel off
  call mine      ; CY: view only
  ld a,(Mode)
  jr nc,.any
  xor a

.any:
  and 1          ; OMVIEW or OMEDIT

.enter:
  ld hl,Dd
  ld b,(ix+PDRV)
  ld (hl),b      ; TC.CLP's drive
  ld hl,WsEnd
  ld bc,(Len)
  ld de,(TxtCap)
  push ix
  call edEntry   ; A status, BC length
  pop ix
  cp OSEDIT
  jr nc,.edit
  ld hl,NewOn
  bit 1,(hl)
  jr z,.note
  ld a,OSCANC    ; no file: Cancelled

.note:
  add a,NSAME    ; or NCANC
  push af
  ld a,(Clip)
  or a
  jr z,.same
  call roomy     ; room for the names
  call nc,fresh  ; TC.CLP was written

.same:
  pop af
  ret

.edit:
  ld (Len),bc    ; what it returned
  push af        ; save and which exit
  call store     ; CY: failed, shown
  pop bc         ; B: editor status
  jr c,.bad
  dec b
  dec b
  ret z          ; save and leave
  ld a,(Len)
  and $7F
  jr z,.kept
  ld hl,Mode
  set 7,(hl)     ; padded with 1Ah

.kept:
  ld a,OMWROTE
  jr .enter

.bad:
  ld a,OMMORE
  jr .enter

; CY when the file in Fcb is one CMDR
; keeps for itself: TC.CLP or a $$$,
; $$0, BAK or BA0 type. It opens to
; view and is never saved.

mine:
  ld de,ClpName
  ld hl,Fcb+1
  ld b,11
  call nameEq
  scf
  ret z          ; the clipboard
  ld de,OwnTy
  ld c,4
  ld hl,Fcb+9
  call typeIn
  scf
  ret z
  or a           ; NC: any other file
  ret

; Z when the type at HL is one of the C
; at DE, flag bits left out.

typeIn:
  push hl
  ld b,3
  call nameEq    ; DE: the next type
  pop hl
  ret z
  dec c
  jr nz,typeIn
  inc c          ; NZ
  ret

; Z when the B bytes at DE are those
; at HL without their flag bits. DE
; ends after them either way.

nameEq:
  ld a,(de)
  xor (hl)
  and $7F
  inc hl
  inc de
  jr nz,.skip
  djnz nameEq
  ret            ; Z

.skip:
  djnz .past
  inc b          ; NZ
  ret

.past:
  inc de
  jr .skip

OwnTy:    DB    "$$$$$0BAKBA0"

; Z when container volume E is still
; the one with the id at HL, on drive
; A. Desc holds its descriptor.

known:
  push hl
  push af
  call descE
  pop bc         ; B: the drive
  pop de         ; DE: the id
  sbc a,a
  ret nz         ; unreadable or gone
  ld a,(Desc+14)
  cp b
  ret nz         ; on another drive
  ld hl,Desc
  ld b,4
  jr same

; Z when the entry of IX's file HL has
; the 11 bytes at DE for its name, HL
; and DE then past both. sameNm: Nm and
; Tmp.

sameNm:
  ld hl,Nm
  ld de,Tmp
  jr same11

sameEnt:
  push de
  call entAddr
  pop de

same11:
  ld b,11

; Z when B bytes at HL and DE match.

same:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz same
  ret

; Compare a file record with the DMA.

sameRec:
  ld de,DEFDMA
  ld b,128
  jr same

; Reset drive A through function 37.

reset:
  ld hl,1
  ld b,a
  inc b
  jr .bit

.drv:
  add hl,hl      ; its drive's bit

.bit:
  djnz .drv
  ex de,hl
  ld c,37
  jp dosCall
