; Start-up, the session and the build's
; result: TED.SES into its record, then
; what TED.ERR, or its absence, says
; about the last build.

; Reads TED.SES into its record. A
; missing file, a failed read or a
; version that isn't the module's gives
; a fresh record. Takes nothing. Changes
; A, BC, DE, HL.

stSes:
  ld hl,SesTyp
  call stHas
  jr z,stSe1     ; No session yet.
  ld de,SesRec   ; The one record lands
                 ; straight in place.
  call setDma
  ld c,20        ; Read it.
  rst $18
  ld b,a         ; The read's result,
                 ; over the Dma's reset.
  ld de,Dma      ; The Dma goes back
                 ; before the test.
  push bc
  call setDma
  pop af         ; The result, from B to
                 ; A.
  or a
  jr nz,stSe1    ; An empty file reads
                 ; as no session.
  ld a,(SesRec)  ; Offset 0 is the
                 ; record's version.
  cp SESVER      ; The version this
                 ; module writes.
  ret z          ; A good record stands
                 ; as read. Fresh: every
                 ; name absent, every
                 ; number 0.

stSe1:
  ld hl,SesRec
  ld (hl),SESVER
  inc hl         ; Offset 1, the work
                 ; file's name.
  ld b,78        ; Offsets 1 to 78 take
                 ; blanks. The words
                 ; among them are put
                 ; right after.

stSe2:
  ld (hl),' '
  inc hl
  djnz stSe2
  ld (hl),0      ; Offset 79, the second
                 ; flags,
  inc hl         ; 80, the drive,
  ld (hl),0
  inc hl         ; and 81, the text's
                 ; length.
  ld (hl),0
  ld hl,0        ; The words start at 0,
                 ; not at blanks.
  ld (SesCur),hl
  ld (SesVtp),hl
  ld (SesEln),hl

; Two bytes: the column, then the flags.

  ld (SesEcl),hl

; The previous file's place.

  ld (SesPcu),hl

; Its top.

  ld (SesPtp),hl
  xor a          ; The second flags.
  ld (SesFl2),a  ; No place and no
                 ; chain.
  ret

; Takes the build's result: TED.ERR
; there means it failed, wherever TAS
; was run from. With no file the
; building flag means it was good, and
; with neither flag nor file nothing is
; known. A bare start shows the text.
; Takes nothing. Changes A, BC, DE, HL.

stRes:
  ld hl,ErrTyp
  call stHas
  jp z,stRe5     ; No file: the flag
                 ; indicates success
                 ; only if a build was
                 ; in progress.
  ld de,Dma
  call setDma
  ld a,$1A       ; An empty file's read
                 ; leaves this: no text.
  ld (Dma),a
  ld c,20
  rst $18        ; The first record, if
                 ; the file has one.
  ld a,1         ; The file goes after
                 ; the session is
                 ; written.
  ld (StErrf),a
  ld hl,SesFlg
  ld a,(hl)      ; The flags as the
                 ; build left them.
  and SFCHG      ; Only the changed flag
                 ; outlives a failed
                 ; build.
  or SFBLD       ; A build is held, its
                 ; result bit clear.
  ld (hl),a
  call stRpar    ; A place, if the line
                 ; gives one.
  jr nc,stRe1    ; NC: HL is at the text
                 ; after the place.
  ld hl,Dma      ; No place: the whole
                 ; line is the text. Up
                 ; to 46 characters as
                 ; the session's text.

stRe1:
  ld de,SesTxt   ; The session's field
                 ; for the text.
  ld b,0         ; Counts them. Stops at
                 ; a CR or ^Z, or at the
                 ; field's end.

stRe2:
  ld a,(hl)
  cp 13          ; A CR ends the
                 ; diagnostic.
  jr z,stRe3
  cp $1A         ; So does ^Z, in a
                 ; record with no CR.
  jr z,stRe3
  ld (de),a      ; One character of the
                 ; text.
  inc de
  inc hl
  inc b
  ld a,b         ; The count so far.
  cp SOTMAX      ; The field holds no
                 ; more.
  jr c,stRe2

; The text is in: its length, then if
; it shows.

stRe3:
  ld a,b
  ld (SesTln),a  ; staErm prints by this
                 ; byte.
  ld a,(Fcb+1)   ; Blank means a bare
                 ; start.
  cp ' '
  ret nz         ; A name on the tail:
                 ; it stays in the
                 ; session.
  ld a,STAERR    ; The code that prints
                 ; the session's text.
  ld (StSta),a   ; Shown at the first
                 ; draw.
  ret

; Parses NAME.EXT:line:col: text from
; TED.ERR's record. A record naming no
; place is a failed build with nothing
; to open. Takes the record at Dma.
; Returns HL at the text with the place
; in the session and SFERR set, or carry
; for no place. Changes A, BC, DE, HL.

stRpar:
  ld hl,Dma      ; The diagnostic's
                 ; first bytes.
  ld de,SesEfl   ; The error's file.
  call stName    ; HL after the name.
  cp ':'         ; A is the byte that
                 ; ended the name.
  scf
  ret nz         ; No colon: the record
                 ; names no place.
  push hl
  ld hl,SesEfl
  call stNchk    ; The name must pass
                 ; Edit's rule.
  pop hl
  ret c          ; Refused: no place.
  inc hl         ; Over the colon.
  call stDec     ; The line number.
  ret c          ; Not a line number.
  ld a,d
  or e
  scf            ; Line 0 isn't a place.
  ret z

; The line, into the record.

  ld (SesEln),de
  ld a,(hl)
  cp ':'
  scf            ; The line must end in
                 ; a colon.
  ret nz
  inc hl         ; Over the line's
                 ; colon.
  call stDec     ; The column.
  ret c          ; Not a column.
  ld a,d
  or a           ; Under 256 fits as it
                 ; stands.
  jr z,stRpa1    ; Fits one byte.
  ld e,255       ; A larger column is
                 ; held as 255. The
                 ; column's byte goes in
                 ; the record.

stRpa1:
  ld a,e
  ld (SesEcl),a
  ld a,(hl)
  cp ':'         ; And its colon before
                 ; the text.
  scf
  ret nz         ; No colon after it: no
                 ; place.
  inc hl         ; Over the colon and
                 ; the blank after it.
  inc hl
  ld de,SesFlg
  ld a,(de)
  or SFERR       ; All parts good: a
                 ; place is held.
  ld (de),a
  or a           ; Clears carry for the
                 ; caller.
  ret

; Without TED.ERR, a set building flag
; records a successful completed build.

stRe5:
  ld hl,SesFlg
  bit 5,(hl)
  ret z          ; No build was running,
                 ; so nothing has
                 ; changed.
  ld a,(hl)      ; The flags as they
                 ; stand.

; A run key's flags go on, the rest
; are cleared.

  and SFRUN+SFWAIT
  or SFOK+SFBLD  ; A good build, and
                 ; held.
  ld (hl),a      ; The flags for a good
                 ; build. SesGod already
                 ; names its source.
  ret
