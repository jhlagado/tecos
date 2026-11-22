; Word helpers and the byte reader over
; the record cache.

;@ROUTINE IN DE,HL OUT HL PRESERVES BC,DE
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