; Start-up, recovery and THOR.PRJ: a
; rewrite cut short is put right, then
; the file is read whole and its keys
; checked by Edit's rules.

; Tells whether THOR.xxx is there,
; leaving it open in the transaction FCB
; with its attributes. Takes HL at the
; type. Returns zero when it isn't.
; Changes A, BC, DE, HL.

STHAS:
  call THOFCB
  ld c,15        ; Open. Nothing is
                 ; written, so no close
                 ; is due.
  call TRACAL
  inc a          ; 255, not found, goes
                 ; to zero.
  ret

; Puts right a rewrite of THOR.PRJ that
; was cut short. There are four states:
; THOR.$$$ with THOR.PRJ stopped before
; the renames, so THOR.$$$ goes.
; THOR.$$$ and THOR.BAK with no THOR.PRJ
; stopped between them, so the rename is
; finished and THOR.BAK goes. THOR.BAK
; with THOR.PRJ stopped before the last
; delete, so THOR.BAK goes. THOR.$$$
; alone was a new file, so it goes, the
; keys still pending in the session. One
; search of THOR.??? first tells whether
; THOR.$$$ or THOR.BAK is there at all,
; so a start with neither opens nothing
; here. Takes nothing. Changes A, BC,
; DE, HL.

STRECV:
  ld de,DMA      ; The search's entries
                 ; come to the DMA.
  call SETDMA
  ld hl,STQTYP   ; Any type: THOR.???.
  call THOFCB
  ld c,17        ; Search for the first.
                 ; Each entry found, or
                 ; 255 at the end.

STREC3:
  call TRACAL
  inc a          ; 255, no more, goes to
                 ; zero.
  ret z          ; Neither file: nothing
                 ; to put right.
  dec a          ; The entry's number, 0
                 ; to 3, in the DMA.
  rrca           ; Times 32: three right
                 ; rotations of 0 to 3.
  rrca
  rrca
  ld hl,DMA+9    ; The entry's type.
  add a,l        ; The offset added to
                 ; the low byte,
  ld l,a         ; and any carry goes on
                 ; to H.
  jr nc,STREC4
  inc h

; HL at the type: $$$ or BAK
; means recovery.

STREC4:
  ld a,(hl)
  and $7F        ; Without the read-only
                 ; bit.
  cp '$'         ; Only THOR.$$$ starts
                 ; with a $.
  jr z,STREC5
  cp 'B'         ; THOR.BAK is the
                 ; other.
  jr nz,STREC6
  inc hl
  ld a,(hl)
  and $7F        ; Its second letter,
                 ; without the
                 ; attribute.
  cp 'A'
  jr nz,STREC6
  inc hl         ; On to the last
                 ; letter.
  ld a,(hl)
  and $7F
  cp 'K'
  jr z,STREC5    ; THOR.BAK: the
                 ; recovery runs. Not
                 ; one of them: the next
                 ; entry.

STREC6:
  ld c,18        ; Search for the next.
  jr STREC3

; One is left: the four states,
; by opens.

STREC5:
  ld hl,TEMEXT
  call STHAS
  jr z,STREC2    ; No THOR.$$$: only
                 ; THOR.BAK can be left.
  ld hl,PRJTYP
  call STHAS
  jr nz,STREC1   ; THOR.PRJ is whole, so
                 ; THOR.$$$ is waste.
  ld hl,BACEXT
  call STHAS
  jr z,STREC1    ; THOR.$$$ alone, a new
                 ; file not finished.
  ld hl,TEMEXT   ; Between the renames:
                 ; THOR.$$$ is the new
                 ; file.
  call THOFCB
  ld de,PRJTYP
  call STREN     ; THOR.$$$ takes its
                 ; name, the new file
                 ; whole.
  jr STREC2      ; THOR.BAK is what's
                 ; left now. A file that
                 ; didn't finish is
                 ; thrown away.

STREC1:
  ld hl,TEMEXT   ; The unfinished file's
                 ; type.
  call STDEL

; Stopped before the last delete,
; THOR.BAK goes.

STREC2:
  ld hl,BACEXT   ; THOR.BAK's turn,
                 ; whichever state came
                 ; before.
  call STHAS
  ret z
  ld hl,PRJTYP   ; THOR.BAK with no
                 ; THOR.PRJ is kept.
  call STHAS
  ret z
  ld hl,BACEXT   ; Falls into the
                 ; delete.

; Deletes THOR.xxx, unless it's
; read-only, where the BDOS would end
; the program. Takes HL at the type.
; Changes A, BC, DE, HL.

STDEL:
  call STHAS     ; Open, for its
                 ; attributes and its
                 ; presence.
  ret z          ; Nothing to delete.

; The type's first byte.

  ld a,(TRAFCB+9)
  rlca           ; Its top bit marks a
                 ; read-only file.
  ret c          ; Read-only: left where
                 ; it is.
  ld c,19        ; Delete.
  jp TRACAL      ; A is the delete's
                 ; result.

; Renames the file in the transaction
; FCB to THOR.xxx. Takes DE at the new
; type, with the old name in the FCB.
; Returns A 255 on a failure. Changes A,
; BC, DE, HL.

STREN:
  push de        ; The type goes on
                 ; after the name.
  ld hl,THONAM

; The new name sits in the FCB's
; second half.

  ld de,TRAFCB+16
  ld bc,9
  ldir
  pop hl
  ld c,3         ; B is 0 after LDIR.
  ldir           ; Its three bytes,
                 ; after the eight.
  ld c,23        ; Rename.
  jp TRACAL      ; Returns A 255 if the
                 ; BDOS found no file.

; Reads THOR.PRJ whole into the room
; after the overlay, then checks its
; lines. A file over 1,024 bytes is
; invalid at line 1. Takes nothing.
; Returns MAINNM, STPEND, STPHAS, STSEEN
; and STARGS set, and STBAD at any bad
; line. Changes all.

STPRJ:
  ld hl,MAINNM   ; MAIN stays absent
                 ; until a line gives
                 ; it.
  ld b,11

; One blank for each byte of the name.

STPR0:
  ld (hl),' '
  inc hl
  djnz STPR0
  ld hl,STAEND   ; An empty file ends
                 ; where the room
                 ; starts.

; The rewrite's add point, if nothing
; is read.

  ld (STPEND),hl
  ld hl,PRJTYP
  call STHAS     ; Is THOR.PRJ there?
  ret z          ; No project file is a
                 ; valid state.
  ld a,1
  ld (STPHAS),a  ; A rewrite renames any
                 ; old file.
  ld hl,STAEND   ; Records go here one
                 ; after another. Each
                 ; pass reads a record:
                 ; HL says where.

STPR1:
  ld de,STPLIM   ; The room's limit,
                 ; 1,024 bytes.
  or a
  sbc hl,de      ; Compares HL with the
                 ; limit.
  add hl,de      ; HL restored, SBC's
                 ; carry kept.
  jr c,STPR10    ; Below the limit: the
                 ; record goes in the
                 ; room.

; Full: it fits only if the file
; ends here.

  push hl
  ld de,DMA      ; A last read, into the
                 ; DMA, to see the end.
  call SETDMA    ; Keeps the DMA away
                 ; from the room.
  ld c,20        ; Read one record.
  call TRACAL
  pop hl
  or a           ; Zero means there was
                 ; another record.
  jr nz,STPR2    ; Nonzero is the end of
                 ; the file: it fits.
  ld hl,1        ; Too long: invalid at
                 ; line 1.
  ld (STBAD),hl
  ret

; There is room for the next record.

STPR10:
  push hl        ; HL is the next
                 ; record's place.
  ex de,hl       ; The record's place,
                 ; as the DMA.
  call SETDMA
  ld c,20        ; Read the next record.
  call TRACAL
  pop hl
  or a
  jr nz,STPR2    ; The end: HL is after
                 ; the last record read.
  ld de,128
  add hl,de
  jr STPR1

; All read: a ^Z ends a full
; last record.

STPR2:
  ld (hl),$1A
  ld de,DMA      ; The usual DMA, for
                 ; the session's turn.
  call SETDMA
  ld hl,STAEND   ; Now the lines, from
                 ; the text's start.
  ld de,0        ; The line number,
                 ; counted from 1. Each
                 ; line starts here, DE
                 ; the line before.

STPL0:
  inc de
  ld (STPNO),de
  call STBLK
  cp $1A         ; The text ends at its
                 ; first ^Z.
  jr z,STPEOF
  cp 13          ; An empty line.
  jr z,STPEOL
  cp 10          ; Another, with no CR.
  jr z,STPEOL
  cp ';'         ; A line that is all
                 ; comment.
  jr z,STPEOL
  call STKEY     ; C is the key's
                 ; number, HL after it.
  jr c,STPBAD    ; An unknown key, or
                 ; one given twice.
  call STVAL
  jr c,STPBAD

; To the next line, whatever is left
; of this.

STPEOL:
  ld a,(hl)
  cp $1A
  jr z,STPEOF    ; The last line had no
                 ; line end.
  inc hl
  cp 10          ; The LF that ends this
                 ; line.
  jr nz,STPEOL
  ld de,(STPNO)  ; STKEY and STVAL use
                 ; DE.
  jr STPL0

; The rewrite adds new lines from here.

STPEOF:
  ld (STPEND),hl
  ret

; The line that failed is what
; STBAD holds.

STPBAD:
  ld hl,(STPNO)  ; The line that was
                 ; being read.
  ld (STBAD),hl
  ret

; Folds A to upper case, as Edit and the
; CCP fold names. Takes A. Returns A.
; Changes A.

STFOLD:
  cp 'a'
  ret c          ; Below the lower-case
                 ; letters.
  cp 'z'+1
  ret nc         ; Above them.
  and $DF        ; Bit 5 is all that
                 ; differs.
  ret

; Reads a line's key. Takes HL at its
; first word. Returns C the key's number
; from 1 and HL after it, or carry if
; it's unknown or given twice, which is
; recorded in STSEEN. Changes A, BC,
; DE, HL.

STKEY:
  ld de,STKEYS   ; The table of known
                 ; keys.
  ld c,1         ; MAIN is key 1. One
                 ; key each time, from
                 ; the word's start.

STKE1:
  push hl

; Compares the word with this key, byte
; by byte.

STKE2:
  ld a,(de)
  or a
  jr z,STKE3     ; The key's 0: all of
                 ; it matched.
  ld a,(hl)
  call STFOLD    ; THOR.PRJ's case
                 ; doesn't matter.
  ex de,hl       ; CP takes only (HL),
                 ; and DE has the key's
                 ; byte.
  cp (hl)
  ex de,hl
  jr nz,STKE5    ; Not this key.
  inc hl
  inc de
  jr STKE2

; The word must end, or MAINX would
; match MAIN.

STKE3:
  ld a,(hl)
  cp ' '         ; A blank ends the
                 ; word.
  jr z,STKE4
  cp 9           ; Tab.
  jr z,STKE4
  cp 13          ; CR.
  jr z,STKE4
  cp 10          ; LF.
  jr z,STKE4
  cp $1A         ; The end of the text.
  jr z,STKE4
  cp ';'         ; A comment.
  jr nz,STKE5

; A match. HL stays after the key.

STKE4:
  pop de         ; Drops the word's
                 ; start.
  ld a,1         ; Bit 0, rotated once
                 ; for each key.
  ld b,c

; The key's number becomes a bit, MAIN
; being 2.

STKE41:
  rlca
  djnz STKE41
  ld b,a         ; The key's bit, in B.
  ld a,(STSEEN)
  and b
  scf            ; Given already: a key
                 ; twice is invalid.
  ret nz
  ld a,(STSEEN)
  or b           ; The key's bit is
                 ; added.
  ld (STSEEN),a  ; For the next line,
                 ; and for the
                 ; promotion.
  or a           ; Clears carry for a
                 ; good key.
  ret

; No match: over this key to the next.

STKE5:
  ld a,(de)      ; The rest of this
                 ; key's text.
  inc de
  or a
  jr nz,STKE5
  pop hl         ; Back to the word's
                 ; start.
  inc c
  ld a,(de)
  or a           ; An empty key ends the
                 ; table.
  jr nz,STKE1
  scf            ; Unknown.
  ret

; STVAL parses the value of MAIN or
; ARGS, the two THOR.PRJ keys. MAIN
; requires a filename, optionally with
; a drive. The stored name must pass
; the editor's filename rules. ARGS
; accepts any value.
; Takes HL after the key and C its
; number. Returns carry if the value is
; invalid. Changes A, BC, DE, HL.

STVAL:
  call STBLK
  ld b,a         ; The value's first
                 ; byte.
  ld a,c
  cp 2           ; ARGS.
  jr nz,STVAL1   ; Not ARGS: it is MAIN.

; Read at the run key: HL stays at it.

  ld (STARGS),hl
  or a           ; Clears carry: any
                 ; ARGS is valid.
  ret

; MAIN, the one other key.

STVAL1:
  ld a,b         ; An empty value is
                 ; invalid.
  cp ' '+1       ; Controls and blanks
                 ; mean nothing is
                 ; there.
  ret c
  cp ';'
  scf            ; A comment here means
                 ; no value was given.
  ret z
  call STDRVP    ; MAIN may name a
                 ; drive.
  ld (STMDRV),a
  ld de,MAINNM   ; MAIN's value, kept
                 ; for the build key.
  call STNAME    ; Parsed into 11 bytes.
  push hl
  ld hl,MAINNM
  call STNCHK    ; Edit's rule, on the
                 ; parsed name.
  pop hl
  ret c          ; A name Edit's rule
                 ; refuses. Only a
                 ; comment may follow
                 ; the value.

STVEND:
  call STBLK
  cp ' '         ; Below a blank is a
                 ; control or line end.
  ccf            ; Clear carry for a
                 ; control: the line
                 ; ends.
  ret nc
  cp ';'
  ret z          ; A comment, carry
                 ; clear from CP.
  scf            ; Anything else after
                 ; the value is invalid.
  ret

; Applies Edit's name rule to the 11
; bytes at HL. Takes HL. Returns carry
; if they are invalid: no name, a bad
; character, or the type BAK or $$$.
; Changes A, B, DE, HL.

STNCHK:
  ld a,(hl)
  cp ' '         ; The first byte blank
                 ; means no name.
  scf            ; An empty name is
                 ; refused.
  ret z
  ld b,11        ; All 11 bytes of the
                 ; FCB form. Each byte
                 ; that isn't a blank
                 ; must pass.

STNCH1:
  ld a,(hl)
  cp ' '         ; Blanks are padding,
                 ; not characters.
  call nz,STNCHR
  ret c          ; A character Edit
                 ; refuses.
  inc hl
  djnz STNCH1
  dec hl         ; Back to the type's
                 ; three bytes.
  dec hl
  dec hl
  push hl        ; COMEXTEQ moves it.
  ld de,BACEXT
  call COMEXTEQ  ; Zero if the type is
                 ; BAK.
  pop hl
  scf
  ret z          ; A save would make and
                 ; delete such a file.
  ld de,TEMEXT
  call COMEXTEQ
  scf
  ret z          ; Refused: the type is
                 ; SAVE's own.
  or a           ; Clears carry: the
                 ; name stands.
  ret

; Tests one name character against
; Edit's rule. Each comparison splits
; off a range, allowed or refused. Takes
; A. Returns carry if it's refused.
; Changes nothing but the flags.

STNCHR:
  cp '!'
  ret c          ; Controls and the
                 ; blank are refused.
  cp $7F
  ccf            ; DEL and above are
                 ; refused.
  ret c
  cp '*'
  ccf            ; ! to ) are allowed.
  ret nc
  cp '-'
  ret c          ; * + , are refused.
  jr z,STNCH8    ; - is allowed.
  cp '0'
  ret c          ; . and / are refused.
  cp ':'
  ccf            ; Digits are allowed.
  ret nc
  cp '@'
  ret c          ; : to ? are refused.
  cp '['

;@ and the letters are allowed.

  ccf
  ret nc
  cp '^'
  ret c          ; [ \ ] are refused.
  cp '_'         ; Only _ remains to
                 ; refuse.
  jr nz,STNCH8   ; ^ and what is past _
                 ; are allowed.
  scf            ; _ itself is refused.
  ret

; Allowed: carry clear.

STNCH8:
  or a
  ret

; Parses NAME.EXT at HL, folded, into
; the 11 bytes at DE, spaces first.
; Takes HL and DE. Returns HL after the
; name and A the byte that ended it,
; with any dot lacking a type marked so
; that STNCHK refuses it. Changes A, B,
; DE, HL.

STNAME:
  push de        ; Blanks first: an
                 ; absent part stays
                 ; absent.
  ld b,11
  ld a,' '

; One blank for each of the 11.

STNAM0:
  ld (de),a      ; The field starts all
                 ; blank.
  inc de
  djnz STNAM0
  pop de         ; DE back at the start
                 ; of the field.
  ld b,8         ; The name part holds
                 ; eight. One character
                 ; of the name part.

STNAM1:
  call STNAMC
  jr z,STNAM3    ; The end, with no
                 ; type.
  cp '.'         ; A dot ends the name
                 ; part early.
  jr z,STNAM2
  ld (de),a      ; Part of the name.
  inc de
  inc hl
  djnz STNAM1
  ld a,(hl)      ; Eight taken: only a
                 ; dot may follow.
  cp '.'         ; A dot must follow all
                 ; eight.
  jr nz,STNAM8   ; Not a dot: the name
                 ; ends, or is too long.
                 ; The type: B name
                 ; bytes are left to
                 ; skip.

STNAM2:
  inc hl         ; Over the dot.
  ld a,e         ; DE plus the B bytes
                 ; left reaches the
                 ; type.
  add a,b        ; B more bytes along.
  ld e,a
  ld a,d
  adc a,0        ; The carry into the
                 ; high byte.
  ld d,a
  ld b,3         ; The type holds three.
  call STNAMC
  jr nz,STNAM5   ; A letter of the type:
                 ; stored at STNAM5.

; A dot with no type: a character the
; name rule refuses, for STNCHK.

  push af        ; A is the byte that
                 ; ended the name.
  ld a,'*'       ; Bad in any name, so
                 ; STNCHK refuses it.
  ld (de),a
  pop af
  jr STNAM3      ; HL stays on the byte
                 ; that ended the name.
                 ; The type's next
                 ; character.

STNAM4:
  call STNAMC    ; The type's next byte,
                 ; or its end.
  jr z,STNAM3

; The first of the type joins here.

STNAM5:
  ld (de),a      ; Stored in the type
                 ; field.
  inc de
  inc hl
  djnz STNAM4

; Full, or a name too long: A is the
; next byte.

STNAM8:
  ld a,(hl)      ; The byte that ended
                 ; it, for the caller.
                 ; Clears carry for
                 ; every way out.

STNAM3:
  or a
  ret

; STNAMC reads the next name character
; and folds it to upper case. Takes HL.
; Returns A the byte, zero set at the
; name's end. Changes A.

STNAMC:
  ld a,(hl)
  call STFOLD    ; Name characters are
                 ; folded to upper case.
  cp ':'         ; Ends a name in
                 ; THOR.ERR's
                 ; NAME.EXT:line.
  ret z          ; Zero: STNAME's caller
                 ; sees the colon.
  cp ' '+1
  jr c,STNAMZ    ; A blank or a control
                 ; ends it too.
  cp ';'         ; A semicolon ends a
                 ; name in THOR.PRJ.
  ret nz         ; Any other byte is
                 ; part of the name. A
                 ; blank, a control or a
                 ; semicolon ends it.

STNAMZ:
  cp a           ; Zero set, A
                 ; unchanged.
  ret
