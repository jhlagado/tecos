; Start-up, recovery and TED.PRJ: a
; rewrite cut short is put right, then
; the file is read whole and its keys
; checked by Edit's rules.

; Tells whether TED.xxx is there,
; leaving it open in the transaction Fcb
; with its attributes. Takes HL at the
; type. Returns zero when it isn't.
; Changes A, BC, DE, HL.

stHas:
  call thoFcb
  ld c,15        ; Open. Nothing is
                 ; written, so no close
                 ; is due.
  rst $18
  inc a          ; 255, not found, goes
                 ; to zero.
  ret

; Puts right a rewrite of TED.PRJ that
; was cut short. There are four states:
; TED.PR$ with TED.PRJ stopped before
; the renames, so TED.PR$ goes.
; TED.PR$ and TED.PRB with no TED.PRJ
; stopped between them, so the rename is
; finished and TED.PRB goes. TED.PRB
; with TED.PRJ stopped before the last
; delete, so TED.PRB goes. TED.PR$
; alone was a new file, so it goes, the
; keys still pending in the session. One
; search of TED.??? first tells whether
; TED.PR$ or TED.PRB is there at all,
; so a start with neither opens nothing
; here. Takes nothing. Changes A, BC,
; DE, HL.

stRecv:
  ld de,Dma      ; The search's entries
                 ; come to the Dma.
  call setDma
  ld hl,StQtyp   ; Any type: TED.???.
  call thoFcb
  ld c,17        ; Search for the first.
                 ; Each entry found, or
                 ; 255 at the end.

stRec3:
  rst $18
  inc a          ; 255, no more, goes to
                 ; zero.
  ret z          ; Neither file: nothing
                 ; to put right.
  dec a          ; The entry's number, 0
                 ; to 3, in the Dma.
  rrca           ; Times 32: three right
                 ; rotations of 0 to 3.
  rrca
  rrca
  ld hl,Dma+9    ; The entry's type.
  add a,l        ; The offset added to
                 ; the low byte,
  ld l,a         ; and any carry goes on
                 ; to H.
  jr nc,stRec4
  inc h

; HL at the type: PR$ or PRB means
; recovery. Any other TED file, or TED's
; own save files, does not.

stRec4:
  push hl
  ld de,PrTemp
  call stTypq
  pop hl
  jr z,stRec5    ; TED.PR$.
  ld de,PrBack
  call stTypq
  jr z,stRec5    ; TED.PRB: the
                 ; recovery runs. Not
                 ; one of them: the next
                 ; entry.

stRec6:
  ld c,18        ; Search for the next.
  jr stRec3

; One is left: the four states,
; by opens.

stRec5:
  ld hl,PrTemp
  call stHas
  jr z,stRec2    ; No TED.PR$: only
                 ; TED.PRB can be left.
  ld hl,PrjTyp
  call stHas
  jr nz,stRec1   ; TED.PRJ is whole, so
                 ; TED.PR$ is waste.
  ld hl,PrBack
  call stHas
  jr z,stRec1    ; TED.PR$ alone, a new
                 ; file not finished.
  ld hl,PrTemp   ; Between the renames:
                 ; TED.PR$ is the new
                 ; file.
  call thoFcb
  ld de,PrjTyp
  call stRen     ; TED.PR$ takes its
                 ; name, the new file
                 ; whole.
  jr stRec2      ; TED.PRB is what's
                 ; left now. A file that
                 ; didn't finish is
                 ; thrown away.

stRec1:
  ld hl,PrTemp   ; The unfinished file's
                 ; type.
  call stDel

; Stopped before the last delete,
; TED.PRB goes.

stRec2:
  ld hl,PrBack   ; TED.PRB's turn,
                 ; whichever state came
                 ; before.
  call stHas
  ret z
  ld hl,PrjTyp   ; TED.PRB with no
                 ; TED.PRJ is kept.
  call stHas
  ret z
  ld hl,PrBack   ; Falls into the
                 ; delete.

; Zero if the directory type at HL,
; attributes aside, is the type at DE.
; Changes A, B, DE, HL.

stTypq:
  ld b,3

stTyp1:
  ld a,(hl)
  and $7F
  ex de,hl
  cp (hl)
  ex de,hl
  ret nz
  inc hl
  inc de
  djnz stTyp1
  ret

; Deletes TED.xxx, unless it's
; read-only, where the BDOS would end
; the program. Takes HL at the type.
; Changes A, BC, DE, HL.

stDel:
  call stHas     ; Open, for its
                 ; attributes and its
                 ; presence.
  ret z          ; Nothing to delete.

; The type's first byte.

  ld a,(TraFcb+9)
  rlca           ; Its top bit marks a
                 ; read-only file.
  ret c          ; Read-only: left where
                 ; it is.
  ld c,19        ; Delete.
  rst $18        ; A is the delete's
                 ; result.
  ret

; Renames the file in the transaction
; Fcb to TED.xxx. Takes DE at the new
; type, with the old name in the Fcb.
; Returns A 255 on a failure. Changes A,
; BC, DE, HL.

stRen:
  push de        ; The type goes on
                 ; after the name.
  ld hl,ThoNam

; The new name sits in the Fcb's
; second half.

  ld de,TraFcb+16
  ld bc,9
  ldir
  pop hl
  ld c,3         ; B is 0 after LDIR.
  ldir           ; Its three bytes,
                 ; after the eight.
  ld c,23        ; Rename.
  rst $18        ; Returns A 255 if the
                 ; BDOS found no file.
  ret

; Reads TED.PRJ whole into the room
; after the overlay, then checks its
; lines. A file over 1,024 bytes is
; invalid at line 1. Takes nothing.
; Returns MainNm, StPend, StPhas, StSeen
; and StaRgs set, and StBad at any bad
; line. Changes all.

stPrj:
  ld hl,MainNm   ; MAIN stays absent
                 ; until a line gives
                 ; it.
  ld b,11

; One blank for each byte of the name.

stPr0:
  ld (hl),' '
  inc hl
  djnz stPr0
  ld hl,staEnd   ; An empty file ends
                 ; where the room
                 ; starts.

; The rewrite's add point, if nothing
; is read.

  ld (StPend),hl
  ld hl,PrjTyp
  call stHas     ; Is TED.PRJ there?
  ret z          ; No project file is a
                 ; valid state.
  ld a,1
  ld (StPhas),a  ; A rewrite renames any
                 ; old file.
  ld hl,staEnd   ; Records go here one
                 ; after another. Each
                 ; pass reads a record:
                 ; HL says where.

stPr1:
  ld de,StPlim   ; The room's limit,
                 ; 1,024 bytes.
  or a
  sbc hl,de      ; Compares HL with the
                 ; limit.
  add hl,de      ; HL restored, SBC's
                 ; carry kept.
  jr c,stPr10    ; Below the limit: the
                 ; record goes in the
                 ; room.

; Full: it fits only if the file
; ends here.

  push hl
  ld de,Dma      ; A last read, into the
                 ; Dma, to see the end.
  call setDma    ; Keeps the Dma away
                 ; from the room.
  ld c,20        ; Read one record.
  rst $18
  pop hl
  or a           ; Zero means there was
                 ; another record.
  jr nz,stPr2    ; Nonzero is the end of
                 ; the file: it fits.
  ld hl,1        ; Too long: invalid at
                 ; line 1.
  ld (StBad),hl
  ret

; There is room for the next record.

stPr10:
  push hl        ; HL is the next
                 ; record's place.
  ex de,hl       ; The record's place,
                 ; as the Dma.
  call setDma
  ld c,20        ; Read the next record.
  rst $18
  pop hl
  or a
  jr nz,stPr2    ; The end: HL is after
                 ; the last record read.
  ld de,128
  add hl,de
  jr stPr1

; All read: a ^Z ends a full
; last record.

stPr2:
  ld (hl),$1A
  ld de,Dma      ; The usual Dma, for
                 ; the session's turn.
  call setDma
  ld hl,staEnd   ; Now the lines, from
                 ; the text's start.
  ld de,0        ; The line number,
                 ; counted from 1. Each
                 ; line starts here, DE
                 ; the line before.

stPl0:
  inc de
  ld (StPno),de
  call stBlk
  cp $1A         ; The text ends at its
                 ; first ^Z.
  jr z,stPeof
  cp 13          ; An empty line.
  jr z,stPeol
  cp 10          ; Another, with no CR.
  jr z,stPeol
  cp ';'         ; A line that is all
                 ; comment.
  jr z,stPeol
  call stKey     ; C is the key's
                 ; number, HL after it.
  jr c,stPbad    ; An unknown key, or
                 ; one given twice.
  call stVal
  jr c,stPbad

; To the next line, whatever is left
; of this.

stPeol:
  ld a,(hl)
  cp $1A
  jr z,stPeof    ; The last line had no
                 ; line end.
  inc hl
  cp 10          ; The LF that ends this
                 ; line.
  jr nz,stPeol
  ld de,(StPno)  ; stKey and stVal use
                 ; DE.
  jr stPl0

; The rewrite adds new lines from here.

stPeof:
  ld (StPend),hl
  ret

; The line that failed is what
; StBad holds.

stPbad:
  ld hl,(StPno)  ; The line that was
                 ; being read.
  ld (StBad),hl
  ret

; Folds A to upper case, as Edit and the
; CCP fold names. Takes A. Returns A.
; Changes A.

stFold:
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
; recorded in StSeen. Changes A, BC,
; DE, HL.

stKey:
  ld de,StKeys   ; The table of known
                 ; keys.
  ld c,1         ; MAIN is key 1. One
                 ; key each time, from
                 ; the word's start.

stKe1:
  push hl

; Compares the word with this key, byte
; by byte.

stKe2:
  ld a,(de)
  or a
  jr z,stKe3     ; The key's 0: all of
                 ; it matched.
  ld a,(hl)
  call stFold    ; TED.PRJ's case
                 ; doesn't matter.
  ex de,hl       ; CP takes only (HL),
                 ; and DE has the key's
                 ; byte.
  cp (hl)
  ex de,hl
  jr nz,stKe5    ; Not this key.
  inc hl
  inc de
  jr stKe2

; The word must end, or MAINX would
; match MAIN.

stKe3:
  ld a,(hl)
  cp ' '         ; A blank ends the
                 ; word.
  jr z,stKe4
  cp 9           ; Tab.
  jr z,stKe4
  cp 13          ; CR.
  jr z,stKe4
  cp 10          ; LF.
  jr z,stKe4
  cp $1A         ; The end of the text.
  jr z,stKe4
  cp ';'         ; A comment.
  jr nz,stKe5

; A match. HL stays after the key.

stKe4:
  pop de         ; Drops the word's
                 ; start.
  ld a,1         ; Bit 0, rotated once
                 ; for each key.
  ld b,c

; The key's number becomes a bit, MAIN
; being 2.

stKe41:
  rlca
  djnz stKe41
  ld b,a         ; The key's bit, in B.
  ld a,(StSeen)
  and b
  scf            ; Given already: a key
                 ; twice is invalid.
  ret nz
  ld a,(StSeen)
  or b           ; The key's bit is
                 ; added.
  ld (StSeen),a  ; For the next line,
                 ; and for the
                 ; promotion.
  or a           ; Clears carry for a
                 ; good key.
  ret

; No match: over this key to the next.

stKe5:
  ld a,(de)      ; The rest of this
                 ; key's text.
  inc de
  or a
  jr nz,stKe5
  pop hl         ; Back to the word's
                 ; start.
  inc c
  ld a,(de)
  or a           ; An empty key ends the
                 ; table.
  jr nz,stKe1
  scf            ; Unknown.
  ret

; stVal parses the value of MAIN or
; ARGS, the two TED.PRJ keys. MAIN
; requires a filename, optionally with
; a drive. The stored name must pass
; the editor's filename rules. ARGS
; accepts any value.
; Takes HL after the key and C its
; number. Returns carry if the value is
; invalid. Changes A, BC, DE, HL.

stVal:
  call stBlk
  ld b,a         ; The value's first
                 ; byte.
  ld a,c
  cp 2           ; ARGS.
  jr nz,stVal1   ; Not ARGS: it is MAIN.

; Read at the run key: HL stays at it.

  ld (StaRgs),hl
  or a           ; Clears carry: any
                 ; ARGS is valid.
  ret

; MAIN, the one other key.

stVal1:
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
  call stDrvp    ; MAIN may name a
                 ; drive.
  ld (StMdrv),a
  ld de,MainNm   ; MAIN's value, kept
                 ; for the build key.
  call stName    ; Parsed into 11 bytes.
  push hl
  ld hl,MainNm
  call stNchk    ; Edit's rule, on the
                 ; parsed name.
  pop hl
  ret c          ; A name Edit's rule
                 ; refuses. Only a
                 ; comment may follow
                 ; the value.

stVend:
  call stBlk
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

stNchk:
  ld a,(hl)
  cp ' '         ; The first byte blank
                 ; means no name.
  scf            ; An empty name is
                 ; refused.
  ret z
  ld b,11        ; All 11 bytes of the
                 ; Fcb form. Each byte
                 ; that isn't a blank
                 ; must pass.

stNch1:
  ld a,(hl)
  cp ' '         ; Blanks are padding,
                 ; not characters.
  call nz,stNchr
  ret c          ; A character Edit
                 ; refuses.
  inc hl
  djnz stNch1
  dec hl         ; Back to the type's
                 ; three bytes.
  dec hl
  dec hl
  push hl        ; comExtEq moves it.
  ld de,BacExt
  call comExtEq  ; Zero if the type is
                 ; BAK.
  pop hl
  scf
  ret z          ; A save would make and
                 ; delete such a file.
  ld de,TemExt
  call comExtEq
  scf
  ret z          ; Refused: the type is
                 ; save's own.
  or a           ; Clears carry: the
                 ; name stands.
  ret

; Tests one name character against
; Edit's rule. Each comparison splits
; off a range, allowed or refused. Takes
; A. Returns carry if it's refused.
; Changes nothing but the flags.

stNchr:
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
  jr z,stNch8    ; - is allowed.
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
  jr nz,stNch8   ; ^ and what is past _
                 ; are allowed.
  scf            ; _ itself is refused.
  ret

; Allowed: carry clear.

stNch8:
  or a
  ret

; Parses NAME.EXT at HL, folded, into
; the 11 bytes at DE, spaces first.
; Takes HL and DE. Returns HL after the
; name and A the byte that ended it,
; with any dot lacking a type marked so
; that stNchk refuses it. Changes A, B,
; DE, HL.

stName:
  push de        ; Blanks first: an
                 ; absent part stays
                 ; absent.
  ld b,11
  ld a,' '

; One blank for each of the 11.

stNam0:
  ld (de),a      ; The field starts all
                 ; blank.
  inc de
  djnz stNam0
  pop de         ; DE back at the start
                 ; of the field.
  ld b,8         ; The name part holds
                 ; eight. One character
                 ; of the name part.

stNam1:
  call stNamc
  jr z,stNam3    ; The end, with no
                 ; type.
  cp '.'         ; A dot ends the name
                 ; part early.
  jr z,stNam2
  ld (de),a      ; Part of the name.
  inc de
  inc hl
  djnz stNam1
  ld a,(hl)      ; Eight taken: only a
                 ; dot may follow.
  cp '.'         ; A dot must follow all
                 ; eight.
  jr nz,stNam8   ; Not a dot: the name
                 ; ends, or is too long.
                 ; The type: B name
                 ; bytes are left to
                 ; skip.

stNam2:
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
  call stNamc
  jr nz,stNam5   ; A letter of the type:
                 ; stored at stNam5.

; A dot with no type: a character the
; name rule refuses, for stNchk.

  push af        ; A is the byte that
                 ; ended the name.
  ld a,'*'       ; Bad in any name, so
                 ; stNchk refuses it.
  ld (de),a
  pop af
  jr stNam3      ; HL stays on the byte
                 ; that ended the name.
                 ; The type's next
                 ; character.

stNam4:
  call stNamc    ; The type's next byte,
                 ; or its end.
  jr z,stNam3

; The first of the type joins here.

stNam5:
  ld (de),a      ; Stored in the type
                 ; field.
  inc de
  inc hl
  djnz stNam4

; Full, or a name too long: A is the
; next byte.

stNam8:
  ld a,(hl)      ; The byte that ended
                 ; it, for the caller.
                 ; Clears carry for
                 ; every way out.

stNam3:
  or a
  ret

; stNamc reads the next name character
; and folds it to upper case. Takes HL.
; Returns A the byte, zero set at the
; name's end. Changes A.

stNamc:
  ld a,(hl)
  call stFold    ; Name characters are
                 ; folded to upper case.
  cp ':'         ; Ends a name in
                 ; TED.ERR's
                 ; NAME.EXT:line.
  ret z          ; Zero: stName's caller
                 ; sees the colon.
  cp ' '+1
  jr c,stNamz    ; A blank or a control
                 ; ends it too.
  cp ';'         ; A semicolon ends a
                 ; name in TED.PRJ.
  ret nz         ; Any other byte is
                 ; part of the name. A
                 ; blank, a control or a
                 ; semicolon ends it.

stNamz:
  cp a           ; Zero set, A
                 ; unchanged.
  ret
