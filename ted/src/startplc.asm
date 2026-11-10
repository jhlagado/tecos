; Start-up, the choice of file and the
; cursor's place, then the overlay's
; text and its end, after which THOR.PRJ
; is read and rewritten.

; Selects the file, line and
; message: a name on the tail first,
; then the bare rule: a bad THOR.PRJ, an
; error not yet shown, the work file,
; MAIN, then the area's only .ASM. With
; none of those the buffer starts
; unnamed. Takes nothing. Returns the
; name in the FCB, and STLINE, STREST,
; STSTA. Changes all.

STCHOS:
  ld a,(FCB+1)
  cp ' '         ; Blank: no name on the
                 ; tail.
  jr z,STCH0     ; No name: the bare
                 ; rule.
  ld a,1         ; Marks a named start.
  ld (STTAIL0),a
  ld a,(MAINNM)  ; Did THOR.PRJ give a
                 ; MAIN?
  cp ' '
  jr nz,STCH02   ; MAIN stands, so
                 ; pending MAIN is not
                 ; used.
  ld a,(SESFL2)
  and 2          ; A chained open or
                 ; flip keeps pending
                 ; MAIN.
  jr nz,STCH02
  ld hl,SESPMN   ; A name typed on the
                 ; tail clears it.
  call STCLRN

; A flip back to the work file gets
; its place.

STCH02:
  ld a,(SESFL2)  ; The second flags.
  and 1          ; The place flag.
  jr z,STCH03
  ld hl,(STLINE)
  ld a,h
  or l
  jr nz,STCH03   ; A line on the tail
                 ; wins.
  ld hl,FCB+1
  ld de,SESWRK
  ld b,11        ; All 11 must agree.
                 ; The tail's name must
                 ; be the work file's.

STCH04:
  ld a,(de)
  cp (hl)
  jr nz,STCH03   ; Different: a plain
                 ; open at the top.
  inc hl
  inc de
  djnz STCH04
  ld a,1         ; STPLAC restores the
                 ; saved place.
  ld (STREST),a

; With a name, a bad THOR.PRJ is only
; a message.

STCH03:
  ld hl,(STBAD)  ; Was THOR.PRJ bad?
  ld a,h
  or l
  ret z          ; Valid: nothing to
                 ; show.
  jr STCHBT      ; Shared with the bare
                 ; rule. The bare rule
                 ; starts with a bad
                 ; THOR.PRJ.

STCH0:
  ld hl,(STBAD)
  ld a,h
  or l
  jr z,STCH1     ; Valid: on down the
                 ; rule.

; Open it at the bad line.

  ld (STLINE),hl
  ld hl,STPNAM
  call STSETF    ; The file to open. The
                 ; message, for either
                 ; kind of start.

STCHBT:
  ld a,STAPRJ
  ld (STSTA),a   ; Shown at the first
                 ; draw.
  ret

; An error held and not yet shown
; comes next.

STCH1:
  ld a,(SESFLG)

; Held, and not yet shown?

  and SFERR+SFSHO
  cp SFERR
  jr nz,STCH2    ; No: on down the rule.
  ld hl,SESEFL
  call STSETF    ; The error's file is
                 ; the one to open.

; The error's line and column.

  ld hl,(SESELN)

; For STPLAC.

  ld (STLINE),hl
  ld a,(SESECL)
  ld (STCOL),a   ; For STPLAC too.
  ld a,2         ; If the file won't
                 ; load, the error goes.
  ld (STREST),a
  ld hl,SESFLG
  set 2,(hl)     ; Shown once. The next
                 ; bare start has the
                 ; place.
  ld a,STAERR
  ld (STSTA),a   ; Shown at the first
                 ; draw.
  ret

; Then the work file, at its place.

STCH2:
  ld hl,SESWRK   ; The work file's name.
  ld a,(hl)
  cp ' '
  jr z,STCH3     ; None: on down the
                 ; rule.
  call STSETF    ; It reopens.
  ld a,1         ; STPLAC restores its
                 ; place.
  ld (STREST),a

; Shows a failed build's text with no
; place, once: on the file that opens,
; work file or not, the shown flag set
; so the next start doesn't repeat it.
; Takes the session. Changes A, HL, the
; shown flag and STSTA.

STNOTE:
  ld a,(SESFLG)
  and SFNOPL     ; A failed build with
                 ; no place, not yet
                 ; shown?
  cp SFBLD
  ret nz         ; Anything else has no
                 ; message.
  ld a,(SESTLN)
  or a
  ret z          ; An empty record has
                 ; no text to show.
  ld hl,SESFLG
  set 2,(hl)     ; Shown once, on
                 ; whatever file opens.
  ld a,STAERR
  ld (STSTA),a
  ret

; No work file: MAIN, then the
; only .ASM.

STCH3:
  call STNOTE    ; The text shows here
                 ; too, and only here.
  ld hl,MAINNM   ; THOR.PRJ's MAIN.
  ld a,(hl)
  cp ' '
  jr nz,STSETF   ; MAIN is the file.
  ld de,DMA      ; The search returns
                 ; directory records
                 ; here.
  call SETDMA    ; The DMA's four
                 ; directory entries.
  ld hl,TRAFCB
  ld a,(SESDRV)  ; The drive STDRVS
                 ; opens on for a bare
                 ; start:
  ld (hl),a      ; the session's, 0 for
                 ; the current.
  inc hl         ; On to the name.
  ld b,8

; ????????.ASM matches every .ASM in
; the area.

STCH4:
  ld (hl),'?'    ; Any character
                 ; matches.
  inc hl
  djnz STCH4
  ld (hl),'A'    ; The type is fixed.
  inc hl
  ld (hl),'S'
  inc hl
  ld (hl),'M'
  ld c,17        ; Search for the first.
  call TRACAL    ; A is entry 0 to 3, or
                 ; 255.
  cp 4           ; 255 for none: the
                 ; buffer stays unnamed.
  ret nc
  push af        ; The first's place in
                 ; the DMA's four
                 ; entries.
  ld c,18        ; Search for the next.
  call TRACAL
  inc a          ; 255 means there was
                 ; no second.
  pop bc         ; B is the first's
                 ; entry number.
  ret nz         ; More than one: the
                 ; buffer stays unnamed.
  ld a,b
  rrca           ; Three rotates of 0 to
                 ; 3 multiply by 32,
  rrca           ; the size of a
                 ; directory entry.
  rrca
  add a,1        ; Past the entry's user
                 ; byte to its name.
  ld e,a         ; The entry's offset in
                 ; the DMA.
  ld d,0
  ld hl,DMA
  add hl,de      ; HL at the entry's
                 ; 11-byte name.

; Sets the 11 bytes at HL as the file to
; open. Takes HL. Changes BC, DE, HL.

STSETF:
  ld de,FCB+1    ; The FCB's name field.
  ld bc,11
  ldir
  ret

; Places the cursor, the file loaded:
; the saved place, or the line and
; column asked for. The view then
; follows the cursor at the first draw.
; Takes STREST, STLINE and STCOL.
; Returns CURSOR set, and TOP for a
; saved place. Changes all.

STPLAC:
  ld a,(STREST)  ; Set by STCHOS, 0 when
                 ; nothing is to
                 ; restore.
  dec a          ; Only 1 is a saved
                 ; place.
  jr nz,STPL1    ; 0 or 2: a line and
                 ; column.
  ld hl,(SESCUR)
  call STCLMP    ; A file changed
                 ; elsewhere may be
                 ; shorter.
  call STCRLF    ; Never between a CR
                 ; and its LF.
  ld (CURSOR),hl
  ex de,hl       ; DE keeps the cursor.

; The saved top.

  ld hl,(SESVTP)
  or a
  sbc hl,de      ; Compares the two.
  add hl,de      ; HL restored, SBC's
                 ; carry kept.
  jr c,STPLA1    ; A top before the
                 ; cursor stands.
  ex de,hl       ; A top past the cursor
                 ; becomes the cursor.
                 ; The top goes to its
                 ; line's start.

STPLA1:
  call NAVLINST
  ld (TOP),hl
  ret

; A line and column, if any.

STPL1:

; The line asked for.

  ld bc,(STLINE)
  ld a,b
  or c
  ret z          ; No requested line:
                 ; use the file start.
  ld hl,0        ; Line 1 is offset 0.
                 ; One line each time,
                 ; HL at the line's
                 ; start.

STPW1:
  dec bc         ; Line 1 needs no walk.
  ld a,b
  or c
  jr z,STPW8     ; At the line asked
                 ; for.
  push bc
  push hl
  call NAVNEXLI  ; HL the next line,
                 ; carry at the text's
                 ; end.
  pop de         ; This line's start,
                 ; for a walk past the
                 ; end.
  pop bc
  jr c,STPW7     ; No next line.
  push de        ; DE holds the line's
                 ; start.
  ld de,(LENGTH)
  or a
  sbc hl,de      ; Compares HL with the
                 ; length.
  add hl,de      ; Leaves HL and the
                 ; zero flag from SBC.
  pop de
  jr nz,STPW1    ; Not the end: on to
                 ; the next line. Past
                 ; the end: the empty
                 ; line after a final LF
                 ; isn't a line, so the
                 ; last real one is
                 ; used.

STPW7:
  ex de,hl       ; HL at the last line's
                 ; start. Then along the
                 ; line, for a build
                 ; error.

STPW8:
  ld a,(STCOL)   ; The error's column.
  or a
  jr z,STPW9     ; No column.
  ld b,a         ; The count, from 1.
                 ; Column less one
                 ; bytes, to the line's
                 ; end.

STPW2:
  dec b          ; Column 1 is the
                 ; line's start.
  jr z,STPW9
  push bc
  push hl
  call BUFBYTAT  ; A the byte at HL,
                 ; carry at the text's
                 ; end.
  pop hl
  pop bc
  jr c,STPW9     ; The text's end.
  cp 13          ; The CR ends the line.
  jr z,STPW9
  cp 10          ; So does a bare LF.
  jr z,STPW9
  inc hl         ; One byte along.
  jr STPW2

; Wherever the walk stopped.

STPW9:

; The new cursor.

  ld (CURSOR),hl
  ret

; Keeps the cursor from falling between
; a CR and its LF, moving it back over
; the CR. Takes HL. Returns HL. Changes
; A, BC, DE.

STCRLF:
  ld a,h
  or l
  ret z          ; Offset 0 has nothing
                 ; before it.
  push hl        ; BUFBYTAT doesn't keep
                 ; HL.
  call BUFBYTAT  ; A the byte at the
                 ; cursor.
  pop hl
  cp 10
  ret nz         ; Only an LF can follow
                 ; a CR.
  dec hl         ; The byte before it.
  push hl
  call BUFBYTAT
  pop hl
  cp 13
  ret z          ; The LF has its CR: HL
                 ; stays at the CR.
  inc hl         ; A bare LF: HL goes
                 ; back to it.
  ret

; Keeps HL no further than the text's
; end. Takes HL. Returns HL, and DE at
; the text's length unless it was cut,
; then at the old HL. Changes DE, HL.

STCLMP:

; The text's length.

  ld de,(LENGTH)
  or a
  sbc hl,de      ; Compares the two.
  add hl,de      ; HL restored, SBC's
                 ; carry kept.
  ret c          ; Before the end: it
                 ; stands.
  ex de,hl       ; Past the end: the
                 ; end.
  ret

; The line a run chains, as templates
; for BLDTXT: the name alone, the
; way back.

STTPLR:   DB    2,0
STTPLT:   DB    "!",3,"TED",0

; Printed by function 9, which stops at
; the $.

STWATX:   DB    "Press a key$"

; THOR.PRJ's keys in number order, each
; with its 0, and a 0 to end them.

STKEYS:   DB    "MAIN",0,"ARGS",0,0

; THOR.PRJ as the file to open, in
; FCB form.

STPNAM:   DB    "THOR    PRJ"
PRJTYP:   DB    "PRJ"

; Any type, for the search of THOR.???
; before the recovery.

STQTYP:   DB    "???"

; The keys a rewrite adds, padded so
; that their values line up.

STMKEY:   DB    "MAIN   ",0

; Comment appended to a promoted
; MAIN entry, the build's tool after
; it, then the line's end.

STLEAR:   DB    " ; learned from ",0
STLEND:   DB    13,10,0

; The announcement's front: 10 bytes,
; with no 0.

STANT:    DB    "THOR.PRJ: "

; EditorStartEnd

STAEND:
STPLIM    EQU   STAEND+1024
