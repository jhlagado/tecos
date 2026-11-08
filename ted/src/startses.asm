; Start-up, the session and the build's
; result: THOR.SES into its record, then
; what THOR.ERR, or its absence, says
; about the last build.

; Reads THOR.SES into its record. A
; missing file, a failed read or a
; version that isn't the module's gives
; a fresh record. Takes nothing. Changes
; A, BC, DE, HL.

STSES:
  ld hl,SESTYP
  call STHAS
  jr z,STSE1     ; No session yet.
  ld de,SESREC   ; The one record lands
                 ; straight in place.
  call SETDMA
  ld c,20        ; Read it.
  call TRACAL
  ld b,a         ; The read's result,
                 ; over the DMA's reset.
  ld de,DMA      ; The DMA goes back
                 ; before the test.
  push bc
  call SETDMA
  pop af         ; The result, from B to
                 ; A.
  or a
  jr nz,STSE1    ; An empty file reads
                 ; as no session.
  ld a,(SESREC)  ; Offset 0 is the
                 ; record's version.
  cp SESVER      ; The version this
                 ; module writes.
  ret z          ; A good record stands
                 ; as read. Fresh: every
                 ; name absent, every
                 ; number 0.

STSE1:
  ld hl,SESREC
  ld (hl),SESVER
  inc hl         ; Offset 1, the work
                 ; file's name.
  ld b,78        ; Offsets 1 to 78 take
                 ; blanks. The words
                 ; among them are put
                 ; right after.

STSE2:
  ld (hl),' '
  inc hl
  djnz STSE2
  ld (hl),0      ; Offset 79, the second
                 ; flags,
  inc hl         ; 80, the drive,
  ld (hl),0
  inc hl         ; and 81, the text's
                 ; length.
  ld (hl),0
  ld hl,0        ; The words start at 0,
                 ; not at blanks.
  ld (SESCUR),hl
  ld (SESVTP),hl
  ld (SESELN),hl

; Two bytes: the column, then the flags.

  ld (SESECL),hl

; The previous file's place.

  ld (SESPCU),hl

; Its top.

  ld (SESPTP),hl
  xor a          ; The second flags.
  ld (SESFL2),a  ; No place and no
                 ; chain.
  ret

; Takes the build's result: THOR.ERR
; there means it failed, wherever TAS
; was run from. With no file the
; building flag means it was good, and
; with neither flag nor file nothing is
; known. A bare start shows the text.
; Takes nothing. Changes A, BC, DE, HL.

STRES:
  ld hl,ERRTYP
  call STHAS
  jp z,STRE5     ; No file: the flag
                 ; indicates success
                 ; only if a build was
                 ; in progress.
  ld de,DMA
  call SETDMA
  ld a,$1A       ; An empty file's read
                 ; leaves this: no text.
  ld (DMA),a
  ld c,20
  call TRACAL    ; The first record, if
                 ; the file has one.
  ld a,1         ; The file goes after
                 ; the session is
                 ; written.
  ld (STERRF),a
  ld hl,SESFLG
  ld a,(hl)      ; The flags as the
                 ; build left them.
  and SFCHG      ; Only the changed flag
                 ; outlives a failed
                 ; build.
  or SFBLD       ; A build is held, its
                 ; result bit clear.
  ld (hl),a
  call STRPAR    ; A place, if the line
                 ; gives one.
  jr nc,STRE1    ; NC: HL is at the text
                 ; after the place.
  ld hl,DMA      ; No place: the whole
                 ; line is the text. Up
                 ; to 46 characters as
                 ; the session's text.

STRE1:
  ld de,SESTXT   ; The session's field
                 ; for the text.
  ld b,0         ; Counts them. Stops at
                 ; a CR or ^Z, or at the
                 ; field's end.

STRE2:
  ld a,(hl)
  cp 13          ; A CR ends the
                 ; diagnostic.
  jr z,STRE3
  cp $1A         ; So does ^Z, in a
                 ; record with no CR.
  jr z,STRE3
  ld (de),a      ; One character of the
                 ; text.
  inc de
  inc hl
  inc b
  ld a,b         ; The count so far.
  cp SOTMAX      ; The field holds no
                 ; more.
  jr c,STRE2

; The text is in: its length, then if
; it shows.

STRE3:
  ld a,b
  ld (SESTLN),a  ; STAERM prints by this
                 ; byte.
  ld a,(FCB+1)   ; Blank means a bare
                 ; start.
  cp ' '
  ret nz         ; A name on the tail:
                 ; it stays in the
                 ; session.
  ld a,STAERR    ; The code that prints
                 ; the session's text.
  ld (STSTA),a   ; Shown at the first
                 ; draw.
  ret

; Parses NAME.EXT:line:col: text from
; THOR.ERR's record. A record naming no
; place is a failed build with nothing
; to open. Takes the record at DMA.
; Returns HL at the text with the place
; in the session and SFERR set, or carry
; for no place. Changes A, BC, DE, HL.

STRPAR:
  ld hl,DMA      ; The diagnostic's
                 ; first bytes.
  ld de,SESEFL   ; The error's file.
  call STNAME    ; HL after the name.
  cp ':'         ; A is the byte that
                 ; ended the name.
  scf
  ret nz         ; No colon: the record
                 ; names no place.
  push hl
  ld hl,SESEFL
  call STNCHK    ; The name must pass
                 ; Edit's rule.
  pop hl
  ret c          ; Refused: no place.
  inc hl         ; Over the colon.
  call STDEC     ; The line number.
  ret c          ; Not a line number.
  ld a,d
  or e
  scf            ; Line 0 isn't a place.
  ret z

; The line, into the record.

  ld (SESELN),de
  ld a,(hl)
  cp ':'
  scf            ; The line must end in
                 ; a colon.
  ret nz
  inc hl         ; Over the line's
                 ; colon.
  call STDEC     ; The column.
  ret c          ; Not a column.
  ld a,d
  or a           ; Under 256 fits as it
                 ; stands.
  jr z,STRPA1    ; Fits one byte.
  ld e,255       ; A larger column is
                 ; held as 255. The
                 ; column's byte goes in
                 ; the record.

STRPA1:
  ld a,e
  ld (SESECL),a
  ld a,(hl)
  cp ':'         ; And its colon before
                 ; the text.
  scf
  ret nz         ; No colon after it: no
                 ; place.
  inc hl         ; Over the colon and
                 ; the blank after it.
  inc hl
  ld de,SESFLG
  ld a,(de)
  or SFERR       ; All parts good: a
                 ; place is held.
  ld (de),a
  or a           ; Clears carry for the
                 ; caller.
  ret

; Without THOR.ERR, a set building flag
; records a successful completed build.

STRE5:
  ld hl,SESFLG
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
                 ; build.
  ld hl,SESBLT   ; The last build is the
                 ; last good build.
  ld de,SESGOD
  ld bc,11
  ldir
  ret
