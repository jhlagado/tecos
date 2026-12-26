; CMDR's quick save, included by cmdr.asm.
; The editor returns the edited text
; and CMDR replaces the current file of
; the active panel without writing over
; it. CMDR writes NAME.$$$, closes and
; flushes it, then reads it back and
; compares every record and the end of
; file with the text. Only then does it
; rename NAME.EXT to NAME.BAK, NAME.$$$
; to NAME.EXT, and delete the NAME.BAK
; it made. It flushes and checks each
; step. A $$$ or BAK type takes $$0 or
; BA0 for that name instead. The text
; keeps its own line ends. A 1Ah ends
; it and pads its last record, unless
; the old file had none and the text
; fills whole records. The attribute
; bits are not kept.
;
; No step replaces the file at once. A
; failure shows its note and stage on
; row 0, then each of the three names
; on the card by role: Old holds the
; file as it was, New the edited text,
; compared in full, Left a copy to
; delete, File a name that was there
; first and blocks the save, and Check
; a name the search could not read. A
; key returns to the editor, the text
; kept. CMDR deletes only a NAME.$$$
; this edit made and has not checked.

NSAVED    EQU   20

; The save's steps, for store. NC:
; saved, A NSAVED. CY: stopped at
; (Stage), A the note.

svDo:
  ld a,$80
  ld (Stage),a   ; the volume unknown

; A new file its last save renamed is
; from here a file as any other, its
; names those on the card.

  ld hl,NewOn
  bit 2,(hl)
  jr z,.on
  ld (hl),1      ; saved before
  xor a
  ld (Wrote),a

.on:
  call user
  ld hl,NewRec
  ld a,(NewOn)
  or a
  jr nz,.name    ; a new file's
  call curEnt    ; HL: the listing

.name:
  ld de,Nm
  rst name11
  ld (Ent),hl    ; its end record
  ld hl,Tmp
  ld de,Dollar
  call alt       ; NAME.$$$
  ld hl,Bak
  ld de,BakTyp
  call alt       ; NAME.BAK
  call here
  ret c
  xor a
  ld (Stage),a   ; checking
  call roomy     ; for the names later
  ret c
  call wrOK
  ret c

; An unchecked NAME.$$$ this edit made
; and failed to delete goes first.

  ld a,(Own)
  or a
  jr z,.old
  ld (Wrote),a
  ld hl,Tmp
  call del
  ld a,NWRIT
  ret c
  xor a
  ld (Own),a

; The file as listed and writable, and
; neither other name there. A file not
; yet saved must not be there either.

.old:
  ld a,(NewOn)
  and 2
  jr z,.was      ; saved before
  ld hl,Nm
  call absent
  ret c
  jr .tmp

.was:
  call srcRW     ; CY: A its note
  ret c
  ld hl,(Ent)
  call sizeAt
  ret c

.tmp:
  call absTmp
  ret c
  ld a,(NewOn)
  and 2
  jr nz,.make    ; no NAME.BAK made
  ld hl,Bak
  call absent
  ret c

.make:

; NAME.$$$ made, then its records: the
; text's whole ones, then any part one
; with its 1Ah and padding, at Links.

  ld hl,Stage
  ld a,1
  ld (hl),a      ; making
  inc hl
  ld (hl),a      ; Own, this edit's
  inc hl
  ld (hl),a      ; Wrote
  call mkTmp
  ret c
  ld hl,(Len)
  ld a,l
  and $7F
  ld c,a         ; C: the part's bytes
  call textRecs  ; the whole records
  ld (Full),hl
  ld (Recs),hl
  ld a,(Mode)
  and $80        ; the old file's 1Ah
  or c
  ld b,0
  jr z,.write    ; no part record
  inc hl
  ld (Recs),hl
  ld hl,WsEnd
  ld de,(Len)
  add hl,de      ; the text's end
  sbc hl,bc      ; CY is clear
  ld de,Links
  ld a,128
  sub c          ; the padding bytes
  inc c
  dec c
  jr z,.pad
  ldir           ; the text's part

.pad:
  ld b,a         ; B: the rest
  ld a,EOF

.fill:
  ld (de),a
  inc de
  djnz .fill

.write:
  ld hl,Stage
  inc (hl)       ; 2: writing

.wr:
  call last
  jr z,.seal     ; all written
  push bc
  call recAt
  ex de,hl
  call dmaSet    ; DMA at record BC
  call march
  call dstWr
  pop bc
  inc bc
  or a
  jr z,.wr
  jp wrNote      ; CY: A its note

.seal:
  ld hl,Stage
  inc (hl)       ; 3: closing
  call seal
  ld a,NWRIT
  ret c

; Check the exact size, then compare from the
; end so the newest disk sectors are read first.

  ld hl,Stage
  inc (hl)       ; 4: verifying
  call tmpOpn
  ret c
  ld de,Dst
  call countAt
  jr nz,.bad
  ld b,h
  ld c,l
  call last
  jr nz,.bad

.cmp:
  ld a,b
  or c
  jr z,.ren
  dec bc
  ld (Dst+33),bc
  push bc
  ld c,33
  call readTmp
  pop bc
  or a
  jr nz,.bad
  push bc
  call recAt
  call sameRec
  pop bc
  jr z,.cmp

.bad:
  jp badCpy

; The checked copy holds the text. The
; old file becomes NAME.BAK, the copy
; NAME.EXT with every record, and the
; NAME.BAK made here goes. A new file
; has no old file and no NAME.BAK.

.ren:
  xor a
  ld (Own),a     ; never deleted now
  ld hl,NewOn
  bit 1,(hl)
  jr nz,.new
  ld hl,Stage
  inc (hl)       ; 5: backing up
  ld hl,Nm
  ld de,Bak
  call swap
  ld a,NWRIT
  ret c

.new:
  ld a,6
  ld (Stage),a   ; renaming
  ld hl,Tmp
  ld de,Nm
  call swap
  ld a,NWRIT
  ret c

; A new file is NAME.EXT from here, so
; a retry replaces it as any file.

  ld hl,NewOn
  bit 1,(hl)
  jr z,.check
  ld (hl),5      ; made, no NAME.BAK
  call .put      ; its records

.check:
  call srcOpen
  ret c
  call count
  ld a,NREAD
  ret c
  ld de,(Recs)
  rst subDE
  ld a,NWRIT
  scf
  ret nz         ; not every record
  ld a,(NewOn)
  and 4
  jr nz,.size    ; no NAME.BAK
  ld hl,Stage
  inc (hl)       ; 7: deleting
  ld hl,Bak
  call del
  ld a,NWRIT
  ret c

.size:

; The records into the entry at (Ent)
; for the next save. A: Saved, flags
; kept.


.put:
  ld hl,(Ent)
  ld de,(Recs)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),d      ; below 256 records
  ld a,NSAVED
  ret
