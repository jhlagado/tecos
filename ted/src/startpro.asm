; Startup promotes the source of the
; last successful build to MAIN in
; THOR.PRJ. The rewrite uses temporary
; and backup files like a buffer save.

; Deferred promotion: a pending MAIN the
; file lacks is appended, and THOR.PRJ
; rewritten by way of THOR.$$$ and
; THOR.BAK. Only MAIN is promoted. Its
; pending name is cleared and reported
; after the new file is installed. A
; failure leaves MAIN pending. Startup
; recovery examines files left between
; renames.
; Takes THOR.PRJ's text in the room
; after the overlay. Changes all.

STPROM:
  ld a,(SESFLG)
  rrca           ; Bit 0 into carry:
                 ; Only a successful
                 ; build permits MAIN
                 ; promotion.
  ret nc
  xor a          ; No keys added yet.
  ld (STCOUN),a
  ld hl,SESPMN   ; MAIN's pending name
                 ; and its text.
  ld bc,STMKEY
  ld a,2         ; MAIN's bit in STSEEN.
  call STPKEY
  ld a,(STCOUN)  ; How many keys were
                 ; added?
  or a
  ret z          ; Nothing to add, so
                 ; the file stays
                 ; untouched.

; The text's end, the new lines
; included. ^Z fills the last record to
; its 128 bytes.

  ld hl,(STPEND)

STPM1:
  push hl
  ld de,STAEND
  or a
  sbc hl,de      ; The text's length so
                 ; far.
  ld a,l         ; Only the low bits
                 ; count.
  pop hl
  and 127        ; Zero on a record's
                 ; boundary.
  jr z,STPM2
  ld (hl),$1A    ; Pads the record.
  inc hl
  jr STPM1       ; Until the record is
                 ; full. The whole text
                 ; is ready: it must fit
                 ; the room.

STPM2:

; The end, now on a record's boundary.

  ld (STPEND),hl

; One more, so carry means it fits.

  ld de,STPLIM+1
  or a
  sbc hl,de      ; 1,024 bytes are
                 ; allowed, no more.
  jp nc,STPFAI   ; Over 1,024 bytes: the
                 ; keys stay pending.
  ld a,(STPHAS)  ; Is there an old
                 ; THOR.PRJ?
  or a
  jr z,STPM20    ; No file yet, so none
                 ; to protect.
  ld hl,PRJTYP
  call STHAS     ; Opened again for its
                 ; attributes.
  ld a,(TRAFCB+9)
  rlca           ; The top bit marks a
                 ; read-only THOR.PRJ.
  jp c,STPFAI    ; It isn't touched.
                 ; THOR.$$$ takes the
                 ; whole text first.

STPM20:
  ld hl,TEMEXT   ; The new file's FCB.
  call THOFCB
  ld c,22        ; Make the file.
  call TRACAL
  inc a          ; 255: no directory
                 ; room.
  jp z,STPFAI
  ld hl,STAEND   ; Writes from the
                 ; text's start. One
                 ; record each time
                 ; round, until STPEND.

STPM3:

; The end of what's to go.

  ld de,(STPEND)
  or a
  sbc hl,de      ; Compares the two.
  add hl,de      ; HL restored, SBC's
                 ; carry kept.
  jr nc,STPM4    ; All written.
  push hl
  ex de,hl       ; The record's address
                 ; becomes the DMA.
  call SETDMA    ; DMA at this record.
  ld c,21        ; Write it.
  call TRACAL
  pop hl
  or a
  jr nz,STPFA1   ; A failed write loses
                 ; THOR.$$$.
  ld de,128      ; The next record's
                 ; place.
  add hl,de
  jr STPM3

; All written: close, then the
; two renames.

STPM4:
  ld de,DMA      ; The usual DMA before
                 ; the close.
  call SETDMA
  ld c,16        ; Close.
  call TRACAL
  inc a          ; 255: a failed close.
  jr z,STPFA1    ; THOR.$$$ is no use
                 ; now.
  ld a,(STPHAS)  ; Is there an old
                 ; THOR.PRJ to keep?
  or a
  jr z,STPM5     ; A new file has no old
                 ; one to keep.
  ld hl,PRJTYP   ; The old file's FCB.
  call THOFCB
  ld de,BACEXT   ; Its new type.
  call STREN     ; THOR.PRJ to THOR.BAK.
  inc a          ; 255: a failed rename.
  jr z,STPFA1    ; THOR.PRJ still
                 ; stands, so THOR.$$$
                 ; goes. The new file
                 ; takes its name.

STPM5:
  ld hl,TEMEXT   ; The new file's FCB.
  call THOFCB
  ld de,PRJTYP   ; Its final type.
  call STREN     ; THOR.$$$ to THOR.PRJ.
  inc a          ; 255: a failed rename.
  jr z,STPFAI    ; Left for the next
                 ; start's recovery.
  ld hl,BACEXT   ; The last step: the
                 ; old copy goes.
  call STDEL
  ld hl,SESPMN   ; The file is whole:
                 ; the pending key can
                 ; go.
  push hl        ; The field, for STANN
                 ; and STCLRN.
  ld de,MAINNM   ; This run's MAIN is
                 ; the promoted source
                 ; name.
  ld bc,11
  ldir
  pop hl
  push hl
  call STANN     ; Into the session's
                 ; text.
  pop hl
  jp STCLRN      ; No longer pending;
                 ; back to STARTUP.
                 ; After a failure with
                 ; THOR.$$$ made.

STPFA1:
  ld de,DMA      ; The DMA may still be
                 ; in the text.
  call SETDMA
  ld hl,TEMEXT
  call STDEL     ; THOR.PRJ stands, so
                 ; THOR.$$$ goes.
                 ; Failed: keys stay
                 ; pending, none
                 ; announced.

STPFAI:
  ld a,STAPRJ    ; The message for the
                 ; first draw.
  ld (STSTA),a
  ret

; Appends one pending key to the text,
; unless the file has that key, which
; drops its candidate unwritten. Takes
; HL its field, BC its text and A its
; bit in STSEEN. Returns STPEND moved
; and STCOUN counted. Changes A, BC,
; DE, HL.

STPKEY:
  ld d,a         ; D holds the bit.
  ld a,(STSEEN)
  and d          ; Preserve the user's
                 ; existing MAIN entry.
  jp nz,STCLRN
  ld a,(hl)      ; The pending name's
                 ; first byte.
  cp ' '
  ret z          ; Nothing pending for
                 ; this key.
  push hl

; Writes at the text's end.

  ld de,(STPEND)
  ld a,(STCOUN)
  or a           ; Only the first new
                 ; line can need a line
                 ; end.
  call z,STPNL
  ld h,b         ; The key's text to HL.
  ld l,c
  call STPCPY    ; The key, padded to
                 ; line up.
  pop hl         ; The pending name's
                 ; field.
  push hl        ; Kept for its type.
  call STUNP     ; Its value, as text.
  ld hl,STLEAR   ; " ; learned from ".
  call STPCPY
  pop hl
  call STTOOL    ; TAS or BAZA, by the
                 ; name's type.
  ld hl,STLEND   ; CRLF.
  call STPCPY

; The new end.

  ld (STPEND),de
  ld hl,STCOUN
  inc (hl)       ; Counted, so that the
                 ; file gets rewritten.
  ret

; Copies the text at HL to DE, up to its
; 0. Takes HL and DE. Returns DE after
; the copy. Changes A, DE, HL.

STPCPY:
  ld a,(hl)
  or a           ; The 0 isn't copied.
  ret z
  ld (de),a      ; A byte of the text.
  inc de
  inc hl
  jr STPCPY

; Copies the name of the tool that
; builds the 11-byte name at HL to DE:
; its build line's first word, after
; the load drive's code. A type not in
; LANTAB copies nothing. Takes HL and
; DE. Returns DE after the copy.
; Changes A, BC, DE, HL.

STTOOL:
  push de        ; LANFND takes the type
                 ; in DE.
  ld de,8
  add hl,de
  ex de,hl
  call LANFND    ; HL at the build word.
  pop de
  ret nz         ; Not a source.
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; The build line.

; Up to the blank after the tool's
; name.

STTOO1:
  inc hl         ; Over the drive code
                 ; first, then each
                 ; byte copied.
  ld a,(hl)
  cp ' '
  ret z
  ld (de),a
  inc de
  jr STTOO1

; Adds a CRLF at DE if the user's last
; line has none. Takes DE at the end.
; Returns DE after anything added.
; Changes A, DE, HL.

STPNL:
  ld hl,STAEND   ; Compares DE with the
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

; STANN writes THOR.PRJ: and the name
; at HL into the session text. A later
; announcement replaces the earlier one.
; Takes HL. Changes A, BC, DE, HL.

STANN:
  ld de,SESTXT   ; The session's text
                 ; field.
  push hl        ; The name's address,
                 ; kept.
  ld hl,STANT
  ld bc,10       ; THOR.PRJ: and its
                 ; blank.
  ldir
  pop hl
  call STUNP     ; DE after the name.

; DE less the field's start is
; the length.

  ld hl,0-SESTXT
  add hl,de
  ld a,l         ; Under 46, so L is all
                 ; of it.
  ld (SESTLN),a
  ld a,STAERR    ; The message prints
                 ; the session's text.
  ld (STSTA),a   ; Shown at the first
                 ; draw.
  ret

; Writes the 11 bytes at HL as NAME.EXT
; at DE, leaving out blanks. Takes HL
; and DE. Returns DE after the text.
; Changes A, B, DE, HL.

STUNP:
  ld b,8         ; The name part. Each
                 ; byte of the name but
                 ; the blanks.

STUN1:
  ld a,(hl)      ; The next byte of the
                 ; name.
  inc hl
  cp ' '
  jr z,STUN2     ; A blank is left out.
  ld (de),a      ; Part of the name.
  inc de

; The count runs on for the blanks too.

STUN2:
  djnz STUN1     ; Eight bytes in all.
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

STUN3:
  ld a,(hl)      ; The next byte of the
                 ; type.
  inc hl
  cp ' '
  ret z          ; A short type ends the
                 ; text.
  ld (de),a
  inc de
  djnz STUN3     ; Up to three.
  ret
