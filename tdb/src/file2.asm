;@ROUTINE
; The load scan. It lays out the arena:
; the block index (5 bytes a 512-byte
; block: the address in force before its
; first entry, and that entry's record
; and offset), the regions upwards after
; it (kind, address), and the private
; groups (8 bytes: tag 2, position,
; count, and the lowest label, which
; grOwn replaces with the owner's value)
; and part lengths (4 bytes: tag 3,
; part, length) downwards from the
; globals' index, which sits under the
; record cache at the arena's top.
;
; Build the indexes.

dfScan:
  ld hl,(hdN)    ; The globals' records:
  ld de,15       ; sixteen to a record,
  add hl,de      ; rounded up.
  ld b,4         ; Divide by 16.

; Halve.

.div:
  srl h          ; High.
  rr l           ; Low.
  djnz .div      ; HL records.
  ld (gRecs),hl  ; Kept.
  add hl,hl      ; Two bytes each.
  ex de,hl       ; DE their index's
                 ; size.
  ld hl,(cache)  ; Below the cache.
  or a           ; Clear carry.
  sbc hl,de      ; The index.

; Kept.

  ld (gIndex),hl

; The downward list starts there

  ld (downEnd),hl

; and grows down.

  ld (downPtr),hl

; The stream's blocks:

  ld hl,(hdGRec)
  inc hl         ; its records over
                 ; four,
  inc hl         ; rounded
  inc hl         ; up.
  srl h          ; Halve.
  rr l           ; And
  srl h          ; again.
  rr l           ; HL blocks.
  ld (nBlk),hl   ; Kept.
  ld d,h         ; Five bytes each.
  ld e,l         ; Times
  add hl,hl      ; two,
  add hl,hl      ; four,
  add hl,de      ; five.
  ex de,hl       ; DE the table's size.

; From the arena's free start.

  ld hl,(arFree)

; The block table,

  ld (blkTab),hl
  add hl,de      ; to its end,
  push de        ; which must

; not pass the

  ld de,(downPtr)
  ex de,hl       ; downward list,
  or a           ; the globals'
  sbc hl,de      ; index, the cache.
  pop de         ; The size.
  jp c,arFull    ; A small arena: no
                 ; room.

; From its start.

  ld hl,(blkTab)
  push de        ; Keep its size.

; Every entry unset: FFh bytes, so that
; a block

.mark:
  ld a,d         ; no entry starts in
  or e           ; is passed over.
  jr z,.marked   ; All marked.
  ld (hl),$FF    ; One byte.
  inc hl         ; Next.
  dec de         ; Counted.
  jr .mark       ; Again.

; The regions after it.

.marked:
  pop de         ; The size.

; From the table

  ld hl,(blkTab)
  add hl,de      ; to its end.
  ld (rgTab),hl  ; Their start.
  ld (rgEnd),hl  ; And end, growing.
  ld hl,0        ; The stream from its
                 ; start:
  ld (sLast),hl  ; address 0,
  xor a          ; offset 0
  call sSeek     ; of record 0.
  xor a          ; Not at
  ld (pEof),a    ; its end.
  dec hl         ; No block yet.

; Kept.

  ld (curBlk),hl
  inc a          ; nxtEnt notes blocks,
  ld (scanOn),a  ; groups and parts.

; One entry.

.entry:
  call nxtEnt    ; Read up to its body.
  ld a,(pEof)    ; The end?
  or a           ; Test.
  jr nz,.ended   ; Yes.
  call eRead     ; Its body.
  or a           ; A hint or a comment?
  jp p,.entry    ; Nothing to keep.
  ld hl,(rgEnd)  ; A region: room for
                 ; one?
  ld de,3        ; Three bytes.
  add hl,de      ; Past it.

; Below the downward list?

  ld de,(downPtr)
  sbc hl,de      ; Carry clear from the
                 ; ADD.
  jr nc,arFull   ; No room.
  ld hl,(rgEnd)  ; Append
  ld a,c         ; its kind
  and 7          ; and
  ld (hl),a      ; its
  inc hl         ; address.
  ld de,(pAddr)  ; The address.
  call stDE      ; Kept.
  ld (rgEnd),hl  ; The next.
  jr .entry      ; The next entry.

; The stream is read: the globals.

.ended:
  xor a          ; The scan
  ld (scanOn),a  ; is over.
  call gLoad     ; The globals: resident
                 ; or indexed.
  call grOwn     ; Each group's owner.
  ld a,1         ; The file is usable.
  ld (dbgOk),a   ; Kept.
  ret            ; Loaded.

;@ROUTINE IN HL,DE OUT HL PRESERVES BC,DE
; Store DE at HL; HL ends past it.
;
; Store a word.

stDE:
  ld (hl),e      ; Low.
  inc hl         ; High.
  ld (hl),d      ; Kept.
  inc hl         ; Past it.
  ret            ; Return.

;@ROUTINE IN HL OUT DE,HL PRESERVES BC
; Load DE from HL; HL ends past it.
;
; Load a word.

ldDE:
  ld e,(hl)      ; Low.
  inc hl         ; High.
  ld d,(hl)      ; Kept.
  inc hl         ; Past it.
  ret            ; Return.

;@ROUTINE
; While scanning, note the block the
; next entry starts in: the first entry
; of a 512-byte block gets the block's
; entry, the address in force before it
; and the entry's position.
;
; A new block?

blkNote:
  ld hl,(sRec)   ; The record,
  srl h          ; over four,
  rr l           ; is
  srl h          ; the
  rr l           ; block.

; The current one?

  ld de,(curBlk)
  call cpHD      ; Compare.
  ret z          ; Yes.

; It is current now.

  ld (curBlk),hl
  ld d,h         ; Five bytes an entry:
  ld e,l         ; HL times
  add hl,hl      ; two,
  add hl,hl      ; four,
  add hl,de      ; five.

; Into the table.

  ld de,(blkTab)
  add hl,de      ; Its entry.
  ld de,(sLast)  ; The address in force,
  call stDE      ; kept.
  ld de,(sRec)   ; The entry's record,
  call stDE      ; kept,
  ld a,(sOff)    ; and its offset.
  ld (hl),a      ; Kept.
  ret            ; Return.

;@ROUTINE IN HL OUT HL
; Take HL (negative) bytes from the
; bottom of the downward list; HL is the
; new entry. Out of room fails the load.
;
; A downward entry.

downNew:

; The list's bottom.

  ld de,(downPtr)
  add hl,de      ; Lower by the size.

; The new bottom.

  ld (downPtr),hl
  ld de,(rgEnd)  ; Above the regions?
  call cpHD      ; Compare.
  ret nc         ; Room.

; The arena cannot hold the
; file's indexes.

arFull:
  call say       ; No room.

; Say so.

  DB "arena full",13,10,0
  call dfClear   ; No symbols.
  jp cmdLoop     ; Without the rest of
                 ; the file.

;@ROUTINE OUT A PRESERVES BC,DE,HL
; The stream's next byte, through the
; cache. sPtr points at it while no slot
; has been refilled since it was set:
; sGen is cGen then.
;
; One byte.

sByte:
  push hl        ; Keep HL.
  ld hl,cGen     ; Has a slot been
                 ; refilled?
  ld a,(sGen)    ; Compare
  cp (hl)        ; with sGen.
  ld hl,(sPtr)   ; If not, the byte is
                 ; here.
  jr z,.have     ; Not.
  push bc        ; Keep BC.
  push de        ; Keep DE.
  ld hl,(sRec)   ; The record,
  call cRec      ; through the cache.
  ld a,(sOff)    ; The offset
  call addA      ; in it.
  ld a,(cGen)    ; Valid until
  ld (sGen),a    ; a refill.
  pop de         ; Restore DE.
  pop bc         ; Restore BC.

; Read it.

.have:
  ld a,(hl)      ; The byte.
  inc hl         ; The next.
  ld (sPtr),hl   ; Kept.
  push af        ; Keep the byte.
  ld hl,sOff     ; The offset,
  inc (hl)       ; one on.
  bit 7,(hl)     ; Past the record?
  jr z,.same     ; No.
  ld (hl),0      ; The next record's
                 ; start.
  ld hl,(sRec)   ; Its number,
  inc hl         ; one on.
  ld (sRec),hl   ; Kept.
  call sStale    ; Fetch it next time.

; Return it.

.same:
  pop af         ; The byte.
  pop hl         ; Restore HL.
  ret            ; Return.

;@ROUTINE PRESERVES BC,DE,HL
; Make sByte fetch its record again.
;
; Stale.

sStale:
  ld a,(cGen)    ; Anything
  dec a          ; but cGen.
  ld (sGen),a    ; Kept.
  ret            ; Return.

;@ROUTINE OUT HL PRESERVES BC,DE
; The stream's next word.
;
; A word.

sWord:
  call sByte     ; Low.
  ld l,a         ; Kept.
  call sByte     ; High.
  ld h,a         ; Kept.
  ret            ; Return.

;@ROUTINE IN A OUT HL PRESERVES BC,DE
; An entry's address, from its first
; byte A: a delta, or FFh and the word.
; sLast follows it.
;
; An address.

sAddr:
  cp $FF         ; Absolute?
  jr z,.abs      ; Yes.
  ld hl,(sLast)  ; The last address,
  add a,l        ; plus
  ld l,a         ; the delta,
  jr nc,.keep    ; with
  inc h          ; carry.
  jr .keep       ; Kept.

; The word.

.abs:
  call sWord     ; It.

; The address in force.

.keep:
  ld (sLast),hl  ; Kept.
  ret            ; Return.
