; Start-up, the choice of file and the
; cursor's place, then the overlay's
; text and its end, after which TED.PRJ
; is read and rewritten.

; Selects the file, line and
; message: a name on the tail first,
; then the bare rule: a bad TED.PRJ, an
; error not yet shown, the work file,
; MAIN, then the area's only .ASM. With
; none of those the buffer starts
; unnamed. Takes nothing. Returns the
; name in the Fcb, and StLine, StRest,
; StSta. Changes all.

stChos:
  ld a,(Fcb+1)
  cp ' '         ; Blank: no name on the
                 ; tail.
  jr z,.ch0      ; No name: the bare
                 ; rule.
  ld a,1         ; Marks a named start.
  ld (StTail0),a
  ld a,(MainNm)  ; Did TED.PRJ give a
                 ; MAIN?
  cp ' '
  jr nz,.ch02    ; MAIN stands, so
                 ; pending MAIN is not
                 ; used.
  ld a,(SesFl2)
  and 2          ; A chained open or
                 ; flip keeps pending
                 ; MAIN.
  jr nz,.ch02
  ld hl,SesPmn   ; A name typed on the
                 ; tail clears it.
  call stClrn

; A flip back to the work file gets
; its place.

.ch02:
  ld a,(SesFl2)  ; The second flags.
  and 1          ; The place flag.
  jr z,.ch03
  ld hl,(StLine)
  ld a,h
  or l
  jr nz,.ch03    ; A line on the tail
                 ; wins.
  ld hl,Fcb+1
  ld de,SesWrk
  ld b,11        ; All 11 must agree.
                 ; The tail's name must
                 ; be the work file's.

.ch04:
  ld a,(de)
  cp (hl)
  jr nz,.ch03    ; Different: a plain
                 ; open at the top.
  inc hl
  inc de
  djnz .ch04
  ld a,1         ; stPlac restores the
                 ; saved place.
  ld (StRest),a

; With a name, a bad TED.PRJ is only
; a message.

.ch03:
  ld hl,(StBad)  ; Was TED.PRJ bad?
  ld a,h
  or l
  ret z          ; Valid: nothing to
                 ; show.
  jr .chbt       ; Shared with the bare
                 ; rule. The bare rule
                 ; starts with a bad
                 ; TED.PRJ.

.ch0:
  ld hl,(StBad)
  ld a,h
  or l
  jr z,.ch1      ; Valid: on down the
                 ; rule.

; Open it at the bad line.

  ld (StLine),hl
  ld hl,StPnam
  call stSetf    ; The file to open. The
                 ; message, for either
                 ; kind of start.

.chbt:
  ld a,STAPRJ
  ld (StSta),a   ; Shown at the first
                 ; draw.
  ret

; An error held and not yet shown
; comes next.

.ch1:
  ld a,(SesFlg)

; Held, and not yet shown?

  and SFERR+SFSHO
  cp SFERR
  jr nz,.ch2     ; No: on down the rule.
  ld hl,SesEfl
  call stSetf    ; The error's file is
                 ; the one to open.

; The error's line and column.

  ld hl,(SesEln)

; For stPlac.

  ld (StLine),hl
  ld a,(SesEcl)
  ld (StCol),a   ; For stPlac too.
  ld a,2         ; If the file won't
                 ; load, the error goes.
  ld (StRest),a
  ld hl,SesFlg
  set 2,(hl)     ; Shown once. The next
                 ; bare start has the
                 ; place.
  ld a,STAERR
  ld (StSta),a   ; Shown at the first
                 ; draw.
  ret

; Then the work file, at its place.

.ch2:
  ld hl,SesWrk   ; The work file's name.
  ld a,(hl)
  cp ' '
  jr z,stCh3     ; None: on down the
                 ; rule.
  call stSetf    ; It reopens.
  ld a,1         ; stPlac restores its
                 ; place.
  ld (StRest),a

; Shows a failed build's text with no
; place, once: on the file that opens,
; work file or not, the shown flag set
; so the next start doesn't repeat it.
; Takes the session. Changes A, HL, the
; shown flag and StSta.

stNote:
  ld a,(SesFlg)
  and SFNOPL     ; A failed build with
                 ; no place, not yet
                 ; shown?
  cp SFBLD
  ret nz         ; Anything else has no
                 ; message.
  ld a,(SesTln)
  or a
  ret z          ; An empty record has
                 ; no text to show.
  ld hl,SesFlg
  set 2,(hl)     ; Shown once, on
                 ; whatever file opens.
  ld a,STAERR
  ld (StSta),a
  ret

; No work file: MAIN, then the
; only .ASM.

stCh3:
  call stNote    ; The text shows here
                 ; too, and only here.
  ld hl,MainNm   ; TED.PRJ's MAIN.
  ld a,(hl)
  cp ' '
  jr nz,stSetf   ; MAIN is the file.
  ld de,Dma      ; The search returns
                 ; directory records
                 ; here.
  call setDma    ; The Dma's four
                 ; directory entries.
  ld hl,TraFcb
  ld a,(SesDrv)  ; The drive stDrvs
                 ; opens on for a bare
                 ; start:
  ld (hl),a      ; the session's, 0 for
                 ; the current.
  inc hl         ; On to the name.
  ld b,8

; ????????.ASM matches every .ASM in
; the area.

.ch4:
  ld (hl),'?'    ; Any character
                 ; matches.
  inc hl
  djnz .ch4
  ld (hl),'A'    ; The type is fixed.
  inc hl
  ld (hl),'S'
  inc hl
  ld (hl),'M'
  ld c,17        ; Search for the first.
  rst $18        ; A is entry 0 to 3, or
                 ; 255.
  cp 4           ; 255 for none: the
                 ; buffer stays unnamed.
  ret nc
  push af        ; The first's place in
                 ; the Dma's four
                 ; entries.
  ld c,18        ; Search for the next.
  rst $18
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
                 ; the Dma.
  ld d,0
  ld hl,Dma
  add hl,de      ; HL at the entry's
                 ; 11-byte name.

; Sets the 11 bytes at HL as the file to
; open. Takes HL. Changes BC, DE, HL.

stSetf:
  ld de,Fcb+1    ; The Fcb's name field.
  ld bc,11
  ldir
  ret

; Places the cursor, the file loaded:
; the saved place, or the line and
; column asked for. The view then
; follows the cursor at the first draw.
; Takes StRest, StLine and StCol.
; Returns Cursor set, and Top for a
; saved place. Changes all.

stPlac:
  ld a,(StRest)  ; Set by stChos, 0 when
                 ; nothing is to
                 ; restore.
  dec a          ; Only 1 is a saved
                 ; place.
  jr nz,.pl1     ; 0 or 2: a line and
                 ; column.
  ld hl,(SesCur)
  call stClmp    ; A file changed
                 ; elsewhere may be
                 ; shorter.
  call stCrlf    ; Never between a CR
                 ; and its LF.
  ld (Cursor),hl
  ex de,hl       ; DE keeps the cursor.

; The saved top.

  ld hl,(SesVtp)
  or a
  sbc hl,de      ; Compares the two.
  add hl,de      ; HL restored, SBC's
                 ; carry kept.
  jr c,.pla1     ; A top before the
                 ; cursor stands.
  ex de,hl       ; A top past the cursor
                 ; becomes the cursor.
                 ; The top goes to its
                 ; line's start.

.pla1:
  call navLinSt
  ld (Top),hl
  ret

; A line and column, if any.

.pl1:

; The line asked for.

  ld bc,(StLine)
  ld a,b
  or c
  ret z          ; No requested line:
                 ; use the file start.
  ld de,(LoaLin)    ; The loader's note.
  ld hl,(Length)
  scf
  sbc hl,de      ; Carry: none, or the
                 ; empty line after a
                 ; final LF.
  ld hl,0        ; Line 1 is offset 0.
                 ; One line each time,
                 ; HL at the line's
                 ; start.
  jr c,.pw1      ; The walk decides.
  ex de,hl       ; The line's start.
  ld bc,1        ; Found: no walk.

.pw1:
  dec bc         ; Line 1 needs no walk.
  ld a,b
  or c
  jr z,.pw8      ; At the line asked
                 ; for.
  push bc
  push hl
  call navNexLi  ; HL the next line,
                 ; carry at the text's
                 ; end.
  pop de         ; This line's start,
                 ; for a walk past the
                 ; end.
  pop bc
  jr c,.pw7      ; No next line.
  push de        ; DE holds the line's
                 ; start.
  ld de,(Length)
  or a
  sbc hl,de      ; Compares HL with the
                 ; length.
  add hl,de      ; Leaves HL and the
                 ; zero flag from SBC.
  pop de
  jr nz,.pw1     ; Not the end: on to
                 ; the next line. Past
                 ; the end: the empty
                 ; line after a final LF
                 ; isn't a line, so the
                 ; last real one is
                 ; used.

.pw7:
  ex de,hl       ; HL at the last line's
                 ; start. Then along the
                 ; line, for a build
                 ; error.

.pw8:
  call edTopSt   ; Top and its line.
  ld a,(StCol)   ; The error's column.
  or a
  jr z,.pw9      ; No column.
  ld b,a         ; The count, from 1.
                 ; Column less one
                 ; bytes, to the line's
                 ; end.

.pw2:
  dec b          ; Column 1 is the
                 ; line's start.
  jr z,.pw9
  push bc
  push hl
  call bufBytAt  ; A the byte at HL,
                 ; carry at the text's
                 ; end.
  pop hl
  pop bc
  jr c,.pw9      ; The text's end.
  cp 13          ; The CR ends the line.
  jr z,.pw9
  cp 10          ; So does a bare LF.
  jr z,.pw9
  inc hl         ; One byte along.
  jr .pw2

; Wherever the walk stopped.

.pw9:

; The new cursor.

  ld (Cursor),hl
  ret

; Keeps the cursor from falling between
; a CR and its LF, moving it back over
; the CR. Takes HL. Returns HL. Changes
; A, BC, DE.

stCrlf:
  ld a,h
  or l
  ret z          ; Offset 0 has nothing
                 ; before it.
  push hl        ; bufBytAt doesn't keep
                 ; HL.
  call bufBytAt  ; A the byte at the
                 ; cursor.
  pop hl
  cp 10
  ret nz         ; Only an LF can follow
                 ; a CR.
  dec hl         ; The byte before it.
  push hl
  call bufBytAt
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

stClmp:

; The text's length.

  ld de,(Length)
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
; for bldTxt: the name alone, the
; way back.

StTplr:   DB    2,0
StTplt:   DB    "!",3,"TED",0

; Printed by function 9, which stops at
; the $.

StWatx:   DB    "Press a key$"

; TED.PRJ's keys in number order, each
; with its 0, and a 0 to end them.

StKeys:   DB    "MAIN",0,"ARGS",0,0

; TED.PRJ as the file to open, in
; Fcb form.

StPnam:   DB    "TED     PRJ"
PrjTyp:   DB    "PRJ"

; Any type, for the search of TED.???
; before the recovery.

StQtyp:   DB    "???"

; The keys a rewrite adds, padded so
; that their values line up.

StMkey:   DB    "MAIN   ",0

; Comment appended to a promoted
; MAIN entry, the build's tool after
; it, then the line's end.

StLear:   DB    " ; learned from ",0
StLend:   DB    13,10,0

; The announcement's front: 10 bytes,
; with no 0.

StaNt:    DB    "TED.PRJ: "

; What runError prints after the error's
; code: the line's end alone, or a bad
; byte's place before it, as
; " L12 C5". Its 15 bytes past
; the image hold the longest place.

LoaWhr:   DB    13,10,"$"

; The COM ends here. entry clears the
; RAM from here to TEXTBASE.
; EditorImageEnd

imgEnd:

; Variables of the start-up, past the
; image and LoaWhr's room, all gone
; with the overlay. entry clears them.

; The end of the name in the tail.

StWend    EQU   imgEnd+15

; TED.PRJ's bad line,
; 0 while it is valid.

StBad     EQU   StWend+2

; The line being read in TED.PRJ.

StPno     EQU   StBad+2

; The end of TED.PRJ's text in memory.

StPend    EQU   StPno+2

; The error's column, 0 for none.

StCol     EQU   StPend+2

; A bit for each key the file has given.

StSeen    EQU   StCol+1

; 1 when TED.PRJ exists.

StPhas    EQU   StSeen+1

; 1 restores the place,
; 2 goes to the error.

StRest    EQU   StPhas+1

; The keys added to the file so far.

StCoun    EQU   StRest+1

; 1 when TED.ERR was there to read.

StErrf    EQU   StCoun+1

; The message for the first draw.

StSta     EQU   StErrf+1

; 1 when the tail named a file.

StTail0   EQU   StSta+1

; TED.PRJ's ARGS value, 0 for none.

StaRgs    EQU   StTail0+1

; The tail's drive,
; 1 for A:, 0 for none.

StDrvt    EQU   StaRgs+2

; MAIN's drive, likewise.

StMdrv    EQU   StDrvt+1

; A refused byte's column.

LoaCol    EQU   StMdrv+1

; TED.PRJ's room follows them.
; EditorStartEnd

StaEnd    EQU   LoaCol+2
StPlim    EQU   StaEnd+1024

; The bytes entry clears after the
; first, from the image's end to the
; text.

CLRLEN    EQU   TEXTBASE-imgEnd-1
