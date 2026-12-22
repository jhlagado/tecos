; The statement loop: each source line
; becomes a label, an equate, a
; directive or an instruction. The
; source pointer stays in HL throughout
; the parser.

; newLine starts a line with HL at its
; first byte. It slides the source
; window if the line starts too near the
; window's end, keeps the line's start
; for error columns, counts the line and
; checks the room.

newLine:
  ld a,h
  cp WNLIMH      ; Does this line start
                 ; on the last page?

; Yes: the window moves on, a
; page ahead.

  call nc,refill
  ld (LINEP),hl  ; Columns are measured
                 ; from this address.
  ld (ERRP),hl   ; An error now points
                 ; at the line's start.

; LINENO counts every source line.

  ld de,(LINENO)
  inc de
  ld (LINENO),de

  call roomQ     ; Room for the line's
                 ; bytes, before it is
                 ; read.

; stmt reads the statement on this line.
; It reads the first name and checks
; whether it is a label, an instruction,
; a directive or the name of an equate,
; and leaves for the routine that
; handles that. A blank line goes
; straight on.

stmt:
  call skipB
  call tsLine0   ; A line for the TBG.
  ld (ERRP),hl   ; Errors in this
                 ; statement point here.
  ld (MNPOS),hl  ; Form errors will name
                 ; the operation.
  cp '%'         ; % at a line's start
                 ; is a directive.
  jp z,percent
  call eolQ      ; A comment, or
                 ; nothing, on the line.
  jp z,lineEnd   ; On to the next line.
  cp '.'         ; A period starts a
                 ; private name.
  jr z,.priv

; Fold the byte through the class table.

  ld d,HIGH(CLS)
  ld e,a
  ld a,(de)      ; The byte's class.
  cp 'A'         ; A class of 'A' or
                 ; above is a letter or
                 ; _.
  jp c,erBeg     ; Nothing else starts a
                 ; statement.
  xor a          ; A of zero marks a
                 ; global name.
  jr .name

.priv:
  inc hl         ; Past the period.
  call nameQ     ; A name must follow
                 ; it.
  ld a,1         ; A of one marks a
                 ; private name.

.name:
  call getNmA    ; PRIVF from A, which
                 ; selects the symbol
                 ; table, and the name.
  call tsName    ; The name, folded,
                 ; into NAMBUF.
  call skipB     ; What follows the
                 ; name?
  cp ':'         ; A colon makes it a
                 ; label, whatever it
                 ; spells.
  jr z,doLabel   ; So LD: is a legal
                 ; label.
  ld a,(PRIVF)   ; A private name cannot
                 ; be an operation.
  or a
  jr nz,.equ
  call mnLook    ; Z and DE at the entry
                 ; if it is an
                 ; operation.
  jr z,operate

.equ:
  call isEqu     ; Otherwise only NAME
                 ; EQU value is left.
  jp nz,erUnk    ; Nothing it could be.

; doEqu finishes NAME EQU value with HL
; at the value. The symbol record comes
; first since evaluating the value
; reuses NAMBUF. The value must be known
; now; an equate leaves the private
; scope open.

doEqu:
  call tsEqu     ; An equate's record.
  push hl        ; The source waits
                 ; while the record is
                 ; found.
  call lookup
  call tsDef     ; HL is the name's
                 ; record.
  ex (sp),hl     ; The record waits; HL
  call tsS       ; Its value's text.
                 ; is the source again.
  call expr
  call tsD0      ; C:DE and B are the
                 ; value.
  bit 7,b        ; Bit 7 of the kind:
                 ; not known yet.
  jp nz,erKnow   ; An equate's value
                 ; must be known now.
  ex (sp),hl     ; HL is the record, the
                 ; source on the stack.
  call define    ; This also patches
                 ; what waits on the
                 ; name.
  pop hl         ; The source again.
  jr stmtEnd     ; The statement ends
                 ; here.

; doLabel defines the name in NAMBUF as
; a label, HL at its colon. LABEL: EQU
; value is an equate after all. A global
; label closes the private scope first.
; If an operation follows the label on
; the line it is run from here.

doLabel:
  inc hl         ; Past the colon.
  call skipB     ; What follows the
                 ; colon?
  call isEqu     ; LABEL: EQU value is
                 ; an equate after all.
  jr z,doEqu
  push hl        ; The source waits over
                 ; the definition.
  ld a,(PRIVF)
  or a           ; Non-zero: a private
                 ; label.

; A private label stays in its scope.

  jr nz,.private
  call closeSc   ; A global label ends
                 ; the last scope.
  ld a,1         ; Private labels are
                 ; legal from now on.
  ld (SCOPE),a   ; SCOPE marks the start
                 ; of a global label's
                 ; private scope.

.private:
  call lookup
  call tsDef     ; HL is the label's
                 ; record.
  push hl
  call here      ; DE is the cursor's
                 ; address: the value.
  pop hl         ; HL is the record.
  call waitAdd   ; A global label waits
                 ; for its class.
  ld c,0         ; A label's value is
                 ; never negative.

; Relocatable, and bit 7 marks a label.

  ld b,VK_REL+$80
  call define    ; This also patches
                 ; what waits on the
                 ; name.
  pop hl         ; The source again.
  call eolSk     ; Anything after the
                 ; label?
  jr nz,piece    ; A label alone on its
                 ; line:
  call tsLabel   ; its record.
  jr lineEnd

; piece reads an operation after a label
; or a backslash, HL at its name. Only
; an operation can be here, so a label,
; an equate, a % word or nothing is an
; error.

piece:
  ld (ERRP),hl   ; Errors now point at
                 ; the operation.
  ld (MNPOS),hl
  call nameQ     ; Only an operation
                 ; can be here.
  call getName   ; The operation's name,
                 ; into NAMBUF.
  call skipB     ; HL at the operands.
  call mnLook    ; Z and DE at the entry
                 ; if it is an
                 ; operation.
  jp nz,erUnk    ; A label or an equate
                 ; cannot be here.

; operate runs what mnLook found, with
; DE at the entry's count byte and HL at
; the operands. The byte is a form count
; for an instruction, or 80h plus a
; directive's number, which selects a
; handler from DIRTAB.

operate:
  call tsOp      ; Its kind.
  ld a,(de)      ; The entry's count
                 ; byte.
  or a           ; Bit 7 clear: a count
                 ; of forms.
  jp p,doIns     ; An instruction goes
                 ; to doIns.
  and $7F        ; The directive's
                 ; number.
  ld de,DIRTAB

; swJp jumps to word A of the table at
; DE. Keeps HL.

swJp:
  push hl        ; The source waits.
  call tabW
  pop hl         ; The source again.
  push de        ; Returning goes to the
  ret            ; handler.

; Entry A at HL is a byte offset
; from DE. Return the address in HL.

tabB:
  push de
  ld e,a
  ld d,0
  add hl,de
  ld l,(hl)
  ld h,d
  pop de
  add hl,de
  ret

; tabW reads word A of the table at DE
; into DE. Changes HL.

tabW:
  add a,a        ; A word for each.
  ld l,a
  ld h,0         ; HL is the offset.
  add hl,de      ; HL at the handler's
                 ; word.
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE is the word.
  ret

; stmtEnd is where every statement
; finishes, with HL after its operands.
; A backslash starts the next statement
; on the line. Otherwise only a comment
; or the line's end may follow.

stmtEnd:
  call tsEnd     ; Its record.
  call skipB
  cp '\\'        ; Another statement
                 ; follows on the line.
  jr nz,oneEnd
  inc hl         ; Past the backslash.
  call roomQ     ; Room for its bytes,
                 ; as for a new line.
  call skipB
  call tsNext
  jr piece

; oneEnd ends a line that takes no
; backslash: a % line, and the last
; statement of any line.

oneEnd:
  call endQ      ; Only a comment or the
                 ; line's end may
                 ; follow.

; lineEnd takes HL at a line's end:
; its comment, or its last byte. A
; line's code, with the blanks before
; its comment, has at most 128
; characters, so that no line depends
; on where it falls in the window. EOFCH
; means this file is finished; anything
; else moves on to the next line.

lineEnd:
  call tsLineE   ; Its comment.
  ld de,(LINEP)
  push hl
  or a
  sbc hl,de      ; HL is the code's
                 ; length.
  ld bc,-129
  add hl,bc      ; Carry: 129 or more.
  pop hl
  jr c,long
  ld a,(hl)      ; The byte the line
                 ; stopped at.
  cp EOFCH       ; Statements stop
                 ; there; comments pass.
  jp z,eofHook   ; This file is
                 ; finished.
  call eolNext   ; Past the line ending.
  jp newLine     ; The next line.

; long refuses a line whose code is too
; long, at its 129th character.

long:
  ld hl,128
  add hl,de      ; DE is still LINEP.
  ld (ERRP),hl
  jp erLine

; roomQ maintains a ROOM-page margin
; between the image and heap, at least
; 257 bytes: enough for the longest
; string, 255 bytes, and for any
; instruction. It runs at each line and
; before each item of DB and DW, whose
; lines can emit far more than that. A
; slide repeats if it frees too little.
; slide reports an error when no records
; can move. Keeps HL. Changes A, BC
; and DE.

roomQ:
  ld a,(PTR+1)   ; Whole pages are
                 ; enough for this test.
  add a,ROOM     ; The image's page,
                 ; plus the margin.
  ld d,a
  ld a,(HEAPLO+1)
  cp d           ; No carry: the heap is
                 ; above the margin.
  ret nc
  call slide     ; Full: old records go
                 ; to the work file.
  jr roomQ       ; Test again, with what
                 ; that gained.

; endQ requires the end of a statement:
; past any blanks, only a comment or the
; line's end. Leaves HL there, A that
; byte; anything else is an error.

endQ:
  call eolSk     ; Z: nothing else is on
                 ; the line.
  ret z
  jp erText      ; Text that does not
                 ; belong.

; eolSk passes blanks, then tests the
; byte there as eolQ does.

eolSk:
  call skipB

; eolQ tests the byte in A: Z if it ends
; the code on a line, that is a comment,
; a line ending or the text's end.
; Changes only the flags.

eolQ:
  cp ';'         ; A comment ends the
                 ; code.
  ret z
  cp LF          ; The usual line end.
  ret z
  cp CR          ; The first byte of CR
                 ; LF.
  ret z
  cp EOFCH       ; The text's end.
  ret

; eolNext moves HL from a line's end to
; the start of the next line, skipping a
; comment. It leaves HL on EOFCH at a
; file's end. A bare CR is an error.
; Changes A, BC, DE
; and HL.

eolNext:
  ld a,(hl)
  cp EOFCH       ; The file's end stays
                 ; where it is.
  ret z
  cp ';'         ; A comment runs to its
                 ; line feed.
  jr z,skipLn
  inc hl         ; Past a line feed, or
                 ; a return.
  cp LF
  ret z          ; A line feed is the
                 ; whole ending.
  ld a,(hl)      ; A return must have a
                 ; line feed after it.
  cp LF
  jp nz,erBeg    ; A bare CR is an
                 ; error.
  inc hl         ; Past that line feed.
  ret

; skipLn passes the rest of a line,
; however long, with HL anywhere in it.
; The window always ends in a line feed,
; so CPIR needs no count. Stopping on
; that sentinel with more file to read
; refills the window and carries on.

skipLn:
  ld a,LF        ; CPIR looks for the
                 ; line feed.
  ld bc,0        ; BC of 0 lets CPIR run
                 ; up to 64K.
  cpir           ; The window's sentinel
                 ; always stops it.
  ld a,h         ; HL is one past the
                 ; byte found.
  cp WNLIMH      ; The sentinel is on
                 ; the window's last
                 ; page.
  ret c          ; Below it, a line
                 ; feed, or EOFF is set.
  push hl
  dec hl         ; HL at the byte CPIR
                 ; found.
  ld de,(WEND)   ; The sentinel's
                 ; address.
  or a
  sbc hl,de      ; Z if that byte is the
                 ; sentinel.
  pop hl
  ret nz         ; A real line feed,
                 ; before the sentinel.
  ld a,(EOFF)    ; Was this the file's
                 ; last window?
  or a
  ret nz         ; Yes: the line ends at
                 ; the sentinel.
  ex de,hl       ; HL is the sentinel:
                 ; reading goes on from
                 ; it.
  call refill    ; The window is read
                 ; afresh from there.
  jr skipLn      ; The comment goes on.

; mnLook looks up NAMBUF among the
; instructions and directives. Entries
; for one first letter sit together in
; MnTab and MnIdx gives where they
; start. Returns Z with DE at the
; entry's count byte, or NZ. Keeps HL.

mnLook:
  ld a,(NAMLEN)
  sub 2          ; Every operation has
  cp 5           ; two to six letters.
  jr nc,.none
  ld a,(NAMBUF)  ; Every operation
                 ; starts with a letter.
  sub 'A'        ; 'A' to 'Z' become 0
                 ; to 25.
  cp 26
  jr nc,.none    ; Not a letter: no
                 ; operation.
  push hl        ; The source waits.
  ld hl,MnIdx
  ld de,MnTab
  cp 'L'-'A'     ; L starts a second
  jr c,.first    ; set of offsets.
  ld de,MNLL

.first:
  call tabB
  ex de,hl

.entry:
  ld a,(de)      ; Entries hold the name
                 ; past its first
                 ; letter.
  or a           ; A zero ends the
  jr z,.miss     ; letter's entries.
  ld hl,NAMBUF+1
  ld a,(NAMLEN)
  dec a          ; Less the first
                 ; letter.
  ld b,a         ; B counts the name's
                 ; characters.

.cmp:
  ld a,(de)      ; The entry's next
                 ; character.
  xor (hl)       ; 0 for the same, 80h
                 ; for the same and
                 ; last.
  jr z,.same
  cp $80         ; The same, at the
                 ; entry's last
                 ; character?
  jr nz,.skip    ; A real difference: on
                 ; to the next entry.
  dec b          ; The name must end
                 ; here too.
  jr nz,.skip    ; The name is longer
                 ; than this entry.
  inc de         ; Found: DE at the
                 ; count byte.
  pop hl         ; The source again.
  xor a          ; Z: found.
  ret

.same:
  inc de         ; The entry's next
                 ; character.
  inc l          ; NAMBUF stays within
                 ; one page.
  djnz .cmp      ; The name may be
                 ; shorter than the
                 ; entry.

.skip:
  ld a,(de)      ; Pass the rest of this
                 ; entry's name.
  inc de
  rlca           ; Bit 7 of the last
                 ; character goes to
                 ; carry.
  jr nc,.skip
  ld a,(de)      ; The count byte.
  inc de
  or a           ; Bit 7 set: a
                 ; directive, which has
                 ; no forms.
  jp m,.entry    ; On to the next entry.
  bit 6,a        ; Bit 6: a shared list,
  jr z,.forms    ; named by one byte.
  inc de
  jr .entry

.forms:
  ld c,a         ; Three bytes for each
                 ; form.
  add a,a
  add a,c        ; A is three times the
                 ; count.
  add a,e        ; That many bytes past
                 ; DE.
  ld e,a
  jr nc,.entry   ; No carry into D.
  inc d
  jr .entry      ; On to the next entry.

.miss:
  pop hl         ; The source again.

.none:
  or 1           ; NZ: not an operation.
  ret

; isEqu tests whether HL is at the word
; EQU. Z with HL past it if so;
; otherwise NZ with HL unchanged.
; Changes A, BC and DE.

isEqu:

; D is the class table's page.

  ld d,HIGH(CLS)
  ld bc,TXTEQU   ; The word, zero-ended.
  push hl        ; The start, in case
                 ; this is not the word.

.cmp:
  ld e,(hl)
  ld a,(de)      ; The source byte,
                 ; folded by the table.
  ld e,a
  ld a,(bc)      ; The word's next byte.
  or a           ; A zero ends the word.
  jr z,.end
  cp e
  jr nz,.no      ; Not the word.
  inc hl
  inc bc
  jr .cmp

.end:
  or e           ; A is 0: this tests
                 ; the next byte's
                 ; class.
  jr nz,.no      ; A name character: a
                 ; longer word.
  pop de         ; Drop the saved start.
  ret            ; Z: the word was
                 ; found.

.no:
  pop hl         ; HL back at the start.
  or 1           ; NZ: not the word.
  ret
TXTEQU:   DB    "EQU",0

; nameQ requires HL to be at a name's
; first character: letter or underscore.
; Any other byte is an error, since
; nothing else starts a statement here.
; Returns with A the character's class.
; Changes DE.

nameQ:
  ld d,HIGH(CLS)
  ld e,(hl)
  ld a,(de)      ; The first byte's
                 ; class.
  cp 'A'
  ret nc         ; A letter or
                 ; underscore.
  jp erBeg       ; Anything else is an
                 ; error.

; percent handles a directive at a
; line's start, HL at the %. %INCLUDE is
; done here; any other word goes to
; pctOth with HL after it.

percent:
  inc hl         ; Past the %.
  call nameQ     ; A word must follow.
  call getName   ; NAMBUF holds the
                 ; directive's word.
  ld de,PpWords  ; Find the directive's
                 ; word.
  call wordNo
  cp 4           ; Number 4 is %INCLUDE.
  jp nz,pctOth
  call skipB     ; The file's name comes
                 ; next.
  cp '"'         ; In double quotes.
  jp nz,erIncl   ; The quote is
                 ; required.
  inc hl
  ld (PATHS),hl  ; Past the quote.
  call incName
  call tsPath    ; Into INCFCB, with any
                 ; directory dropped.
  call eolSk     ; Only a comment may
                 ; follow the name.
  jp nz,erIncl   ; Text after the name.
  call eolNext   ; The parent resumes at
                 ; its next line.
  call pushFile
  call tsIncQ    ; Starts the file, or
                 ; skips one already
                 ; seen.
  jp newLine     ; HL is the line to go
                 ; on from.
