; Startup promotes the source of the
; last successful build to MAIN in
; TED.PRJ. The rewrite uses temporary
; and backup files like a buffer save.

; Deferred promotion: a pending MAIN the
; file lacks is appended, and TED.PRJ
; rewritten by way of TED.PR$ and
; TED.PRB. Only MAIN is promoted. Its
; pending name is cleared and reported
; after the new file is installed. A
; failure leaves MAIN pending. Startup
; recovery examines files left between
; renames.
; Takes TED.PRJ's text in the room
; after the overlay. Changes all.

stProm:
  ld a,(SesFlg)
  rrca           ; Bit 0 into carry:
                 ; Only a successful
                 ; build permits MAIN
                 ; promotion.
  ret nc
  xor a          ; No keys added yet.
  ld (StCoun),a
  ld hl,SesPmn   ; MAIN's pending name
                 ; and its text.
  ld bc,StMkey
  ld a,2         ; MAIN's bit in StSeen.
  call stPkey
  ld a,(StCoun)  ; How many keys were
                 ; added?
  or a
  ret z          ; Nothing to add, so
                 ; the file stays
                 ; untouched.

; The text's end, the new lines
; included. ^Z fills the last record to
; its 128 bytes.

  ld hl,(StPend)

stPm1:
  push hl
  ld de,staEnd
  or a
  sbc hl,de      ; The text's length so
                 ; far.
  ld a,l         ; Only the low bits
                 ; count.
  pop hl
  and 127        ; Zero on a record's
                 ; boundary.
  jr z,stPm2
  ld (hl),$1A    ; Pads the record.
  inc hl
  jr stPm1       ; Until the record is
                 ; full. The whole text
                 ; is ready: it must fit
                 ; the room.

stPm2:

; The end, now on a record's boundary.

  ld (StPend),hl

; One more, so carry means it fits.

  ld de,StPlim+1
  or a
  sbc hl,de      ; 1,024 bytes are
                 ; allowed, no more.
  jp nc,stPfai   ; Over 1,024 bytes: the
                 ; keys stay pending.
  ld a,(StPhas)  ; Is there an old
                 ; TED.PRJ?
  or a
  jr z,stPm20    ; No file yet, so none
                 ; to protect.
  ld hl,PrjTyp
  call stHas     ; Opened again for its
                 ; attributes.
  ld a,(TraFcb+9)
  rlca           ; The top bit marks a
                 ; read-only TED.PRJ.
  jp c,stPfai    ; It isn't touched.
                 ; TED.PR$ takes the
                 ; whole text first.

stPm20:
  ld hl,PrTemp   ; The new file's Fcb.
  call thoFcb
  ld c,22        ; Make the file.
  rst $18
  inc a          ; 255: no directory
                 ; room.
  jp z,stPfai
  ld hl,staEnd   ; Writes from the
                 ; text's start. One
                 ; record each time
                 ; round, until StPend.

stPm3:

; The end of what's to go.

  ld de,(StPend)
  or a
  sbc hl,de      ; Compares the two.
  add hl,de      ; HL restored, SBC's
                 ; carry kept.
  jr nc,stPm4    ; All written.
  push hl
  ex de,hl       ; The record's address
                 ; becomes the Dma.
  call setDma    ; Dma at this record.
  ld c,21        ; Write it.
  rst $18
  pop hl
  or a
  jr nz,stPfa1   ; A failed write loses
                 ; TED.PR$.
  ld de,128      ; The next record's
                 ; place.
  add hl,de
  jr stPm3

; All written: close, then the
; two renames.

stPm4:
  ld de,Dma      ; The usual Dma before
                 ; the close.
  call setDma
  ld c,16        ; Close.
  rst $18
  inc a          ; 255: a failed close.
  jr z,stPfa1    ; TED.PR$ is no use
                 ; now.
  ld a,(StPhas)  ; Is there an old
                 ; TED.PRJ to keep?
  or a
  jr z,stPm5     ; A new file has no old
                 ; one to keep.
  ld hl,PrjTyp   ; The old file's Fcb.
  call thoFcb
  ld de,PrBack   ; Its new type.
  call stRen     ; TED.PRJ to TED.PRB.
  inc a          ; 255: a failed rename.
  jr z,stPfa1    ; TED.PRJ still
                 ; stands, so TED.PR$
                 ; goes. The new file
                 ; takes its name.

stPm5:
  ld hl,PrTemp   ; The new file's Fcb.
  call thoFcb
  ld de,PrjTyp   ; Its final type.
  call stRen     ; TED.PR$ to TED.PRJ.
  inc a          ; 255: a failed rename.
  jr z,stPfai    ; Left for the next
                 ; start's recovery.
  ld hl,PrBack   ; The last step: the
                 ; old copy goes.
  call stDel
  ld hl,SesPmn   ; The file is whole:
                 ; the pending key can
                 ; go.
  push hl        ; The field, for staNn
                 ; and stClrn.
  ld de,MainNm   ; This run's MAIN is
                 ; the promoted source
                 ; name.
  ld bc,11
  ldir
  pop hl
  push hl
  call staNn     ; Into the session's
                 ; text.
  pop hl
  jp stClrn      ; No longer pending;
                 ; back to staRtup.
                 ; After a failure with
                 ; TED.PR$ made.

stPfa1:
  ld de,Dma      ; The Dma may still be
                 ; in the text.
  call setDma
  ld hl,PrTemp
  call stDel     ; TED.PRJ stands, so
                 ; TED.PR$ goes.
                 ; Failed: keys stay
                 ; pending, none
                 ; announced.

stPfai:
  ld a,STAPRJ    ; The message for the
                 ; first draw.
  ld (StSta),a
  ret

; Appends one pending key to the text,
; unless the file has that key, which
; drops its candidate unwritten. Takes
; HL its field, BC its text and A its
; bit in StSeen. Returns StPend moved
; and StCoun counted. Changes A, BC,
; DE, HL.

stPkey:
  ld d,a         ; D holds the bit.
  ld a,(StSeen)
  and d          ; Preserve the user's
                 ; existing MAIN entry.
  jp nz,stClrn
  ld a,(hl)      ; The pending name's
                 ; first byte.
  cp ' '
  ret z          ; Nothing pending for
                 ; this key.
  push hl

; Writes at the text's end.

  ld de,(StPend)
  ld a,(StCoun)
  or a           ; Only the first new
                 ; line can need a line
                 ; end.
  call z,stPnl
  ld h,b         ; The key's text to HL.
  ld l,c
  call stPcpy    ; The key, padded to
                 ; line up.
  pop hl         ; The pending name's
                 ; field.
  push hl        ; Kept for its type.
  call stUnp     ; Its value, as text.
  ld hl,StLear   ; " ; learned from ".
  call stPcpy
  pop hl
  call stTool    ; TAS or BAZA, by the
                 ; name's type.
  ld hl,StLend   ; CRLF.
  call stPcpy

; The new end.

  ld (StPend),de
  ld hl,StCoun
  inc (hl)       ; Counted, so that the
                 ; file gets rewritten.
  ret

; Copies the text at HL to DE, up to its
; 0. Takes HL and DE. Returns DE after
; the copy. Changes A, DE, HL.

stPcpy:
  ld a,(hl)
  or a           ; The 0 isn't copied.
  ret z
  ld (de),a      ; A byte of the text.
  inc de
  inc hl
  jr stPcpy

; Copies the name of the tool that
; builds the 11-byte name at HL to DE:
; its build line's first word, after
; the load drive's code. A type not in
; LanTab copies nothing. Takes HL and
; DE. Returns DE after the copy.
; Changes A, BC, DE, HL.

stTool:
  push de        ; lanFnd takes the type
                 ; in DE.
  ld de,8
  add hl,de
  ex de,hl
  call lanFnd    ; HL at the build word.
  pop de
  ret nz         ; Not a source.
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; The build line.

; Up to the blank after the tool's
; name.

stToo1:
  inc hl         ; Over the drive code
                 ; first, then each
                 ; byte copied.
  ld a,(hl)
  cp ' '
  ret z
  ld (de),a
  inc de
  jr stToo1

; Adds a CRLF at DE if the user's last
; line has none. Takes DE at the end.
; Returns DE after anything added.
; Changes A, DE, HL.

stPnl:
  ld hl,staEnd   ; Compares DE with the
                 ; room's start.
  or a
  sbc hl,de
  ret z          ; An empty file has no
                 ; last line.
  dec de         ; Looks at the byte
                 ; before DE.
  ld a,(de)      ; The text's last byte.
  inc de         ; DE back at the end.
  cp 10
  ret z          ; It ends in its own
                 ; line end.
  ld a,13        ; The line end the
                 ; user's line lacks.
  ld (de),a
  inc de
  ld a,10        ; The LF after the CR.
  ld (de),a
  inc de
  ret            ; DE after the CRLF.

; staNn writes TED.PRJ: and the name
; at HL into the session text. A later
; announcement replaces the earlier one.
; Takes HL. Changes A, BC, DE, HL.

staNn:
  ld de,SesTxt   ; The session's text
                 ; field.
  push hl        ; The name's address,
                 ; kept.
  ld hl,StaNt
  ld bc,9        ; TED.PRJ: and its
                 ; blank.
  ldir
  pop hl
  call stUnp     ; DE after the name.

; DE less the field's start is
; the length.

  ld hl,0-SesTxt
  add hl,de
  ld a,l         ; Under 46, so L is all
                 ; of it.
  ld (SesTln),a
  ld a,STAERR    ; The message prints
                 ; the session's text.
  ld (StSta),a   ; Shown at the first
                 ; draw.
  ret

; Writes the 11 bytes at HL as NAME.EXT
; at DE, leaving out blanks. Takes HL
; and DE. Returns DE after the text.
; Changes A, B, DE, HL.

stUnp:
  ld b,8         ; The name part. Each
                 ; byte of the name but
                 ; the blanks.

stUn1:
  ld a,(hl)      ; The next byte of the
                 ; name.
  inc hl
  cp ' '
  jr z,stUn2     ; A blank is left out.
  ld (de),a      ; Part of the name.
  inc de

; The count runs on for the blanks too.

stUn2:
  djnz stUn1     ; Eight bytes in all.
  ld a,(hl)      ; HL at the type's
                 ; first byte.
  cp ' '
  ret z          ; No type, so no dot.
  ld a,'.'       ; The dot before the
                 ; type.
  ld (de),a
  inc de
  ld b,3         ; The type's three. The
                 ; type, up to its first
                 ; blank.

stUn3:
  ld a,(hl)      ; The next byte of the
                 ; type.
  inc hl
  cp ' '
  ret z          ; A short type ends the
                 ; text.
  ld (de),a
  inc de
  djnz stUn3     ; Up to three.
  ret
